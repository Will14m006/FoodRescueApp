import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/order_model.dart';
import '../models/surplus_food_model.dart';
import '../models/user_role.dart';
import '../repositories/admin_repository.dart';
import 'auth_provider.dart';

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return ApiAdminRepository(api: ref.watch(apiClientProvider));
});

final adminStatsProvider = FutureProvider<AdminStats>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null || user.role != UserRole.admin) {
    throw StateError('Hanya admin yang bisa melihat statistik.');
  }
  return ref.read(adminRepositoryProvider).stats(token: user.token);
});

/// Tab aktif di Pengguna: 0 = pembeli, 1 = merchant, 2 = semua.
/// Tab terpisah membuat admin tidak perlu menebak peran saat mencari akun
/// toko, padahal tugas utamanya justru mengelola merchant.
/// Penyaringan peran dilakukan di klien (lihat `AdminUsersTab`) — daftar admin
/// dimuat sekali, jadi berpindah tab tidak memicu request baru.
final adminUserTabProvider = StateProvider<int>((ref) => 0);

/// Detail satu user, dimuat saat bottom sheet dibuka.
final adminUserDetailProvider = FutureProvider.family<AdminUserDetail, int>((
  ref,
  userId,
) async {
  final user = ref.watch(currentUserProvider);
  if (user == null || user.role != UserRole.admin) {
    throw StateError('Hanya admin yang bisa melihat detail pengguna.');
  }
  return ref
      .read(adminRepositoryProvider)
      .userDetail(token: user.token, userId: userId);
});

/// Kata kunci pencarian user (email atau nama).
final adminUserSearchProvider = StateProvider<String>((ref) => '');

final adminUsersProvider = FutureProvider<List<AdminUser>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null || user.role != UserRole.admin) {
    throw StateError('Hanya admin yang bisa melihat daftar user.');
  }

  return ref
      .read(adminRepositoryProvider)
      .users(token: user.token, query: ref.watch(adminUserSearchProvider));
});

/// Semua makanan lintas toko.
final adminFoodsProvider = FutureProvider<List<SurplusFood>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null || user.role != UserRole.admin) {
    throw StateError('Hanya admin yang bisa melihat semua makanan.');
  }
  return ref.read(adminRepositoryProvider).foods(token: user.token);
});

/// Filter status di daftar pesanan admin.
final adminOrderFilterProvider = StateProvider<OrderStatus?>((ref) => null);

/// Semua pesanan lintas toko.
final adminOrdersProvider = FutureProvider<List<Order>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null || user.role != UserRole.admin) {
    throw StateError('Hanya admin yang bisa melihat semua pesanan.');
  }
  return ref
      .read(adminRepositoryProvider)
      .orders(token: user.token, status: ref.watch(adminOrderFilterProvider));
});

/// Tangguhkan / aktifkan akun lalu segarkan daftar.
Future<void> setUserActive(
  WidgetRef ref, {
  required int userId,
  required bool isActive,
}) async {
  final user = ref.read(currentUserProvider);
  if (user == null || user.role != UserRole.admin) {
    throw StateError('Hanya admin yang bisa mengubah akun.');
  }

  await ref
      .read(adminRepositoryProvider)
      .setUserActive(token: user.token, userId: userId, isActive: isActive);
  ref.invalidate(adminUsersProvider);
  ref.invalidate(adminStatsProvider);
  ref.invalidate(adminUserDetailProvider(userId));
}

/// Buat merchant baru (akun + toko), lalu segarkan daftar.
Future<AdminUser> createMerchant(
  WidgetRef ref, {
  required String name,
  required String email,
  required String password,
  required String storeName,
}) async {
  final user = ref.read(currentUserProvider);
  if (user == null || user.role != UserRole.admin) {
    throw StateError('Hanya admin yang bisa membuat akun merchant.');
  }

  final created = await ref
      .read(adminRepositoryProvider)
      .createMerchant(
        token: user.token,
        name: name,
        email: email,
        password: password,
        storeName: storeName,
      );
  ref.invalidate(adminUsersProvider);
  ref.invalidate(adminStatsProvider);
  return created;
}
