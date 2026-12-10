import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../models/order_model.dart';

/// Satu baris keranjang yang dikirim ke server. Harga **tidak** dikirim:
/// server menghitung sendiri dari database.
class CheckoutLine {
  final int foodId;
  final int quantity;

  const CheckoutLine({required this.foodId, required this.quantity});

  Map<String, dynamic> toJson() => {'foodId': foodId, 'quantity': quantity};
}

/// Ringkasan harga dari `POST /orders/estimate`.
class OrderEstimate {
  final int subtotal;
  final int discount;
  final int deliveryFee;
  final int totalPrice;
  final int? promoId;
  final String? promoTitle;
  final String? promoReason;
  final String merchantName;
  final String? merchantAddress;
  final List<PromoOption> promos;

  const OrderEstimate({
    required this.subtotal,
    required this.discount,
    required this.deliveryFee,
    required this.totalPrice,
    required this.merchantName,
    this.merchantAddress,
    this.promoId,
    this.promoTitle,
    this.promoReason,
    this.promos = const [],
  });

  factory OrderEstimate.fromJson(Map<String, dynamic> json) {
    int pick(String key) => json[key] as int? ?? 0;
    final promos = json['promos'];
    return OrderEstimate(
      subtotal: pick('subtotal'),
      discount: pick('discount'),
      deliveryFee: pick('deliveryFee'),
      totalPrice: pick('totalPrice'),
      promoId: json['promoId'] as int?,
      promoTitle: json['promoTitle'] as String?,
      promoReason: json['promoReason'] as String?,
      merchantName:
          (json['merchantName'] as String?)?.trim().isNotEmpty == true
              ? json['merchantName'] as String
              : 'Mitra Food Rescue',
      merchantAddress: json['merchantAddress'] as String?,
      promos: promos is List
          ? promos
                .whereType<Map<String, dynamic>>()
                .map(PromoOption.fromJson)
                .toList()
          : const [],
    );
  }
}

/// Satu promo seperti dinilai server untuk keranjang ini.
class PromoOption {
  final int id;
  final String title;
  final String description;
  final bool eligible;
  final int discount;
  final String? reason;

  const PromoOption({
    required this.id,
    required this.title,
    required this.description,
    required this.eligible,
    required this.discount,
    this.reason,
  });

  factory PromoOption.fromJson(Map<String, dynamic> json) {
    return PromoOption(
      id: json['id'] as int? ?? 0,
      title: (json['title'] as String?)?.trim() ?? 'Voucher',
      description: (json['description'] as String?)?.trim() ?? '',
      eligible: json['eligible'] as bool? ?? false,
      discount: json['discount'] as int? ?? 0,
      reason: json['reason'] as String?,
    );
  }
}

abstract class OrderRepository {
  /// Hitung total + promo tanpa memesan. Dipakai halaman checkout supaya
  /// ongkir dan potongan promo berasal dari server.
  Future<OrderEstimate> estimate({
    required String token,
    required List<CheckoutLine> items,
    required Fulfillment fulfillment,
    String? deliveryAddress,
    int? promoId,
  });

  /// Buat pesanan. Harga dihitung server — klien tidak boleh menentukan total.
  Future<Order> createOrder({
    required String token,
    required List<CheckoutLine> items,
    Fulfillment fulfillment = Fulfillment.pickup,
    String? deliveryAddress,
    String? note,
    int? promoId,
  });

  Future<List<Order>> fetchOrders({required String token});

  /// Toko menerima pesanan (pending → preparing).
  Future<Order> accept({required String token, required int orderId});

  /// Toko menandai siap (preparing → ready).
  Future<Order> ready({required String token, required int orderId});

  /// Pembeli menyelesaikan pesanan dengan kode dari toko (ready → completed).
  Future<Order> complete({
    required String token,
    required int orderId,
    required String pickupCode,
  });

  Future<Order> cancel({required String token, required int orderId});

  /// Simulasi pelunasan QRIS.
  Future<Order> pay({required String token, required int orderId});
}

class ApiOrderRepository implements OrderRepository {
  ApiOrderRepository({required this.api});

  final ApiClient api;

  Map<String, dynamic> _body({
    required List<CheckoutLine> items,
    required Fulfillment fulfillment,
    String? deliveryAddress,
    String? note,
    int? promoId,
  }) => {
    'items': [for (final line in items) line.toJson()],
    'fulfillment': fulfillment.jsonValue,
    if (deliveryAddress != null && deliveryAddress.trim().isNotEmpty)
      'deliveryAddress': deliveryAddress.trim(),
    if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
    'promoId': ?promoId,
  };

  @override
  Future<OrderEstimate> estimate({
    required String token,
    required List<CheckoutLine> items,
    required Fulfillment fulfillment,
    String? deliveryAddress,
    int? promoId,
  }) async {
    final body = await api.request(
      method: 'POST',
      path: '/orders/estimate',
      token: token,
      body: _body(
        items: items,
        fulfillment: fulfillment,
        deliveryAddress: deliveryAddress,
        promoId: promoId,
      ),
    );
    final estimate = body['estimate'];
    if (estimate is! Map<String, dynamic>) {
      throw const ApiException('Format estimasi tidak sesuai.');
    }
    return OrderEstimate.fromJson(estimate);
  }

  @override
  Future<Order> createOrder({
    required String token,
    required List<CheckoutLine> items,
    Fulfillment fulfillment = Fulfillment.pickup,
    String? deliveryAddress,
    String? note,
    int? promoId,
  }) async {
    final body = await api.request(
      method: 'POST',
      path: '/orders',
      token: token,
      body: _body(
        items: items,
        fulfillment: fulfillment,
        deliveryAddress: deliveryAddress,
        note: note,
        promoId: promoId,
      ),
    );
    return _order(body);
  }

  @override
  Future<List<Order>> fetchOrders({required String token}) async {
    final body = await api.request(method: 'GET', path: '/orders', token: token);

    final orders = body['orders'];
    if (orders is! List) {
      throw const ApiException('Format daftar pesanan tidak sesuai.');
    }
    return orders
        .whereType<Map<String, dynamic>>()
        .map(Order.fromJson)
        .toList();
  }

  @override
  Future<Order> accept({required String token, required int orderId}) async {
    final body = await api.request(
      method: 'POST',
      path: '/orders/$orderId/accept',
      token: token,
    );
    return _order(body);
  }

  @override
  Future<Order> ready({required String token, required int orderId}) async {
    final body = await api.request(
      method: 'POST',
      path: '/orders/$orderId/ready',
      token: token,
    );
    return _order(body);
  }

  @override
  Future<Order> complete({
    required String token,
    required int orderId,
    required String pickupCode,
  }) async {
    final body = await api.request(
      method: 'POST',
      path: '/orders/$orderId/complete',
      token: token,
      body: {'pickupCode': pickupCode},
    );
    return _order(body);
  }

  @override
  Future<Order> cancel({required String token, required int orderId}) async {
    final body = await api.request(
      method: 'POST',
      path: '/orders/$orderId/cancel',
      token: token,
    );
    return _order(body);
  }

  @override
  Future<Order> pay({required String token, required int orderId}) async {
    final body = await api.request(
      method: 'POST',
      path: '/orders/$orderId/pay',
      token: token,
    );
    return _order(body);
  }

  Order _order(Map<String, dynamic> body) {
    final order = body['order'];
    if (order is! Map<String, dynamic>) {
      throw const ApiException('Format respons pesanan tidak sesuai.');
    }
    return Order.fromJson(order);
  }
}

/// Implementasi palsu untuk widget test (tanpa jaringan).
///
/// Bertindak seperti server kecil di memori: pesanan yang dibuat tersimpan,
/// `complete` memverifikasi kode, `cancel` mengubah status. Dengan begitu
/// alur checkout -> status -> riwayat bisa diuji tanpa backend berjalan.
class FakeOrderRepository implements OrderRepository {
  FakeOrderRepository({this.delay = const Duration(milliseconds: 1500)});

  final Duration delay;
  final List<Order> _orders = [];
  int _counter = 100;

  /// Berapa kali [createOrder] dipanggil - dipakai test anti double-tap.
  int createCalls = 0;

  /// Jumlah porsi pada panggilan terakhir.
  int? lastQuantity;

  /// Fulfillment pada panggilan terakhir.
  Fulfillment? lastFulfillment;

  /// Promo pada panggilan terakhir.
  int? lastPromoId;

  /// Pesanan terakhir yang dilunasi (dipakai test).
  int? lastPaidOrderId;

  @override
  Future<OrderEstimate> estimate({
    required String token,
    required List<CheckoutLine> items,
    required Fulfillment fulfillment,
    String? deliveryAddress,
    int? promoId,
  }) async {
    final quantity = items.fold(0, (sum, line) => sum + line.quantity);
    final subtotal = 15000 * quantity;
    final deliveryFee = fulfillment == Fulfillment.delivery ? 8000 : 0;
    final discount = promoId == null ? 0 : 5000;
    return OrderEstimate(
      subtotal: subtotal,
      discount: discount,
      deliveryFee: deliveryFee,
      totalPrice: subtotal + deliveryFee - discount,
      promoId: promoId,
      promoTitle: promoId == null ? null : 'Promo Contoh',
      merchantName: 'Roti O Bakso',
      merchantAddress: 'Jl. Contoh 1',
      promos: const [
        PromoOption(
          id: 1,
          title: 'Diskon Rp 5.000',
          description: 'Minimal belanja Rp 15.000',
          eligible: true,
          discount: 5000,
        ),
        PromoOption(
          id: 2,
          title: 'Gratis ongkir',
          description: 'Hanya untuk pesanan antar',
          eligible: false,
          discount: 0,
          reason: 'Promo hanya untuk pesanan antar.',
        ),
      ],
    );
  }

  @override
  Future<Order> createOrder({
    required String token,
    required List<CheckoutLine> items,
    Fulfillment fulfillment = Fulfillment.pickup,
    String? deliveryAddress,
    String? note,
    int? promoId,
  }) async {
    createCalls += 1;
    lastQuantity = items.fold<int>(0, (sum, line) => sum + line.quantity);
    lastFulfillment = fulfillment;
    lastPromoId = promoId;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    _counter += 1;

    final subtotal = 15000 * lastQuantity!;
    final deliveryFee = fulfillment == Fulfillment.delivery ? 8000 : 0;
    final discount = promoId == null ? 0 : 5000;

    final order = Order(
      id: _counter,
      pickupCode: 'RESCUE-${_counter.toString()}',
      buyerName: 'Pembeli',
      foodId: items.first.foodId,
      surplusFoodName: 'Paket Roti Sisa Hari Ini',
      merchantName: 'Roti O Bakso',
      merchantAddress: 'Jl. Contoh 1',
      subtotal: subtotal,
      discount: discount,
      deliveryFee: deliveryFee,
      fulfillment: fulfillment,
      deliveryAddress: deliveryAddress,
      note: note,
      promoTitle: promoId == null ? null : 'Promo Contoh',
      quantity: lastQuantity!,
      totalPrice: subtotal + deliveryFee - discount,
      status: OrderStatus.pending,
      createdAt: DateTime.now(),
      items: [
        for (final line in items)
          OrderItem(
            foodId: line.foodId,
            foodName: 'Paket Roti Sisa Hari Ini',
            quantity: line.quantity,
            unitPrice: 15000,
            lineTotal: 15000 * line.quantity,
          ),
      ],
    );
    _orders.insert(0, order);
    return order;
  }

  @override
  Future<List<Order>> fetchOrders({required String token}) async =>
      List.unmodifiable(_orders);

  @override
  Future<Order> accept({required String token, required int orderId}) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index < 0) throw const ApiException('Pesanan tidak ditemukan.');
    if (!_orders[index].isPaid) {
      throw const ApiException('Pesanan belum dibayar.', statusCode: 409);
    }
    final updated = _orders[index].copyWith(status: OrderStatus.preparing);
    _orders[index] = updated;
    return updated;
  }

  @override
  Future<Order> ready({required String token, required int orderId}) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index < 0) throw const ApiException('Pesanan tidak ditemukan.');
    final updated = _orders[index].copyWith(status: OrderStatus.ready);
    _orders[index] = updated;
    return updated;
  }

  @override
  Future<Order> complete({
    required String token,
    required int orderId,
    required String pickupCode,
  }) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index < 0) throw const ApiException('Pesanan tidak ditemukan.');

    final order = _orders[index];
    if (order.status != OrderStatus.ready) {
      throw const ApiException(
        'Pesanan belum siap dikonfirmasi.',
        statusCode: 409,
      );
    }
    if (order.pickupCode == null || order.pickupCode != pickupCode) {
      throw const ApiException('Kode pick-up tidak cocok.', statusCode: 422);
    }

    final updated = order.copyWith(status: OrderStatus.completed);
    _orders[index] = updated;
    return updated;
  }

  @override
  Future<Order> cancel({required String token, required int orderId}) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index < 0) throw const ApiException('Pesanan tidak ditemukan.');

    final updated = _orders[index].copyWith(status: OrderStatus.cancelled);
    _orders[index] = updated;
    return updated;
  }

  @override
  Future<Order> pay({required String token, required int orderId}) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index < 0) throw const ApiException('Pesanan tidak ditemukan.');

    lastPaidOrderId = orderId;
    final updated = _orders[index].copyWith(isPaid: true);
    _orders[index] = updated;
    return updated;
  }
}
