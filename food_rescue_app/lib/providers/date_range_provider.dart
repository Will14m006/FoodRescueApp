import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Periode cepat untuk filter dashboard.
enum DatePeriod { all, today, last7, thisMonth, lastMonth, custom }

extension DatePeriodLabel on DatePeriod {
  String get label => switch (this) {
        DatePeriod.all => 'Semua',
        DatePeriod.today => 'Hari ini',
        DatePeriod.last7 => '7 hari',
        DatePeriod.thisMonth => 'Bulan ini',
        DatePeriod.lastMonth => 'Bulan lalu',
        DatePeriod.custom => 'Pilih tanggal',
      };
}

/// Rentang waktu terpilih. `from`/`to` **inklusif** dan dalam waktu lokal;
/// saat dikirim ke server diubah ke UTC supaya batas hari tidak bergeser.
class DateRangeSelection {
  final DatePeriod period;
  final DateTime? from;
  final DateTime? to;

  const DateRangeSelection(this.period, {this.from, this.to});

  const DateRangeSelection.all() : this(DatePeriod.all);

  bool get isEmpty => from == null && to == null;

  factory DateRangeSelection.of(DatePeriod period, {DateTime? now}) {
    final today = _dateOnly(now ?? DateTime.now());
    return switch (period) {
      DatePeriod.all => const DateRangeSelection.all(),
      DatePeriod.today => DateRangeSelection(
          DatePeriod.today,
          from: today,
          to: _endOfDay(today),
        ),
      DatePeriod.last7 => DateRangeSelection(
          DatePeriod.last7,
          from: today.subtract(const Duration(days: 6)),
          to: _endOfDay(today),
        ),
      DatePeriod.thisMonth => DateRangeSelection(
          DatePeriod.thisMonth,
          from: DateTime(today.year, today.month, 1),
          to: _endOfDay(
            DateTime(today.year, today.month + 1, 0),
          ),
        ),
      DatePeriod.lastMonth => DateRangeSelection(
          DatePeriod.lastMonth,
          from: DateTime(today.year, today.month - 1, 1),
          to: _endOfDay(DateTime(today.year, today.month, 0)),
        ),
      DatePeriod.custom => const DateRangeSelection(DatePeriod.custom),
    };
  }

  /// Keterangan singkat untuk chip/dashboard.
  String get description {
    final f = from;
    final t = to;
    if (f == null && t == null) return 'Semua waktu';
    String fmt(DateTime d) => '${d.day}/${d.month}/${d.year}';
    if (f != null && t != null) return '${fmt(f)} - ${fmt(t)}';
    return f != null ? 'Sejak ${fmt(f)}' : 'Hingga ${fmt(t!)}';
  }

  Map<String, String> toQuery() => {
        if (from != null) 'from': from!.toUtc().toIso8601String(),
        if (to != null) 'to': to!.toUtc().toIso8601String(),
      };

  static DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static DateTime _endOfDay(DateTime value) => DateTime(
        value.year,
        value.month,
        value.day,
        23,
        59,
        59,
        999,
      );
}

/// Filter dashboard admin.
final adminRangeProvider = StateProvider<DateRangeSelection>(
  (ref) => const DateRangeSelection.all(),
);

/// Filter dashboard toko.
final merchantRangeProvider = StateProvider<DateRangeSelection>(
  (ref) => const DateRangeSelection.all(),
);
