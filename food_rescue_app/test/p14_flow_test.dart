// P14: test regresi untuk tiga perbaikan hasil review demo.
//
// 1. Error mentah (SocketException, plugin, dsb.) tidak boleh tampil sebagai
//    teks merah di UI — dulu seluruh layar bisa merah karena `'$error'`.
// 2. Mengetik alamat tidak boleh memicu refetch estimasi: refetch menutupi
//    subtree dengan loader, fokus TextField hilang, kursor terasa "membal".
// 3. Alur pesanan: menunggu toko -> disiapkan -> siap -> pembeli konfirmasi.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:food_rescue_app/core/network/api_exception.dart';
import 'package:food_rescue_app/models/order_model.dart';
import 'package:food_rescue_app/models/surplus_food_model.dart';
import 'package:food_rescue_app/providers/auth_provider.dart';
import 'package:food_rescue_app/providers/cart_provider.dart';
import 'package:food_rescue_app/providers/checkout_provider.dart';
import 'package:food_rescue_app/providers/orders_provider.dart';
import 'package:food_rescue_app/repositories/order_repository.dart';

import 'support/fakes.dart';

SurplusFood _food() => const SurplusFood(
  id: 1,
  merchantId: 1,
  merchantName: 'Warung',
  name: 'Nasi Sisa',
  description: 'Layak makan.',
  originalPrice: 20000,
  discountPrice: 8000,
  quota: 5,
  pickupWindow: '19:00 - 21:00',
);

/// Mencatat setiap pemanggilan [estimate] — untuk membuktikan tidak ada
/// refetch saat pembeli mengetik alamat.
class _CountingOrderRepository extends FakeOrderRepository {
  _CountingOrderRepository() : super(delay: Duration.zero);

  int estimateCalls = 0;

  @override
  Future<OrderEstimate> estimate({
    required String token,
    required List<CheckoutLine> items,
    required Fulfillment fulfillment,
    String? deliveryAddress,
    int? promoId,
  }) {
    estimateCalls += 1;
    return super.estimate(
      token: token,
      items: items,
      fulfillment: fulfillment,
      deliveryAddress: deliveryAddress,
      promoId: promoId,
    );
  }
}

void main() {
  group('pesan error ramah pengguna', () {
    test('ApiException tampil apa adanya', () {
      expect(
        userFacingError(const ApiException('Kode tidak cocok.')),
        'Kode tidak cocok.',
      );
    });

    test('exception internal disembunyikan', () {
      expect(
        userFacingError(Exception('SocketException: failed host lookup')),
        'Terjadi kendala. Coba lagi sebentar.',
      );
      expect(
        userFacingError(StateError('Bad state: plugin not registered')),
        isNot(contains('plugin')),
      );
    });
  });

  group('mengetik alamat tidak memicu refetch', () {
    test('alamat & catatan tidak mengubah estimasi', () async {
      final repo = _CountingOrderRepository();
      final container = ProviderContainer(
        overrides: [
          ...await sessionOverrides(),
          orderRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authProvider.future);

      container.read(cartProvider.notifier).add(_food());
      await container.read(checkoutEstimateProvider.future);
      final initial = repo.estimateCalls;

      // Simulasi mengetik 20 karakter satu per satu.
      for (var i = 1; i <= 20; i++) {
        final address = 'Jl. Mawar No. ${'x' * i}';
        container.read(checkoutStateProvider.notifier).state = container
            .read(checkoutStateProvider)
            .copyWith(address: address);
        await Future<void>.delayed(Duration.zero);
      }

      expect(
        repo.estimateCalls,
        initial,
        reason: 'alamat tidak mempengaruhi harga, tidak perlu refetch',
      );
    });

    test('ganti fulfillment tetap memicu refetch', () async {
      final repo = _CountingOrderRepository();
      final container = ProviderContainer(
        overrides: [
          ...await sessionOverrides(),
          orderRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authProvider.future);

      container.read(cartProvider.notifier).add(_food());
      await container.read(checkoutEstimateProvider.future);

      container.read(checkoutStateProvider.notifier).state = container
          .read(checkoutStateProvider)
          .copyWith(fulfillment: Fulfillment.delivery);
      await container.read(checkoutEstimateProvider.future);

      expect(repo.estimateCalls, greaterThan(1));
    });
  });

  group('label status pesanan', () {
    test('setiap status punya label & petunjuk pembeli', () {
      for (final status in OrderStatus.values) {
        expect(status.label, isNotEmpty, reason: '$status');
        expect(status.buyerHint, isNotEmpty, reason: '$status');
      }
    });

    test('hanya pending/preparing/ready yang dianggap berjalan', () {
      expect(OrderStatus.pending.isActive, isTrue);
      expect(OrderStatus.preparing.isActive, isTrue);
      expect(OrderStatus.ready.isActive, isTrue);
      expect(OrderStatus.completed.isActive, isFalse);
      expect(OrderStatus.cancelled.isActive, isFalse);
    });

    test('nama JSON dibaca kembali dengan benar', () {
      for (final status in OrderStatus.values) {
        expect(OrderStatusX.fromJsonValue(status.jsonValue), status);
      }
    });
  });

  group('alur status di notifier', () {
    test('accept lalu markReady memperbarui state pesanan', () async {
      final repo = FakeOrderRepository(delay: Duration.zero);
      final container = ProviderContainer(
        overrides: [
          ...await sessionOverrides(),
          orderRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authProvider.future);

      final order = await repo.createOrder(
        token: testUser.token,
        items: const [CheckoutLine(foodId: 1, quantity: 1)],
      );
      await repo.pay(token: testUser.token, orderId: order.id);

      final notifier = container.read(ordersProvider.notifier);
      await container.read(ordersProvider.future);

      await notifier.accept(order.id);
      expect(
        container.read(ordersProvider).requireValue.single.status,
        OrderStatus.preparing,
      );

      await notifier.markReady(order.id);
      expect(
        container.read(ordersProvider).requireValue.single.status,
        OrderStatus.ready,
      );
    });
  });
}
