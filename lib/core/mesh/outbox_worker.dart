import '../storage/outbox_repository.dart';
import 'mesh_transport.dart';

/// Remise au transport local uniquement : aucun abonnement à incoming.
class OutboxWorker {
  OutboxWorker(this._outbox, this._mesh);

  final OutboxRepository _outbox;
  final MeshTransport _mesh;
  Future<void>? _flushing;
  var _requested = false;

  /// Un seul flush actif, même si le démarrage et un envoi coïncident.
  Future<void> flush() {
    _requested = true;
    return _flushing ??= _flush().whenComplete(() => _flushing = null);
  }

  Future<void> _flush() async {
    try {
      await _mesh.start();
    } catch (_) {
      // Aucun send tenté : ni compteur consommé, ni modification des pending.
      return;
    }

    final visited = <String>{};
    do {
      _requested = false;
      final pending = await _outbox.getPending();
      for (final row in pending) {
        // Une seule tentative par paquet et par flush, même si la liste change.
        if (!visited.add(row.id)) continue;
        try {
          await _mesh.send(
            MeshPacket(
              id: row.id,
              type: row.type,
              payload: row.payload,
              ttlHops: row.ttlHops,
              createdAt: row.createdAt,
            ),
          );
        } on MeshNoPeer {
          // L'absence de voisin n'est pas une panne radio. Attendre une
          // connexion ou une action explicite, sans tentative ni boucle.
          return;
        } catch (_) {
          await _outbox.markFailed(row.id);
          continue;
        }
        // Une erreur SQLite ici ne devient pas un faux échec du transport.
        await _outbox.markHandedOff(row.id);
      }
    } while (_requested);
  }

  Future<void> retry(String id) async {
    final active = _flushing;
    if (active != null) await active;
    await _outbox.resume(id);
    await flush();
  }
}
