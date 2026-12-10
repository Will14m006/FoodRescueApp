// Filter dashboard admin: pemilihan toko harus mengubah request statistik
// (per toko vs semua) dan ringkasan per toko dihitung dari data yang ada.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:food_rescue_app/models/order_model.dart';
import 'package:food_rescue_app/models/surplus_food_model.dart';
import 'package:food_rescue_app/models/user_role.dart';
import 'package:food_rescue_app/providers/admin_provider.dart';
import 'package:food_rescue_app/providers/auth_provider.dart';
import 'package:food_rescue_app/repositories/admin_repository.dart';
import 'package:food_rescue_app/repositories/auth_repository.dart';

const _admin = AuthUser(
  id: 99,
  name: 'Admin',
  email: 'admin@test.com',
  role: UserRole.admin,
  token: 'token-admin',
);

SurplusFood _food({
  required int id,
  required int merchantId,
  required String store,
}) {
  return SurplusFood(
    id: id,
    merchantId: merchantId,
    merchantName: store,
    name: 'Nasi Sisa',
    description: 'Layak makan.',
    originalPrice: 20000,
    discountPrice: 8000,
    quota: 3,
    pickupWindow: '19:00 - 21:00',
  );
}

Order _order({
  required int id,
  required int merchantId,
  required String store,
  required int total,
  OrderStatus status = OrderStatus.completed,
}) {
  return Order(
    id: id,
    buyerName: 'Budi',
    surplusFoodName: 'Nasi Sisa',
    merchantId: merchantId,
    merchantName: store,
    quantity: 1,
    totalPrice: total,
    status: status,
    createdAt: DateTime(2026, 1, 1),
  );
}

class _ScopedAdminRepo implements AdminRepository {
  _ScopedAdminRepo({required this.rows, required this.kitchen});

  final List<Order> rows;
  final List<SurplusFood> kitchen;

  /// `merchantId` yang diterima `stats` — null berarti seluruh platform.
  final receivedScopes = <int?>[];

  /// Rentang tanggal yang dikirim ke `stats`.
  final receivedRanges = <(DateTime?, DateTime?)>[];

  @override
  Future<AdminStats> stats({
    required String token,
    int? merchantId,
    DateTime? from,
    DateTime? to,
  }) async {
    receivedScopes.add(merchantId);
    receivedRanges.add((from, to));
    return const AdminStats(
      totalUsers: 0,
      buyers: 0,
      merchants: 0,
      admins: 0,
      stores: 0,
      activeFoods: 0,
      remainingQuota: 0,
      totalOrders: 0,
      pendingOrders: 0,
      completedOrders: 0,
      cancelledOrders: 0,
      revenue: 0,
    );
  }

  @override
  Future<List<SurplusFood>> foods({required String token}) async => kitchen;

  @override
  Future<List<Order>> orders({
    required String token,
    OrderStatus? status,
    DateTime? from,
    DateTime? to,
  }) async => rows;

  @override
  Future<void> updateMerchant({
    required String token,
    required int merchantId,
    String? address,
    int? deliveryFee,
  }) async {}

  @override
  Future<List<AdminUser>> users({
    required String token,
    UserRole? role,
    String? query,
  }) async => const [];

  @override
  Future<AdminUserDetail> userDetail({
    required String token,
    required int userId,
  }) async => throw UnimplementedError();

  @override
  Future<AdminUser> setUserActive({
    required String token,
    required int userId,
    required bool isActive,
  }) async => throw UnimplementedError();

  @override
  Future<AdminUser> createMerchant({
    required String token,
    required String name,
    required String email,
    required String password,
    required String storeName,
    String? phone,
  }) async => throw UnimplementedError();
}

ProviderContainer _container(_ScopedAdminRepo repo) {
  final container = ProviderContainer(
    overrides: [
      currentUserProvider.overrideWithValue(_admin),
      adminRepositoryProvider.overrideWithValue(repo),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  test(
    'stats default = seluruh platform, memilih toko mengirim merchantId',
    () async {
      final repo = _ScopedAdminRepo(rows: const [], kitchen: const []);
      final container = _container(repo);

      await container.read(adminStatsProvider.future);
      expect(repo.receivedScopes, [null]);

      container.read(adminScopeProvider.notifier).state = 7;
      await container.read(adminStatsProvider.future);
      expect(repo.receivedScopes.last, 7);
    },
  );

  test(
    'ringkasan per toko: pendapatan tanpa pesanan batal, pending dipisah',
    () async {
      final repo = _ScopedAdminRepo(
        kitchen: [
          _food(id: 1, merchantId: 10, store: 'Warung A'),
          _food(id: 2, merchantId: 20, store: 'Warung B'),
        ],
        rows: [
          _order(id: 1, merchantId: 10, store: 'Warung A', total: 16000),
          _order(
            id: 2,
            merchantId: 10,
            store: 'Warung A',
            total: 8000,
            status: OrderStatus.pending,
          ),
          // Batal: tidak dihitung sebagai pendapatan.
          _order(
            id: 3,
            merchantId: 10,
            store: 'Warung A',
            total: 999999,
            status: OrderStatus.cancelled,
          ),
        ],
      );
      final container = _container(repo);

      final stores = await container.read(adminStoresProvider.future);
      expect(stores.map((s) => s.storeName), ['Warung A', 'Warung B']);

      final a = stores.firstWhere((s) => s.merchantId == 10);
      expect(a.orders, 3);
      expect(a.revenue, 24000);
      expect(a.pending, 1);

      // Toko tanpa pesanan tetap muncul supaya bisa dipilih.
      final b = stores.firstWhere((s) => s.merchantId == 20);
      expect(b.orders, 0);
      expect(b.revenue, 0);
    },
  );
}
