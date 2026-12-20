import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reimei/core/models/ticker_message.dart';
import 'package:reimei/core/providers.dart';

void main() {
  test('le bandeau accepte un message manuel et un message mesh', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final initial = container.read(tickerMessagesProvider);
    expect(initial, isNotEmpty);
    expect(
      initial.map((message) => message.text),
      contains('Restez informés – Mode hors réseau actif'),
    );

    final notifier = container.read(tickerMessagesProvider.notifier);
    notifier.addManual('Point d’eau ouvert au gymnase');
    notifier.addFromMesh('Route coupée vers le nord');
    notifier.addManual('   ');

    final updated = container.read(tickerMessagesProvider);
    expect(updated, hasLength(initial.length + 2));
    expect(updated.last.source, TickerSource.mesh);
    expect(
      updated.map((message) => message.text),
      containsAll([
        'Point d’eau ouvert au gymnase',
        'Route coupée vers le nord',
      ]),
    );
  });
}
