// Integration test: alur lengkap katalog -> keranjang -> checkout -> QRIS.
//
// Mensimulasikan pemakaian nyata dengan jaringan palsu: sesi dipulihkan,
// pembeli menambah makanan ke keranjang, checkout, lalu "membayar" QRIS.
// Semua angka berasal dari repository (server), bukan dari layar.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:food_rescue_app/main.dart';
import 'package:food_rescue_app/models/order_model.dart';
import 'package:food_rescue_app/providers/catalog_provider.dart';
import 'package:food_rescue_app/providers/orders_provider.dart';
import 'package:food_rescue_app/repositories/order_repository.dart';
import 'package:food_rescue_app/repositories/surplus_food_repository.dart';

import 'support/fakes.dart';

Future<void> _pumpApp(WidgetTester tester, FakeOrderRepository orders) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...await sessionOverrides(),
        surplusFoodRepositoryProvider.overrideWithValue(
          FakeSurplusFoodRepository(
            simulateFailureOnFirstCall: false,
            delay: const Duration(milliseconds: 10),
          ),
        ),
        orderRepositoryProvider.overrideWithValue(orders),
      ],
      child: const FoodRescueApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('alur: katalog -> keranjang -> checkout -> QRIS lunas',
      (WidgetTester tester) async {
    final repo = FakeOrderRepository(delay: const Duration(milliseconds: 10));
    await _pumpApp(tester, repo);

    // 1. Dashboard pembeli tampil (sesi dipulihkan).
    expect(find.text('SELAMATKAN MAKANAN'), findsOneWidget);

    // 2. Buka detail makanan lalu tambahkan ke keranjang.
    await tester.tap(find.byIcon(Icons.add_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('Detail Makanan'), findsOneWidget);

    await tester.tap(find.text('Tambah ke Keranjang'));
    await tester.pumpAndSettle();

    // 3. Buka keranjang dari dock.
    await tester.tap(find.byIcon(Icons.shopping_cart_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Keranjang'), findsWidgets);
    expect(find.text('Lanjut ke Checkout'), findsOneWidget);

    // 4. Checkout menampilkan rincian & alamat toko dari server.
    await tester.tap(find.text('Lanjut ke Checkout'));
    await tester.pumpAndSettle();
    expect(find.text('Detail pesanan'), findsOneWidget);
    expect(find.text('Ambil di toko'), findsWidgets);
    expect(find.text('Mitra Food Rescue'), findsNothing);

    // 5. Pesan lalu bayar QRIS (simulasi).
    await tester.tap(find.text('Pesan & Bayar QRIS'));
    await tester.pumpAndSettle();
    expect(find.text('Bayar dengan QRIS'), findsOneWidget);
    expect(repo.createCalls, 1);

    await tester.tap(find.text('Saya sudah bayar'));
    await tester.pumpAndSettle();

    // 6. Pesanan berjalan muncul di tab Pesanan dan sudah lunas.
    expect(find.text('Status Pesanan'), findsOneWidget);
    expect(find.text('MENUNGGU TOKO'), findsOneWidget);
    expect(
      find.textContaining('Menunggu restoran mengonfirmasi'),
      findsOneWidget,
    );
    expect(find.text('Bukti Pickup'), findsNothing);

    final orders = await repo.fetchOrders(token: testUser.token);
    expect(orders.single.isPaid, isTrue);
    expect(orders.single.items, hasLength(1));
  });

  testWidgets('tab Riwayat kosong selama pesanan masih berjalan',
      (WidgetTester tester) async {
    final repo = FakeOrderRepository(delay: Duration.zero);
    await _pumpApp(tester, repo);

    await repo.createOrder(
      token: testUser.token,
      items: const [CheckoutLine(foodId: 1, quantity: 1)],
    );

    await tester.tap(find.byIcon(Icons.history_rounded).last);
    await tester.pumpAndSettle();

    expect(find.text('Riwayat Pesanan'), findsOneWidget);
    expect(find.text('Belum Ada Riwayat'), findsOneWidget);
  });

  test('alur lengkap: toko terima → siap → pembeli konfirmasi kode', () async {
    final repo = FakeOrderRepository(delay: Duration.zero);
    final order = await repo.createOrder(
      token: testUser.token,
      items: const [CheckoutLine(foodId: 1, quantity: 1)],
    );
    // Toko hanya menerima pesanan yang sudah lunas.
    await repo.pay(token: testUser.token, orderId: order.id);

    final accepted = await repo.accept(
      token: 'token-merchant',
      orderId: order.id,
    );
    expect(accepted.status, OrderStatus.preparing);

    final ready = await repo.ready(
      token: 'token-merchant',
      orderId: order.id,
    );
    expect(ready.status, OrderStatus.ready);

    final wrong = await repo
        .complete(
          token: testUser.token,
          orderId: order.id,
          pickupCode: 'SALAH',
        )
        .then<Object?>((o) => o)
        .catchError((Object e) => e);
    expect(wrong, isA<Exception>());

    final done = await repo.complete(
      token: testUser.token,
      orderId: order.id,
      pickupCode: order.pickupCode!,
    );
    expect(done.status, OrderStatus.completed);
  });

  test('toko tidak bisa menerima pesanan yang belum dibayar', () async {
    final repo = FakeOrderRepository(delay: Duration.zero);
    final order = await repo.createOrder(
      token: testUser.token,
      items: const [CheckoutLine(foodId: 1, quantity: 1)],
    );

    final result = await repo
        .accept(token: 'token-merchant', orderId: order.id)
        .then<Object?>((o) => o)
        .catchError((Object e) => e);
    expect(result, isA<Exception>());
    expect((await repo.fetchOrders(token: testUser.token)).single.status,
        OrderStatus.pending);
  });

  test('pembatalan mengembalikan status ke cancelled (kuota diurus server)',
      () async {
    final repo = FakeOrderRepository(delay: Duration.zero);
    final order = await repo.createOrder(
      token: testUser.token,
      items: const [CheckoutLine(foodId: 1, quantity: 3)],
    );

    final cancelled = await repo.cancel(
      token: testUser.token,
      orderId: order.id,
    );

    expect(cancelled.status, OrderStatus.cancelled);
  });

  test('fetchOrders mengembalikan pesanan terbaru lebih dulu', () async {
    final repo = FakeOrderRepository(delay: Duration.zero);
    final first = await repo.createOrder(
      token: testUser.token,
      items: const [CheckoutLine(foodId: 1, quantity: 1)],
    );
    final second = await repo.createOrder(
      token: testUser.token,
      items: const [CheckoutLine(foodId: 2, quantity: 1)],
    );

    final orders = await repo.fetchOrders(token: testUser.token);

    expect(orders.map((o) => o.id), [second.id, first.id]);
  });
}
