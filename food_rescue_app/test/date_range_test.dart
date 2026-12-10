import 'package:flutter_test/flutter_test.dart';
import 'package:food_rescue_app/providers/date_range_provider.dart';

void main() {
  // Tanggal tetap supaya hasil tidak bergantung waktu mesin uji.
  final now = DateTime(2026, 3, 15, 10, 30);

  test('periode hari ini = 00:00 sampai 23:59:59.999', () {
    final range = DateRangeSelection.of(DatePeriod.today, now: now);
    expect(range.from, DateTime(2026, 3, 15));
    expect(range.to, DateTime(2026, 3, 15, 23, 59, 59, 999));
  });

  test('7 hari terakhir mencakup hari ini', () {
    final range = DateRangeSelection.of(DatePeriod.last7, now: now);
    expect(range.from, DateTime(2026, 3, 9));
    expect(range.to, DateTime(2026, 3, 15, 23, 59, 59, 999));
  });

  test('bulan ini = tanggal 1 sampai akhir bulan', () {
    final range = DateRangeSelection.of(DatePeriod.thisMonth, now: now);
    expect(range.from, DateTime(2026, 3, 1));
    expect(range.to, DateTime(2026, 3, 31, 23, 59, 59, 999));
  });

  test('bulan lalu menyeberangi tahun', () {
    final range = DateRangeSelection.of(
      DatePeriod.lastMonth,
      now: DateTime(2026, 1, 10),
    );
    expect(range.from, DateTime(2025, 12, 1));
    expect(range.to, DateTime(2025, 12, 31, 23, 59, 59, 999));
  });

  test('semua = tanpa batas', () {
    final range = DateRangeSelection.of(DatePeriod.all, now: now);
    expect(range.isEmpty, isTrue);
    expect(range.toQuery(), isEmpty);
    expect(range.description, 'Semua waktu');
  });

  test('query memakai UTC', () {
    final range = DateRangeSelection(
      DatePeriod.custom,
      from: DateTime(2026, 3, 1),
      to: DateTime(2026, 3, 31, 23, 59, 59, 999),
    );
    final query = range.toQuery();
    expect(query['from'], endsWith('Z'));
    expect(query['to'], endsWith('Z'));
    expect(
      DateTime.parse(query['from']!).isAtSameMomentAs(
        DateTime(2026, 3, 1).toUtc(),
      ),
      isTrue,
    );
  });
}
