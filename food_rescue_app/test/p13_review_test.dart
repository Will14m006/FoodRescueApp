// P13: test regresi untuk bug yang ditemukan saat project review.
//
// 1. `CheckoutState.copyWith` tidak bisa mengosongkan alamat/catatan —
//    alamat lama tetap terpakai walau dihapus pembeli.
// 2. Keranjang tidak di-reset saat akun berganti, jadi pembeli berikutnya
//    di perangkat yang sama melihat isi keranjang orang sebelumnya.
// 3. Pesanan berjalan tidak bisa dibayar lagi setelah memilih "bayar nanti"
//    (hanya ada pesan, tanpa tombol QRIS).

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:food_rescue_app/models/order_model.dart';
import 'package:food_rescue_app/models/surplus_food_model.dart';
import 'package:food_rescue_app/models/user_role.dart';
import 'package:food_rescue_app/providers/auth_provider.dart';
import 'package:food_rescue_app/providers/cart_provider.dart';
import 'package:food_rescue_app/providers/checkout_provider.dart';
import 'package:food_rescue_app/providers/orders_provider.dart';
import 'package:food_rescue_app/repositories/auth_repository.dart';
import 'package:food_rescue_app/repositories/order_repository.dart';

import 'support/fakes.dart';

SurplusFood _food({int id = 1, int merchantId = 1, int quota = 5}) =>
    SurplusFood(
      id: id,
      merchantId: merchantId,
      merchantName: 'Warung $merchantId',
      name: 'Nasi Sisa $id',
      description: 'Layak makan.',
      originalPrice: 20000,
      discountPrice: 8000,
      quota: quota,
      pickupWindow: '19:00 - 21:00',
    );

/// Auth palsu yang bisa mengganti user aktif tanpa membangun ulang container.
void main() {
  group('CheckoutState.copyWith', () {
    test('alamat bisa dikosongkan kembali', () {
      const state = CheckoutState(address: 'Jl. Lama 1', note: 'pedas');

      final cleared = state.copyWith(address: null);
      expect(cleared.address, isNull);
      // Field lain tidak ikut terhapus.
      expect(cleared.note, 'pedas');
    });

    test('catatan bisa dikosongkan kembali', () {
      const state = CheckoutState(note: 'tanpa sambal');

      expect(state.copyWith(note: null).note, isNull);
    });

    test('tanpa argumen, nilai lama tetap dipakai', () {
      const state = CheckoutState(address: 'Jl. Mawar 3', promoId: 7);

      final same = state.copyWith(fulfillment: Fulfillment.delivery);
      expect(same.address, 'Jl. Mawar 3');
      expect(same.promoId, 7);
    });

    test('promo juga bisa dilepas (null)', () {
      const state = CheckoutState(promoId: 9);

      expect(state.copyWith(promoId: null).promoId, isNull);
    });
  });

  group('keranjang per akun', () {
    test('ganti akun mengosongkan keranjang', () async {
      final container = ProviderContainer(
        overrides: [
          ...await sessionOverrides(),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authProvider.future);

      container.read(cartProvider.notifier).add(_food());
      expect(container.read(cartCountProvider), 1);

      // Login sebagai akun lain: id berbeda = keranjang tidak boleh terbawa.
      container.read(authProvider.notifier).state = const AsyncData(
        AuthUser(
          id: 2,
          name: 'Orang Lain',
          email: 'lain@test.com',
          role: UserRole.buyer,
          token: 'token-lain',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(container.read(cartProvider), isEmpty);
    });

    test('mengedit profil (id sama) tidak mengosongkan keranjang', () async {
      final container = ProviderContainer(
        overrides: [
          ...await sessionOverrides(),
        ],
      );
      addTearDown(container.dispose);
      await container.read(authProvider.future);

      container.read(cartProvider.notifier).add(_food());
      container.read(authProvider.notifier).state = const AsyncData(
        AuthUser(
          id: 1,
          name: 'Nama Baru',
          email: 'william@test.com',
          role: UserRole.buyer,
          token: 'token-test',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(container.read(cartCountProvider), 1);
    });
  });

  group('bayar pesanan berjalan', () {
    test('pay mengirim id pesanan dan menandai lunas', () async {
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

      await container
          .read(checkoutProvider.notifier)
          .pay(order.id);

      expect(repo.lastPaidOrderId, order.id);
    });
  });
}
