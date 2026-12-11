// Regresi: menyelesaikan pesanan dengan kode pickup tidak boleh memicu
// assert Flutter `_dependents.isEmpty` saat kartu pesanan hilang dari daftar.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:food_rescue_app/models/order_model.dart';
import 'package:food_rescue_app/providers/auth_provider.dart';
import 'package:food_rescue_app/providers/orders_provider.dart';
import 'package:food_rescue_app/repositories/order_repository.dart';
import 'package:food_rescue_app/screens/order_status_screen.dart';

import 'support/fakes.dart';

void main() {
  testWidgets('konfirmasi terima menyelesaikan pesanan tanpa assert', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = FakeOrderRepository(delay: Duration.zero);
    final order = await repo.createOrder(
      token: testUser.token,
      items: const [CheckoutLine(foodId: 1, quantity: 1)],
    );
    await repo.pay(token: testUser.token, orderId: order.id);
    await repo.accept(token: testUser.token, orderId: order.id);
    final ready = await repo.ready(token: testUser.token, orderId: order.id);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...await sessionOverrides(),
          orderRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: OrderStatusScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Konfirmasi Terima'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), ready.pickupCode!);
    await tester.tap(find.text('Konfirmasi'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Konfirmasi Terima'), findsNothing);
  });
}
