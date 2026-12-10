// Uji halaman voucher: yang tidak memenuhi syarat tidak bisa dipilih dan
// alasannya ditampilkan; yang memenuhi syarat mengembalikan id promo.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:food_rescue_app/repositories/order_repository.dart';
import 'package:food_rescue_app/screens/voucher_screen.dart';

const _promos = [
  PromoOption(
    id: 1,
    title: 'Diskon 20%',
    description: '',
    eligible: true,
    discount: 10000,
  ),
  PromoOption(
    id: 2,
    title: 'Gratis ongkir',
    description: '',
    eligible: false,
    discount: 0,
    reason: 'Promo hanya untuk pesanan antar.',
  ),
];

class _Harness {
  VoucherSelection? result;
  var opened = false;
}

Future<void> _pump(
  WidgetTester tester,
  _Harness harness, {
  int? selectedId,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              harness.opened = true;
              harness.result = await openVoucherScreen(
                context,
                promos: _promos,
                selectedId: selectedId,
              );
            },
            child: const Text('Buka'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Buka'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('voucher tak memenuhi syarat terkunci dan menampilkan alasan',
      (tester) async {
    final harness = _Harness();
    await _pump(tester, harness);

    expect(find.text('Pilih Voucher'), findsOneWidget);
    expect(find.text('Diskon 20%'), findsOneWidget);
    expect(find.text('Hemat Rp 10.000'), findsOneWidget);
    expect(find.text('Promo hanya untuk pesanan antar.'), findsOneWidget);

    await tester.tap(find.text('Gratis ongkir'));
    await tester.pumpAndSettle();

    // Halaman tidak tertutup: voucher terkunci memang tidak bisa ditekan.
    expect(find.text('Pilih Voucher'), findsOneWidget);
    expect(harness.result, isNull);
  });

  testWidgets('voucher memenuhi syarat mengembalikan id promo', (tester) async {
    final harness = _Harness();
    await _pump(tester, harness);

    await tester.tap(find.text('Diskon 20%'));
    await tester.pumpAndSettle();

    expect(find.text('Pilih Voucher'), findsNothing);
    expect(harness.result?.promoId, 1);
  });

  testWidgets('"Tanpa voucher" mengembalikan pilihan kosong', (tester) async {
    final harness = _Harness();
    await _pump(tester, harness, selectedId: 1);

    await tester.tap(find.text('Tanpa voucher'));
    await tester.pumpAndSettle();

    expect(harness.result, isNotNull);
    expect(harness.result!.promoId, isNull);
  });
}
