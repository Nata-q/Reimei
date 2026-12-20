import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../features/checkin/checkin_screen.dart';
import '../features/contacts/contacts_screen.dart';
import '../features/home/home_screen.dart';
import '../features/messages/conversation_screen.dart';
import '../features/messages/messages_screen.dart';
import '../features/resources/resources_screen.dart';
import '../features/stock/personal_stock_screen.dart';
import '../features/settings/settings_screen.dart';
import 'shell.dart';

/// Routes de l'application (navigation shell à 6 onglets).
///
/// Extension future : deep links locaux (ex. ouvrir une conversation),
/// sans dépendre d'un backend.
final GoRouter appRouter = GoRouter(
  initialLocation: '/home',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return AppShell(navigationShell: navigationShell);
      },
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/home',
              name: 'home',
              builder: (context, state) => const HomeScreen(),
              routes: [
                GoRoute(
                  path: 'stock',
                  redirect: (context, state) {
                    final query = state.uri.query;
                    return query.isEmpty ? '/stock' : '/stock?$query';
                  },
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/messages',
              name: 'messages',
              builder: (context, state) => const MessagesScreen(),
              routes: [
                GoRoute(
                  path: ':id',
                  name: 'conversation',
                  builder: (context, state) {
                    final id = state.pathParameters['id']!;
                    final title = state.uri.queryParameters['title'] ??
                        'Conversation';
                    return ConversationScreen(
                      conversationId: id,
                      title: Uri.decodeComponent(title),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/resources',
              name: 'resources',
              builder: (context, state) => const ResourcesScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/stock',
              name: 'stock',
              builder: (context, state) => const PersonalStockScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/checkin',
              name: 'checkin',
              builder: (context, state) => const CheckinScreen(),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/settings',
              name: 'settings',
              builder: (context, state) => const SettingsScreen(),
              routes: [
                GoRoute(
                  path: 'contacts',
                  builder: (context, state) => const ContactsScreen(),
                  routes: [
                    GoRoute(
                      path: ':id',
                      builder: (context, state) => ContactsScreen(
                        contactId: state.pathParameters['id'],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    body: Center(
      child: Text('Page introuvable : ${state.uri}'),
    ),
  ),
);
