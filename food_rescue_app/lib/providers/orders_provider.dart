import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/order_model.dart';
import '../repositories/order_repository.dart';
import 'auth_provider.dart';

final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  return ApiOrderRepository(api: ref.watch(apiClientProvider));
});

/// Daftar pesanan: **server** adalah sumber data. Status pesanan harus sama
/// di semua perangkat (merchant memverifikasi kode pickup), jadi tidak ada
/// salinan lokal yang bisa berbeda.
class OrdersNotifier extends AsyncNotifier<List<Order>> {
  @override
  Future<List<Order>> build() async {
    final user = ref.watch(currentUserProvider);
    if (user == null) return [];

    return ref.read(orderRepositoryProvider).fetchOrders(token: user.token);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => build());
  }

  /// Toko menerima pesanan (pending → preparing).
  Future<void> accept(int orderId) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final updated = await ref
        .read(orderRepositoryProvider)
        .accept(token: user.token, orderId: orderId);
    _replace(updated);
  }

  /// Toko menandai pesanan siap diambil/diantar (preparing → ready).
  Future<void> markReady(int orderId) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final updated = await ref
        .read(orderRepositoryProvider)
        .ready(token: user.token, orderId: orderId);
    _replace(updated);
  }

  /// Pembeli menyelesaikan pesanan dengan kode dari toko (ready → completed).
  Future<void> complete({
    required int orderId,
    required String pickupCode,
  }) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final updated = await ref.read(orderRepositoryProvider).complete(
          token: user.token,
          orderId: orderId,
          pickupCode: pickupCode,
        );
    _replace(updated);
  }

  Future<void> cancel(int orderId) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final updated = await ref
        .read(orderRepositoryProvider)
        .cancel(token: user.token, orderId: orderId);
    _replace(updated);
  }

  /// Simulasi QRIS lunas — status pembayaran kembali dari server.
  Future<void> pay(int orderId) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    final updated = await ref
        .read(orderRepositoryProvider)
        .pay(token: user.token, orderId: orderId);
    _replace(updated);
  }

  void _replace(Order updated) {
    final current = state.valueOrNull ?? const <Order>[];
    state = AsyncData([
      for (final order in current)
        order.id == updated.id ? updated : order,
    ]);
  }
}

final ordersProvider =
    AsyncNotifierProvider<OrdersNotifier, List<Order>>(OrdersNotifier.new);

/// Pesanan yang masih berjalan (pending/preparing/ready) — isi tab Pesanan.
final activeOrdersProvider = Provider<List<Order>>((ref) {
  final orders = ref.watch(ordersProvider).valueOrNull ?? const <Order>[];
  return orders.where((o) => o.status.isActive).toList();
});

/// Pesanan yang sudah selesai atau batal — isi tab Riwayat.
final finishedOrdersProvider = Provider<List<Order>>((ref) {
  final orders = ref.watch(ordersProvider).valueOrNull ?? const <Order>[];
  return orders.where((o) => !o.status.isActive).toList();
});
