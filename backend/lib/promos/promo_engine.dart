import 'package:drift/drift.dart';

import '../db/database.dart';
import '../middleware/api_response.dart';

/// Hasil penilaian promo untuk satu keranjang.
///
/// `reason` null = promo bisa dipakai. Selain itu pesan siap tampil ke pembeli,
/// ditulis di server supaya aturan tidak bisa dibaca dari kode klien.
class PromoResult {
  const PromoResult(this.discount, {this.reason, this.viaDelivery = false});

  final int discount;
  final String? reason;
  final bool viaDelivery;

  bool get eligible => reason == null;
}

/// Hitung potongan promo. **Semua** aturan dinilai di sini: klien hanya
/// mengirim id promo, tidak pernah nominal diskon.
///
/// Ongkir tidak pernah ikut dihitung sebagai subtotal promo (kecuali
/// `freeDelivery`), jadi promo persen tidak bisa dipakai untuk menggratiskan
/// pengiriman tanpa aturan yang jelas.
Future<PromoResult> evaluatePromo(
  AppDatabase db, {
  required Promo promo,
  required User buyer,
  required int subtotal,
  required int deliveryFee,
  required bool isDelivery,
  DateTime? now,
}) async {
  final at = now ?? DateTime.now();

  if (!promo.isActive) {
    return const PromoResult(0, reason: 'Promo sudah tidak aktif.');
  }
  if (promo.validFrom != null && at.isBefore(promo.validFrom!)) {
    return const PromoResult(0, reason: 'Promo belum berlaku.');
  }
  if (promo.validUntil != null && at.isAfter(promo.validUntil!)) {
    return const PromoResult(0, reason: 'Promo sudah berakhir.');
  }
  if (promo.appliesTo == 'delivery' && !isDelivery) {
    return const PromoResult(0, reason: 'Promo hanya untuk pesanan antar.');
  }
  if (promo.appliesTo == 'pickup' && isDelivery) {
    return const PromoResult(0, reason: 'Promo hanya untuk ambil di toko.');
  }
  if (subtotal < promo.minSpend) {
    return PromoResult(
      0,
      reason:
          'Minimal belanja ${_rupiah(promo.minSpend)} untuk memakai promo ini.',
    );
  }

  if (promo.firstOrderOnly) {
    final previous = await (db.selectOnly(db.orders)
          ..addColumns([db.orders.id.count()])
          ..where(db.orders.buyerId.equals(buyer.id))
          ..where(db.orders.status.equalsValue(OrderStatus.cancelled).not()))
        .getSingle()
        .then((row) => row.read(db.orders.id.count()) ?? 0);
    if (previous > 0) {
      return const PromoResult(0, reason: 'Promo hanya untuk pesanan pertama.');
    }
  }

  if (promo.newAccountDays > 0) {
    final age = at.difference(buyer.createdAt).inDays;
    if (age > promo.newAccountDays) {
      return PromoResult(
        0,
        reason:
            'Promo hanya untuk akun baru (maksimal '
            '${promo.newAccountDays} hari).',
      );
    }
  }

  if (promo.maxUsesPerUser > 0) {
    final used = await (db.selectOnly(db.orders)
          ..addColumns([db.orders.id.count()])
          ..where(db.orders.buyerId.equals(buyer.id))
          ..where(db.orders.promoId.equals(promo.id))
          ..where(db.orders.status.equalsValue(OrderStatus.cancelled).not()))
        .getSingle()
        .then((row) => row.read(db.orders.id.count()) ?? 0);
    if (used >= promo.maxUsesPerUser) {
      return const PromoResult(0, reason: 'Kamu sudah memakai promo ini.');
    }
  }

  final int discount;
  switch (promo.type) {
    case 'freeDelivery':
      if (!isDelivery) {
        return const PromoResult(0, reason: 'Promo ini untuk gratis ongkir.');
      }
      discount = deliveryFee;
    case 'nominal':
      discount = promo.value < subtotal ? promo.value : subtotal;
    default: // percent
      var raw = (subtotal * promo.value) ~/ 100;
      if (promo.maxDiscount > 0 && raw > promo.maxDiscount) {
        raw = promo.maxDiscount;
      }
      discount = raw < subtotal ? raw : subtotal;
  }

  if (discount <= 0) {
    return const PromoResult(0, reason: 'Promo tidak memberi potongan.');
  }
  if (subtotal - discount < 0) {
    throw const ApiException(500, 'Perhitungan promo tidak konsisten.');
  }
  return PromoResult(discount, viaDelivery: promo.type == 'freeDelivery');
}

/// Promo yang **mungkin** dipakai pembeli untuk keranjang ini.
///
/// Promo yang gagal syarat tetap dikirim dengan `reason` supaya pembeli tahu
/// kenapa tidak bisa dipilih — lebih jujur daripada disembunyikan.
Future<List<Map<String, dynamic>>> availablePromos(
  AppDatabase db, {
  required User buyer,
  required int subtotal,
  required int deliveryFee,
  required bool isDelivery,
}) async {
  final rows = await (db.select(db.promos)
        ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
      .get();

  final result = <Map<String, dynamic>>[];
  for (final promo in rows) {
    final evaluated = await evaluatePromo(
      db,
      promo: promo,
      buyer: buyer,
      subtotal: subtotal,
      deliveryFee: deliveryFee,
      isDelivery: isDelivery,
    );
    result.add({
      'id': promo.id,
      'title': promo.title,
      'description': promo.description,
      'type': promo.type,
      'value': promo.value,
      'minSpend': promo.minSpend,
      'appliesTo': promo.appliesTo,
      'eligible': evaluated.eligible,
      'discount': evaluated.eligible ? evaluated.discount : 0,
      'reason': evaluated.reason,
    });
  }
  return result;
}

/// "Rp 50.000" — dipakai di pesan alasan promo. Ditulis di sini supaya
/// backend tidak bergantung pada `Formatters` milik aplikasi.
String _rupiah(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return 'Rp ${value < 0 ? '-' : ''}$buffer';
}
