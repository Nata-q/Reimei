import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/checkin_status.dart';
import '../../core/providers.dart';

/// Check-in local : statut + dernier enregistrement Drift.
class CheckinScreen extends ConsumerStatefulWidget {
  const CheckinScreen({super.key});

  @override
  ConsumerState<CheckinScreen> createState() => _CheckinScreenState();
}

class _CheckinScreenState extends ConsumerState<CheckinScreen> {
  CheckinStatusKind _status = CheckinStatusKind.ok;
  final _locationCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  var _hydrated = false;
  var _saving = false;

  @override
  void dispose() {
    _locationCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final identity = await ref.read(localIdentityProvider.future);
      await ref.read(checkinsRepositoryProvider).save(
            identityId: identity.id,
            status: _status,
            note: _noteCtrl.text,
            approxLocationLabel: _locationCtrl.text,
          );
      ref.invalidate(latestCheckinProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Check-in « ${_status.labelFr} » enregistré.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Enregistrement impossible : $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _hydrateFrom(AsyncValue latest) {
    latest.whenData((checkin) {
      if (_hydrated || checkin == null) return;
      _hydrated = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _status = checkinStatusFromIndex(checkin.status);
          _locationCtrl.text = checkin.approxLocationLabel ?? '';
          _noteCtrl.text = checkin.note ?? '';
        });
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final latestAsync = ref.watch(latestCheckinProvider);
    _hydrateFrom(latestAsync);

    return Scaffold(
      appBar: AppBar(title: const Text('Check-in')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Text(
            'Enregistrez un statut simple. Données stockées localement, '
            'sans serveur.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          latestAsync.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, _) => Text(
              'Impossible de lire le dernier check-in : $error',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
            data: (checkin) {
              if (checkin == null) {
                return Text(
                  'Aucun check-in pour le moment.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                );
              }
              final status = checkinStatusFromIndex(checkin.status);
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.history),
                  title: Text('Dernier statut : ${status.labelFr}'),
                  subtitle: Text(
                    [
                      if (checkin.approxLocationLabel != null &&
                          checkin.approxLocationLabel!.isNotEmpty)
                        checkin.approxLocationLabel!,
                      if (checkin.note != null && checkin.note!.isNotEmpty)
                        checkin.note!,
                      _formatWhen(checkin.updatedAt),
                    ].join(' · '),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          Text(
            'Statut',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          for (final kind in CheckinStatusKind.values)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                selected: _status == kind,
                leading: Icon(
                  _status == kind
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: _status == kind
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
                title: Text(kind.labelFr),
                onTap: () => setState(() => _status = kind),
              ),
            ),
          const SizedBox(height: 12),
          TextField(
            controller: _locationCtrl,
            decoration: const InputDecoration(
              labelText: 'Localisation approximative',
              hintText: 'Ex. quartier, repère…',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Note (optionnel)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _saving ? null : _publish,
            icon: const Icon(Icons.check),
            label: Text(_saving ? 'Enregistrement…' : 'Mettre à jour mon check-in'),
          ),
        ],
      ),
    );
  }
}

String _formatWhen(DateTime dt) {
  final local = dt.toLocal();
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '${local.day}/${local.month} $hh:$mm';
}
