import '../core/network/api_exception.dart';

/// Satu baris di dalam pesanan, dari `items` di JSON pesanan.
class OrderItem {
  final int foodId;
  final String foodName;
  final int quantity;
  final int unitPrice;
  final int lineTotal;

  const OrderItem({
    required this.foodId,
    required this.foodName,
    required this.quantity,
    required this.unitPrice,
    required this.lineTotal,
  });

  factory OrderItem.fromJson(Map<String, dynamic> json) {
    final quantity = json['quantity'];
    final unitPrice = json['unitPrice'];
    if (quantity is! int || unitPrice is! int) {
      throw const ApiException('Rincian pesanan tidak valid.');
    }
    return OrderItem(
      foodId: json['foodId'] as int? ?? 0,
      foodName: (json['foodName'] as String?)?.trim().isNotEmpty == true
          ? json['foodName'] as String
          : 'Makanan surplus',
      quantity: quantity,
      unitPrice: unitPrice,
      lineTotal: json['lineTotal'] as int? ?? unitPrice * quantity,
    );
  }
}

/// Cara pengambilan pesanan.
enum Fulfillment { pickup, delivery }

extension FulfillmentX on Fulfillment {
  String get jsonValue => name;

  String get label => this == Fulfillment.pickup
      ? 'Ambil di toko'
      : 'Diantar (ongkir)';

  static Fulfillment fromJsonValue(String? value) =>
      value == 'delivery' ? Fulfillment.delivery : Fulfillment.pickup;
}

/// Status pesanan — harus sama dengan `OrderStatus` di backend.
///
/// Alur: `pending` (dibuat, menunggu toko) → `preparing` (toko terima) →
/// `ready` (siap diambil/diantar) → `completed` (pembeli masukkan kode).
/// `cancelled` hanya bisa sebelum `ready`.
enum OrderStatus { pending, preparing, ready, completed, cancelled }

extension OrderStatusX on OrderStatus {
  String get label {
    switch (this) {
      case OrderStatus.pending:
        return 'MENUNGGU TOKO';
      case OrderStatus.preparing:
        return 'DISIAPKAN';
      case OrderStatus.ready:
        return 'SIAP DIAMBIL';
      case OrderStatus.completed:
        return 'SELESAI';
      case OrderStatus.cancelled:
        return 'DIBATALKAN';
    }
  }

  /// Penjelasan satu kalimat untuk pembeli.
  String get buyerHint {
    switch (this) {
      case OrderStatus.pending:
        return 'Menunggu restoran mengonfirmasi pesananmu.';
      case OrderStatus.preparing:
        return 'Restoran sedang mempersiapkan pesananmu.';
      case OrderStatus.ready:
        return 'Pesanan siap! Masukkan kode dari restoran untuk menyelesaikan.';
      case OrderStatus.completed:
        return 'Pesanan selesai. Terima kasih sudah menyelamatkan makanan!';
      case OrderStatus.cancelled:
        return 'Pesanan dibatalkan.';
    }
  }

  /// Masih berjalan (tampil di tab Pesanan, bukan Riwayat).
  bool get isActive =>
      this == OrderStatus.pending ||
      this == OrderStatus.preparing ||
      this == OrderStatus.ready;

  String get jsonValue {
    switch (this) {
      case OrderStatus.pending:
        return 'pending';
      case OrderStatus.preparing:
        return 'preparing';
      case OrderStatus.ready:
        return 'ready';
      case OrderStatus.completed:
        return 'completed';
      case OrderStatus.cancelled:
        return 'cancelled';
    }
  }

  static OrderStatus fromJsonValue(String? value) {
    switch (value) {
      case 'preparing':
        return OrderStatus.preparing;
      case 'ready':
        return OrderStatus.ready;
      case 'completed':
        return OrderStatus.completed;
      case 'cancelled':
        return OrderStatus.cancelled;
      default:
        return OrderStatus.pending;
    }
  }

  /// Warna badge: selesai hijau, menunggu oranye, siap biru, batal merah.
  int get colorValue {
    switch (this) {
      case OrderStatus.pending:
        return 0xFFF5A524;
      case OrderStatus.preparing:
        return 0xFF0E9F6E;
      case OrderStatus.ready:
        return 0xFF2F80ED;
      case OrderStatus.completed:
        return 0xFF30A46C;
      case OrderStatus.cancelled:
        return 0xFFE5484D;
    }
  }
}

class Order {
  final int id;

  /// Null untuk merchant: kode pick-up hanya untuk pembeli & admin. Merchant
  /// yang melihat kode tidak perlu memintanya, jadi verifikasi jadi kosong.
  final String? pickupCode;
  final int buyerId;
  final String buyerName;

  /// Makanan pertama — dipakai kartu ringkas. Rincian lengkap ada di [items].
  final int foodId;
  final String surplusFoodName;
  final String merchantName;
  final String? merchantAddress;

  /// Id toko. Dipakai admin untuk mengelompokkan pesanan per toko; 0 = tidak
  /// diketahui (cache dari versi lama).
  final int merchantId;
  final int quantity;
  final int subtotal;
  final int discount;
  final int deliveryFee;
  final int totalPrice;
  final Fulfillment fulfillment;
  final String? deliveryAddress;
  final String? note;
  final String? promoTitle;
  final bool isPaid;
  final List<OrderItem> items;
  final OrderStatus status;
  final DateTime createdAt;

  /// Bukti pengambilan (foto kamera) — **hanya lokal**, disimpan sebagai
  /// base64 di perangkat. Backend tidak menyimpan gambar; kode pick-up tetap
  /// satu-satunya bukti yang diverifikasi server.
  final String? proofPhoto;

  const Order({
    required this.id,
    required this.buyerName,
    required this.surplusFoodName,
    required this.quantity,
    required this.totalPrice,
    required this.status,
    required this.createdAt,
    this.buyerId = 0,
    this.foodId = 0,
    this.merchantName = 'Mitra Food Rescue',
    this.merchantId = 0,
    this.merchantAddress,
    this.subtotal = 0,
    this.discount = 0,
    this.deliveryFee = 0,
    this.fulfillment = Fulfillment.pickup,
    this.deliveryAddress,
    this.note,
    this.promoTitle,
    this.isPaid = false,
    this.items = const [],
    this.proofPhoto,
    this.pickupCode,
  });

  Order copyWith({
    OrderStatus? status,
    String? proofPhoto,
    String? buyerName,
    String? surplusFoodName,
    Fulfillment? fulfillment,
    bool? isPaid,
  }) {
    return Order(
      id: id,
      pickupCode: pickupCode,
      buyerId: buyerId,
      buyerName: buyerName ?? this.buyerName,
      foodId: foodId,
      surplusFoodName: surplusFoodName ?? this.surplusFoodName,
      merchantName: merchantName,
      merchantId: merchantId,
      merchantAddress: merchantAddress,
      subtotal: subtotal,
      discount: discount,
      deliveryFee: deliveryFee,
      fulfillment: fulfillment ?? this.fulfillment,
      deliveryAddress: deliveryAddress,
      note: note,
      promoTitle: promoTitle,
      isPaid: isPaid ?? this.isPaid,
      items: items,
      quantity: quantity,
      totalPrice: totalPrice,
      status: status ?? this.status,
      createdAt: createdAt,
      proofPhoto: proofPhoto ?? this.proofPhoto,
    );
  }

  /// Dari `GET /orders` (dan `POST /orders`).
  factory Order.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final pickupCode = json['pickupCode'];
    final quantity = json['quantity'];
    final totalPrice = json['totalPrice'];
    final createdAt = json['createdAt'];

    if (id is! int) throw const ApiException('ID pesanan tidak valid.');
    if (pickupCode != null && (pickupCode is! String || pickupCode.isEmpty)) {
      throw const ApiException('Kode pick-up tidak diterima.');
    }
    if (quantity is! int || quantity < 1) {
      throw const ApiException('Jumlah pesanan tidak valid.');
    }
    if (totalPrice is! int || totalPrice < 0) {
      throw const ApiException('Total pesanan tidak valid.');
    }
    final created = createdAt is String ? DateTime.tryParse(createdAt) : null;
    if (created == null) {
      throw const ApiException('Waktu pesanan tidak valid.');
    }

    final rawItems = json['items'];

    return Order(
      id: id,
      pickupCode: pickupCode,
      buyerId: json['buyerId'] as int? ?? 0,
      buyerName: (json['buyerName'] as String?)?.trim().isNotEmpty == true
          ? json['buyerName'] as String
          : 'Pembeli',
      foodId: json['foodId'] as int? ?? 0,
      surplusFoodName: (json['foodName'] as String?)?.trim().isNotEmpty == true
          ? json['foodName'] as String
          : 'Makanan surplus',
      merchantName: (json['merchantName'] as String?)?.trim().isNotEmpty == true
          ? json['merchantName'] as String
          : 'Mitra Food Rescue',
      merchantId: json['merchantId'] as int? ?? 0,
      merchantAddress: json['merchantAddress'] as String?,
      subtotal: json['subtotal'] as int? ?? totalPrice,
      discount: json['discount'] as int? ?? 0,
      deliveryFee: json['deliveryFee'] as int? ?? 0,
      fulfillment: FulfillmentX.fromJsonValue(json['fulfillment'] as String?),
      deliveryAddress: json['deliveryAddress'] as String?,
      note: json['note'] as String?,
      promoTitle: json['promoTitle'] as String?,
      isPaid: json['paymentStatus'] == 'paid',
      items: rawItems is List
          ? rawItems
                .whereType<Map<String, dynamic>>()
                .map(OrderItem.fromJson)
                .toList()
          : const [],
      quantity: quantity,
      totalPrice: totalPrice,
      status: OrderStatusX.fromJsonValue(json['status'] as String?),
      createdAt: created,
    );
  }

  /// Serialisasi untuk cache lokal di perangkat.
  Map<String, dynamic> toJson() => {
    'id': id,
    'pickupCode': pickupCode,
    'buyerId': buyerId,
    'buyerName': buyerName,
    'foodId': foodId,
    'surplusFoodName': surplusFoodName,
    'merchantName': merchantName,
    'merchantId': merchantId,
    'merchantAddress': merchantAddress,
    'subtotal': subtotal,
    'discount': discount,
    'deliveryFee': deliveryFee,
    'fulfillment': fulfillment.jsonValue,
    'deliveryAddress': deliveryAddress,
    'note': note,
    'promoTitle': promoTitle,
    'paymentStatus': isPaid ? 'paid' : 'unpaid',
    'items': [
      for (final item in items)
        {
          'foodId': item.foodId,
          'foodName': item.foodName,
          'quantity': item.quantity,
          'unitPrice': item.unitPrice,
          'lineTotal': item.lineTotal,
        },
    ],
    'quantity': quantity,
    'totalPrice': totalPrice,
    'status': status.jsonValue,
    'createdAt': createdAt.toIso8601String(),
    if (proofPhoto != null) 'proofPhoto': proofPhoto,
  };

  factory Order.fromCacheJson(Map<String, dynamic> json) =>
      Order.fromJson(json);

  @override
  bool operator ==(Object other) {
    return other is Order &&
        other.id == id &&
        other.pickupCode == pickupCode &&
        other.buyerId == buyerId &&
        other.buyerName == buyerName &&
        other.foodId == foodId &&
        other.surplusFoodName == surplusFoodName &&
        other.merchantName == merchantName &&
        other.merchantId == merchantId &&
        other.quantity == quantity &&
        other.totalPrice == totalPrice &&
        other.status == status &&
        other.createdAt == createdAt &&
        other.proofPhoto == proofPhoto;
  }

  @override
  int get hashCode => Object.hash(
    id,
    pickupCode,
    buyerId,
    buyerName,
    foodId,
    surplusFoodName,
    merchantName,
    merchantId,
    quantity,
    totalPrice,
    status,
    createdAt,
    proofPhoto,
  );
}
