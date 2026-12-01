import '../db/database.dart';

/// Bentuk JSON yang dikirim ke klien.
///
/// Semua mapper ada di satu tempat supaya kontrak API tidak tersebar di
/// beberapa route — dan supaya field yang tidak boleh keluar (hash password)
/// tidak bisa "tidak sengaja" ikut di salah satu endpoint.

/// URL foto menu. Relatif (`/uploads/x.jpg`) supaya host server boleh
/// berubah tanpa menyentuh database; klien menempelkan base URL-nya sendiri.
String? _imageUrl(String? file) => file == null ? null : '/uploads/$file';

Map<String, dynamic> userJson(User user) => {
  'id': user.id,
  'email': user.email,
  'name': user.name,
  'role': user.role.name,
  'isActive': user.isActive,
  'phone': user.phone,
  'address': user.address,
  'createdAt': user.createdAt.toUtc().toIso8601String(),
};

Map<String, dynamic> merchantJson(Merchant merchant) => {
  'id': merchant.id,
  'storeName': merchant.storeName,
  'address': merchant.address,
  'deliveryFee': merchant.deliveryFee,
  'ownerId': merchant.ownerId,
  'createdAt': merchant.createdAt.toUtc().toIso8601String(),
};

/// Katalog publik. `quota` adalah sisa porsi nyata — bukan angka karangan.
Map<String, dynamic> foodJson(
  SurplusFood food, {
  required String merchantName,
  String? merchantAddress,
  int deliveryFee = 0,
}) => {
  'id': food.id,
  'merchantId': food.merchantId,
  'merchantName': merchantName,
  'merchantAddress': merchantAddress,
  'deliveryFee': deliveryFee,
  'name': food.name,
  'description': food.description,
  'originalPrice': food.originalPrice,
  'discountPrice': food.discountPrice,
  'quota': food.quota,
  'pickupWindow': food.pickupWindow,
  'isActive': food.isActive,
  'imageUrl': _imageUrl(food.imageFile),
  'createdAt': food.createdAt.toUtc().toIso8601String(),
};

/// Satu baris keranjang yang tersimpan. Harga disalin saat checkout supaya
/// riwayat tidak berubah saat merchant mengedit menu.
Map<String, dynamic> orderItemJson(OrderItem item) => {
  'foodId': item.foodId,
  'foodName': item.foodName,
  'quantity': item.quantity,
  'unitPrice': item.unitPrice,
  'lineTotal': item.lineTotal,
};

Map<String, dynamic> orderJson(
  Order order, {
  required String buyerName,
  required String foodName,
  required String merchantName,

  /// Id toko, dipakai admin untuk mengelompokkan pesanan per toko. Bukan data
  /// sensitif: id toko memang publik di katalog.
  int? merchantId,
  String? merchantAddress,
  List<OrderItem> items = const [],
  String? promoTitle,

  /// Kode pick-up hanya untuk pembeli. Merchant yang bisa melihat kode tidak
  /// perlu meminta kode dari pembeli saat verifikasi — tombol "Selesai" jadi
  /// formalitas tanpa bukti serah-terima.
  bool includePickupCode = false,
}) => {
  'id': order.id,
  if (includePickupCode) 'pickupCode': order.pickupCode,
  'buyerId': order.buyerId,
  'buyerName': buyerName,
  'foodId': order.foodId,
  'foodName': foodName,
  'merchantId': merchantId,
  'merchantName': merchantName,
  'merchantAddress': merchantAddress,
  'quantity': order.quantity,
  'subtotal': order.subtotal,
  'discount': order.discount,
  'deliveryFee': order.deliveryFee,
  'totalPrice': order.totalPrice,
  'fulfillment': order.fulfillment,
  'deliveryAddress': order.deliveryAddress,
  'note': order.note,
  'promoId': order.promoId,
  'promoTitle': promoTitle,
  'paymentStatus': order.paymentStatus,
  'items': items.map(orderItemJson).toList(),
  'status': order.status.name,
  'createdAt': order.createdAt.toUtc().toIso8601String(),
};

/// Promo seperti yang dilihat pembeli: hanya aturan yang relevan, tanpa
/// kolom audit. `discount` = perkiraan potongan untuk belanja saat ini (0 kalau
/// belum bisa dihitung).
Map<String, dynamic> promoJson(Promo promo) => {
  'id': promo.id,
  'title': promo.title,
  'description': promo.description,
  'type': promo.type,
  'value': promo.value,
  'maxDiscount': promo.maxDiscount,
  'minSpend': promo.minSpend,
  'appliesTo': promo.appliesTo,
  'isActive': promo.isActive,
  'validFrom': promo.validFrom?.toUtc().toIso8601String(),
  'validUntil': promo.validUntil?.toUtc().toIso8601String(),
  'firstOrderOnly': promo.firstOrderOnly,
  'newAccountDays': promo.newAccountDays,
  'maxUsesPerUser': promo.maxUsesPerUser,
  'createdAt': promo.createdAt.toUtc().toIso8601String(),
};
