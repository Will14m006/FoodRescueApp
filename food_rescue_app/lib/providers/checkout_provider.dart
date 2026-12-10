import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/order_model.dart';
import '../repositories/order_repository.dart';
import 'auth_provider.dart';
import 'cart_provider.dart';
import 'orders_provider.dart';

/// Pilihan di halaman checkout. Dimulai dari default: pickup, tanpa promo.
class CheckoutState {
  final Fulfillment fulfillment;
  final int? promoId;
  final String? address;
  final String? note;

  const CheckoutState({
    this.fulfillment = Fulfillment.pickup,
    this.promoId,
    this.address,
    this.note,
  });

  /// Field nullable memakai penanda [_unset] supaya bisa **dikosongkan**.
  /// Sebelumnya `address ?? this.address` membuat alamat lama tetap terpakai
  /// walau pembeli menghapus isinya — pesanan pickup ikut membawa alamat basi.
  CheckoutState copyWith({
    Fulfillment? fulfillment,
    Object? promoId = _unset,
    Object? address = _unset,
    Object? note = _unset,
  }) {
    return CheckoutState(
      fulfillment: fulfillment ?? this.fulfillment,
      promoId: identical(promoId, _unset) ? this.promoId : promoId as int?,
      address: identical(address, _unset) ? this.address : address as String?,
      note: identical(note, _unset) ? this.note : note as String?,
    );
  }

  static const _unset = Object();
}

final checkoutStateProvider = StateProvider<CheckoutState>(
  (ref) => const CheckoutState(),
);

/// Estimasi harga dari server. Dihitung ulang setiap kali keranjang,
/// fulfillment, atau promo berubah — klien tidak pernah menghitung total.
///
/// P13: dulu provider ini `watch` seluruh [CheckoutState], sehingga **setiap
/// huruf** yang diketik di kolom alamat memicu refetch. Selama refetch layar
/// jadi loading, subtree diganti indikator, dan fokus TextField hilang —
/// kursor terasa "memantul". Alamat & catatan tidak mempengaruhi harga, jadi
/// hanya fulfillment/promo yang dipantau.
final checkoutEstimateProvider = FutureProvider<OrderEstimate>((ref) async {
  final user = ref.watch(currentUserProvider);
  final lines = ref.watch(cartProvider);
  final pricing = ref.watch(
    checkoutStateProvider.select((s) => (s.fulfillment, s.promoId)),
  );
  final address = ref.read(checkoutStateProvider).address;

  if (user == null) {
    throw StateError('Kamu harus login untuk checkout.');
  }
  if (lines.isEmpty) {
    throw StateError('Keranjang kosong.');
  }

  return ref.read(orderRepositoryProvider).estimate(
        token: user.token,
        items: [
          for (final line in lines)
            CheckoutLine(foodId: line.food.id, quantity: line.quantity),
        ],
        fulfillment: pricing.$1,
        deliveryAddress: address,
        promoId: pricing.$2,
      );
});

/// Membuat pesanan dari isi keranjang.
class CheckoutNotifier extends AsyncNotifier<Order?> {
  @override
  Order? build() => null;

  Future<void> submit() async {
    final user = ref.read(currentUserProvider);
    if (user == null) {
      throw StateError('Kamu harus login untuk memesan.');
    }

    final lines = ref.read(cartProvider);
    final form = ref.read(checkoutStateProvider);
    if (lines.isEmpty) {
      throw StateError('Keranjang kosong.');
    }

    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(orderRepositoryProvider).createOrder(
            token: user.token,
            items: [
              for (final line in lines)
                CheckoutLine(foodId: line.food.id, quantity: line.quantity),
            ],
            fulfillment: form.fulfillment,
            deliveryAddress: form.address,
            note: form.note,
            promoId: form.promoId,
          ),
    );

    final order = state.valueOrNull;
    if (order == null) return;

    // Keranjang dikosongkan oleh halaman checkout setelah pembayaran selesai,
    // supaya layar checkout tidak berubah jadi "keranjang kosong" di tengah
    // proses bayar.
    ref.invalidate(ordersProvider);
  }

  /// Simulasi pelunasan QRIS, lalu segarkan pesanan di tab Pesanan.
  Future<void> pay(int orderId) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final updated = await ref
        .read(orderRepositoryProvider)
        .pay(token: user.token, orderId: orderId);

    ref.invalidate(ordersProvider);
    state = AsyncData(updated);
  }

  void reset() => state = const AsyncData(null);
}

final checkoutProvider =
    AsyncNotifierProvider<CheckoutNotifier, Order?>(CheckoutNotifier.new);
