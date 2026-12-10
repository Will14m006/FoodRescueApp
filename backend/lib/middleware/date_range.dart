import 'package:drift/drift.dart';
import 'package:shelf/shelf.dart';

import 'api_response.dart';

/// Rentang waktu opsional dari query `?from=<ISO-8601>&to=<ISO-8601>`.
///
/// Dipakai dashboard admin & toko supaya pendapatan/pesanan bisa dilihat per
/// hari, bulan, atau rentang bebas. Keduanya **inklusif**; tanpa parameter
/// berarti seluruh riwayat.
///
/// Nilai dikirim sebagai instan UTC dari klien (`DateTime.toUtc()`), jadi
/// perbedaan zona waktu perangkat tidak menggeser batas hari.
({DateTime? from, DateTime? to}) readDateRange(Request request) {
  DateTime? parse(String key) {
    final raw = request.url.queryParameters[key]?.trim();
    if (raw == null || raw.isEmpty) return null;
    final value = DateTime.tryParse(raw);
    if (value == null) {
      throw ApiException(
        422,
        'Parameter "$key" harus tanggal ISO-8601.',
        code: 'invalid_$key',
      );
    }
    return value.toUtc();
  }

  final from = parse('from');
  final to = parse('to');
  if (from != null && to != null && from.isAfter(to)) {
    throw const ApiException(
      422,
      'Parameter "from" tidak boleh melewati "to".',
      code: 'invalid_range',
    );
  }
  return (from: from, to: to);
}

/// Ekspresi WHERE untuk kolom waktu, atau `null` kalau rentang kosong.
Expression<bool>? rangeScope(
  ({DateTime? from, DateTime? to}) range,
  Expression<DateTime> column,
) {
  final from = range.from;
  final to = range.to;
  if (from == null && to == null) return null;

  Expression<bool>? expression;
  if (from != null) expression = column.isBiggerOrEqualValue(from);
  if (to != null) {
    final end = column.isSmallerOrEqualValue(to);
    expression = expression == null ? end : expression & end;
  }
  return expression;
}
