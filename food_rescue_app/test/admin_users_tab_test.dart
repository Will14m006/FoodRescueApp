// Test tab Pengguna admin: pemisahan tab pembeli/merchant dan pembuatan
// merchant baru. Repositori admin palsu supaya tidak menyentuh jaringan.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:food_rescue_app/models/order_model.dart';
import 'package:food_rescue_app/models/surplus_food_model.dart';
import 'package:food_rescue_app/models/user_role.dart';
import 'package:food_rescue_app/providers/admin_provider.dart';
import 'package:food_rescue_app/providers/auth_provider.dart';
import 'package:food_rescue_app/repositories/admin_repository.dart';
import 'package:food_rescue_app/repositories/auth_repository.dart';
import 'package:food_rescue_app/screens/admin/admin_users_tab.dart';

const _admin = AuthUser(
  id: 99,
  name: 'Admin',
  email: 'admin@test.com',
  role: UserRole.admin,
  token: 'token-admin',
);

class _FakeAdminRepo implements AdminRepository {
  final created = <String>[];
  final toggled = <(int, bool)>[];

  @override
  Future<AdminStats> stats({
    required String token,
    int? merchantId,
    DateTime? from,
    DateTime? to,
  }) async =>
      const AdminStats(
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

  @override
  Future<List<AdminUser>> users({
    required String token,
    UserRole? role,
    String? query,
  }) async => const [
    AdminUser(
      id: 1,
      name: 'Budi',
      email: 'budi@test.com',
      role: UserRole.buyer,
    ),
    AdminUser(
      id: 2,
      name: 'Toko Senja',
      email: 'toko@test.com',
      role: UserRole.merchant,
    ),
  ];

  @override
  Future<AdminUserDetail> userDetail({
    required String token,
    required int userId,
  }) async => AdminUserDetail(
    user: const AdminUser(
      id: 1,
      name: 'Budi',
      email: 'budi@test.com',
      role: UserRole.buyer,
    ),
    orders: 3,
    spent: 45000,
  );

  @override
  Future<AdminUser> createMerchant({
    required String token,
    required String name,
    required String email,
    required String password,
    required String storeName,
    String? phone,
  }) async {
    created.add(storeName);
    return AdminUser(id: 3, name: name, email: email, role: UserRole.merchant);
  }

  @override
  Future<AdminUser> setUserActive({
    required String token,
    required int userId,
    required bool isActive,
  }) async {
    toggled.add((userId, isActive));
    return AdminUser(
      id: userId,
      name: 'Budi',
      email: 'budi@test.com',
      role: UserRole.buyer,
      isActive: isActive,
    );
  }

  @override
  Future<List<SurplusFood>> foods({required String token}) async => const [];

  @override
  Future<List<Order>> orders({
    required String token,
    OrderStatus? status,
    DateTime? from,
    DateTime? to,
  }) async => const [];

  @override
  Future<void> updateMerchant({
    required String token,
    required int merchantId,
    String? address,
    int? deliveryFee,
  }) async {}
}

Future<ProviderContainer> _pumpTab(
  WidgetTester tester,
  _FakeAdminRepo repo,
) async {
  tester.view.physicalSize = const Size(800, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final container = ProviderContainer(
    overrides: [
      currentUserProvider.overrideWithValue(_admin),
      adminRepositoryProvider.overrideWithValue(repo),
    ],
  );
  addTearDown(container.dispose);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: Scaffold(body: AdminUsersTab())),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('tab Pembeli hanya menampilkan pembeli', (tester) async {
    await _pumpTab(tester, _FakeAdminRepo());

    expect(find.text('Budi'), findsOneWidget);
    expect(find.text('Toko Senja'), findsNothing);
  });

  testWidgets('tab Merchant menampilkan merchant + tombol buat akun', (
    tester,
  ) async {
    await _pumpTab(tester, _FakeAdminRepo());

    await tester.tap(find.text('Merchant'));
    await tester.pumpAndSettle();

    expect(find.text('Toko Senja'), findsOneWidget);
    expect(find.text('Budi'), findsNothing);
    expect(find.text('Buat akun merchant'), findsOneWidget);
  });

  testWidgets('form merchant mengirim storeName ke repositori', (tester) async {
    final repo = _FakeAdminRepo();
    await _pumpTab(tester, repo);

    await tester.tap(find.text('Merchant'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buat akun merchant'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'Sari');
    await tester.enterText(find.byType(TextFormField).at(1), 'Warung Sari');
    await tester.enterText(find.byType(TextFormField).at(2), 'sari@test.com');
    await tester.enterText(find.byType(TextFormField).at(3), '081234567890');
    await tester.enterText(find.byType(TextFormField).at(4), 'PasswordKuat123');
    await tester.tap(find.text('Buat Merchant'));
    await tester.pumpAndSettle();

    expect(repo.created, ['Warung Sari']);
  });

  testWidgets('form merchant menolak email tanpa @ sebelum kirim', (
    tester,
  ) async {
    final repo = _FakeAdminRepo();
    await _pumpTab(tester, repo);

    await tester.tap(find.text('Buat akun merchant'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'Sari');
    await tester.enterText(find.byType(TextFormField).at(1), 'Warung Sari');
    await tester.enterText(find.byType(TextFormField).at(2), 'bukan-email');
    await tester.enterText(find.byType(TextFormField).at(3), '081234567890');
    await tester.enterText(find.byType(TextFormField).at(4), 'PasswordKuat123');
    await tester.tap(find.text('Buat Merchant'));
    await tester.pumpAndSettle();

    expect(find.text('Format email tidak valid.'), findsOneWidget);
    expect(repo.created, isEmpty);
  });

  testWidgets('tangguhkan akun memanggil repositori lalu menutup sheet', (
    tester,
  ) async {
    final repo = _FakeAdminRepo();
    await _pumpTab(tester, repo);

    await tester.tap(find.text('Budi'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tangguhkan akun'));
    await tester.pumpAndSettle();

    // Dialog konfirmasi.
    await tester.tap(find.text('Tangguhkan'));
    await tester.pumpAndSettle();

    expect(repo.toggled, [(1, false)]);
    // Regresi: sheet sempat di-pop SEBELUM request, jadi aksi diam-diam gagal.
    expect(find.text('Tangguhkan akun'), findsNothing);
  });
}
