// Regresi: mengubah stok & edit detail menu di dashboard merchant tidak boleh
// memunculkan assert `_dependents.isEmpty` (layar merah) setelah sheet/dialog
// ditutup. Penyebab lama: TextEditingController di-dispose tepat setelah sheet
// ditutup, padahal animasi tutupnya masih memakai TextField.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:food_rescue_app/models/surplus_food_model.dart';
import 'package:food_rescue_app/providers/merchant_provider.dart';
import 'package:food_rescue_app/repositories/merchant_repository.dart';
import 'package:food_rescue_app/screens/merchant_dashboard_screen.dart';

import 'support/fakes.dart';

/// Repo palsu dengan satu menu contoh dan profil toko terisi.
class _SeededRepo extends FakeMerchantRepository {
  _SeededRepo()
    : super.seeded(
        const SurplusFood(
          id: 1,
          merchantName: 'Mama Donut',
          name: 'Chocolate Frappe',
          description: 'Cokelat dingin.',
          originalPrice: 20000,
          discountPrice: 15000,
          quota: 3,
          pickupWindow: '19:00 - 21:00',
        ),
      );

  @override
  Future<MerchantProfile?> profile({required String token}) async =>
      const MerchantProfile(storeName: 'Mama Donut');
}

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...await sessionOverrides(),
        merchantRepositoryProvider.overrideWithValue(_SeededRepo()),
      ],
      child: const MaterialApp(home: MerchantDashboardScreen()),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Kelola').first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('ubah stok menu tidak memunculkan layar merah', (tester) async {
    await _pump(tester);

    await tester.tap(find.text('Ubah stok'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '7');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('edit detail menu (harga) tidak memunculkan layar merah', (
    tester,
  ) async {
    await _pump(tester);

    await tester.tap(find.text('Edit detail'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '15000'), '12000');
    await tester.tap(find.text('Simpan Perubahan'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('tambah makanan tidak memunculkan layar merah', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...await sessionOverrides(),
          merchantRepositoryProvider.overrideWithValue(_SeededRepo()),
        ],
        child: const MaterialApp(home: MerchantDashboardScreen()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Tambah'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Nama makanan'),
      'Roti Baru',
    );
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Roti Baru'), findsOneWidget);
  });
}
