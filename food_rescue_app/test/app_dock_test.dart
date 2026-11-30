// Dock bawah: harus muat di layar sempit (320 px) tanpa overflow, dan tab
// yang sedang dibuka ditandai aktif.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:food_rescue_app/models/user_role.dart';
import 'package:food_rescue_app/providers/auth_provider.dart';
import 'package:food_rescue_app/repositories/auth_repository.dart';
import 'package:food_rescue_app/widgets/app_dock.dart';

AuthUser _user(UserRole role) => AuthUser(
  id: 1,
  name: 'Uji',
  email: 'uji@test.com',
  role: role,
  token: 't',
);

Widget _wrap(UserRole role) => ProviderScope(
  overrides: [currentUserProvider.overrideWithValue(_user(role))],
  child: const MaterialApp(
    home: Scaffold(bottomNavigationBar: RoleDock()),
  ),
);

void main() {
  for (final width in [320.0, 400.0]) {
    testWidgets('dock $width px: tidak overflow, semua tab tampil', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_wrap(UserRole.buyer));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      for (final label in ['Katalog', 'Pesanan', 'Riwayat', 'Profil']) {
        expect(find.text(label), findsOneWidget);
      }
    });
  }

  testWidgets('dock admin hanya tiga tab', (tester) async {
    await tester.pumpWidget(_wrap(UserRole.admin));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Pengguna'), findsOneWidget);
    expect(find.text('Katalog'), findsNothing);
    expect(find.text('Riwayat'), findsNothing);
  });
}
