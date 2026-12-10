import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/checkin_status.dart';
import '../../core/providers.dart';

/// Check-in cercle de confiance — sélection de statut + localisation approx.
class CheckinScreen extends ConsumerStatefulWidget {
  const CheckinScreen({super.key});

  @override
  ConsumerState<CheckinScreen> createState() => _CheckinScreenState();
}

class _CheckinScreenState extends ConsumerState<CheckinScreen> {
  CheckinStatusKind _status = CheckinStatusKind.ok;
  final _locationCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  @override
  void dispose() {
    _locationCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _publish() {
    // Extension : persister dans Checkins + envoyer paquet mesh type=checkin.
    final identity = ref.read(localIdentityProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Check-in « ${_status.labelFr} » enregistré localement '
          '(stub) pour ${identity.displayName}.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Check-in')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Text(
            'Partagez un statut simple avec votre cercle de confiance. '
            'Visible localement uniquement (pas de serveur).',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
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
            onPressed: _publish,
            icon: const Icon(Icons.check),
            label: const Text('Mettre à jour mon check-in'),
          ),
        ],
      ),
    );
  }
}
