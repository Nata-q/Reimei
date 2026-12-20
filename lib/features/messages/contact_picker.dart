import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/storage/database.dart';

String contactFingerprint(String value) =>
    RegExp(r'.{1,4}').allMatches(value).map((m) => m.group(0)).join(' ');

/// Choisit uniquement parmi les contacts déjà enregistrés.
Future<StoredContact?> pickMessageContact(BuildContext context) {
  return showDialog<StoredContact>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Choisir un contact'),
      content: SizedBox(
        width: 360,
        child: Consumer(
          builder: (_, ref, _) => ref
              .watch(contactsProvider)
              .when(
                loading: () => const SizedBox(
                  height: 80,
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (_, _) => TextButton(
                  onPressed: () => ref.invalidate(contactsProvider),
                  child: const Text('Contacts indisponibles — Réessayer'),
                ),
                data: (contacts) {
                  if (contacts.isEmpty) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Ajoute un contact dans Paramètres pour créer une conversation chiffrée.',
                        ),
                        TextButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            context.go('/settings/contacts');
                          },
                          child: const Text('Ouvrir les contacts'),
                        ),
                      ],
                    );
                  }
                  return ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 400),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final contact in contacts)
                          ListTile(
                            title: Text(contact.displayName),
                            subtitle: Text(
                              '${contactFingerprint(contact.publicKeyFingerprint)}\n${contact.isVerified ? 'Vérifié manuellement' : 'Non vérifié'}',
                            ),
                            isThreeLine: true,
                            onTap: () => Navigator.pop(ctx, contact),
                          ),
                      ],
                    ),
                  );
                },
              ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Annuler'),
        ),
      ],
    ),
  );
}
