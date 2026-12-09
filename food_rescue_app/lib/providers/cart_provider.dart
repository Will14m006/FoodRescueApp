import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/surplus_food_model.dart';
import 'auth_provider.dart';

/// Satu baris keranjang: makanan + jumlahnya.
class CartLine {
  final SurplusFood food;
  final int quantity;

  const CartLine({required this.food, required this.quantity});

  int get lineTotal => food.discountPrice * quantity;

  CartLine copyWith({int? quantity}) =>
      CartLine(food: food, quantity: quantity ?? this.quantity);
}

/// Keranjang belanja. Satu keranjang = satu toko, seperti GoFood: menambah
/// makanan dari toko lain akan menawarkan untuk mengosongkan keranjang.
///
/// Disimpan hanya di memori: keranjang yang hilang saat aplikasi ditutup
/// lebih baik daripada keranjang basi berisi porsi yang sudah habis.
///
/// P13: keranjang di-reset saat **akun berganti**. Tanpa ini, logout lalu
/// login sebagai orang lain di perangkat yang sama akan memperlihatkan isi
/// keranjang pembeli sebelumnya. Kunci reset memakai `id` (bukan objek user)
/// supaya mengedit profil tidak mengosongkan keranjang.
class CartNotifier extends Notifier<List<CartLine>> {
  @override
  List<CartLine> build() {
    ref.watch(currentUserProvider.select((user) => user?.id));
    return const [];
  }

  /// Toko keranjang saat ini, null = kosong.
  int? get merchantId => state.isEmpty ? null : state.first.food.merchantId;

  String? get merchantName => state.isEmpty ? null : state.first.food.merchantName;

  String? get merchantAddress =>
      state.isEmpty ? null : state.first.food.merchantAddress;

  int get deliveryFee => state.isEmpty ? 0 : state.first.food.deliveryFee;

  int get itemCount => state.fold(0, (sum, line) => sum + line.quantity);

  int get subtotal => state.fold(0, (sum, line) => sum + line.lineTotal);

  /// `false` kalau keranjang berisi makanan dari toko lain — pemanggil harus
  /// meminta konfirmasi sebelum memanggil [clear].
  bool canAdd(SurplusFood food) =>
      state.isEmpty || state.first.food.merchantId == food.merchantId;

  /// Tambah satu porsi. Mengembalikan `false` kalau beda toko atau kuota
  /// sudah penuh (pemanggil yang menampilkan pesan).
  bool add(SurplusFood food, {int quantity = 1}) {
    if (!canAdd(food)) return false;

    final index = state.indexWhere((line) => line.food.id == food.id);
    if (index < 0) {
      if (quantity > food.quota) return false;
      state = [...state, CartLine(food: food, quantity: quantity)];
      return true;
    }

    final current = state[index];
    final next = current.quantity + quantity;
    if (next > current.food.quota) return false;

    state = [
      for (var i = 0; i < state.length; i++)
        i == index ? current.copyWith(quantity: next) : state[i],
    ];
    return true;
  }

  /// Kurangi satu porsi; baris terakhir yang dikurangi akan dihapus.
  void decrease(int foodId) {
    final index = state.indexWhere((line) => line.food.id == foodId);
    if (index < 0) return;

    final current = state[index];
    if (current.quantity <= 1) {
      state = [
        for (final line in state)
          if (line.food.id != foodId) line,
      ];
      return;
    }
    state = [
      for (var i = 0; i < state.length; i++)
        i == index ? current.copyWith(quantity: current.quantity - 1) : state[i],
    ];
  }

  void remove(int foodId) {
    state = [
      for (final line in state)
        if (line.food.id != foodId) line,
    ];
  }

  void clear() => state = const [];
}

final cartProvider = NotifierProvider<CartNotifier, List<CartLine>>(
  CartNotifier.new,
);

/// Jumlah item di keranjang, dipakai badge dock.
final cartCountProvider = Provider<int>(
  (ref) => ref.watch(cartProvider).fold(0, (sum, line) => sum + line.quantity),
);
