import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../models/surplus_food_model.dart';

class MerchantProfile {
  final int id;
  final String storeName;
  final String? address;
  final int deliveryFee;

  const MerchantProfile({
    this.id = 0,
    required this.storeName,
    this.address,
    this.deliveryFee = 0,
  });

  factory MerchantProfile.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final storeName = json['storeName'];
    if (id is! int || storeName is! String || storeName.trim().isEmpty) {
      throw const ApiException('Profil toko tidak valid.');
    }
    return MerchantProfile(
      id: id,
      storeName: storeName.trim(),
      address: (json['address'] as String?)?.trim().isNotEmpty == true
          ? (json['address'] as String).trim()
          : null,
      deliveryFee: json['deliveryFee'] as int? ?? 0,
    );
  }
}

/// Angka ringkas dashboard merchant (`GET /merchants/me/stats`).
class MerchantStats {
  final int totalFoods;
  final int activeFoods;
  final int remainingQuota;
  final int totalOrders;
  final int pendingOrders;
  final int completedOrders;
  final int cancelledOrders;
  final int revenue;
  final int portionsSold;

  const MerchantStats({
    required this.totalFoods,
    required this.activeFoods,
    required this.remainingQuota,
    required this.totalOrders,
    required this.pendingOrders,
    required this.completedOrders,
    required this.cancelledOrders,
    required this.revenue,
    required this.portionsSold,
  });

  factory MerchantStats.fromJson(Map<String, dynamic> json) {
    final foods = json['foods'];
    final orders = json['orders'];
    if (foods is! Map || orders is! Map) {
      throw const ApiException('Statistik toko tidak valid.');
    }

    int pick(Map source, String key) => source[key] as int? ?? 0;

    return MerchantStats(
      totalFoods: pick(foods, 'total'),
      activeFoods: pick(foods, 'active'),
      remainingQuota: pick(foods, 'remainingQuota'),
      totalOrders: pick(orders, 'total'),
      pendingOrders: pick(orders, 'pending'),
      completedOrders: pick(orders, 'completed'),
      cancelledOrders: pick(orders, 'cancelled'),
      revenue: pick(orders, 'revenue'),
      portionsSold: pick(orders, 'portionsSold'),
    );
  }
}

abstract class MerchantRepository {
  Future<MerchantProfile?> profile({required String token});

  /// Buat atau ubah profil toko (`PUT /merchants/me`).
  Future<MerchantProfile> saveProfile({
    required String token,
    required String storeName,
    String? address,
    int? deliveryFee,
  });

  /// Semua makanan toko sendiri, termasuk yang nonaktif/kuota 0.
  Future<List<SurplusFood>> myFoods({required String token});

  /// Ringkasan toko. [from]/[to] membatasi pesanan & pendapatan ke periode;
  /// tanpa keduanya = seluruh riwayat.
  Future<MerchantStats> stats({
    required String token,
    DateTime? from,
    DateTime? to,
  });

  Future<SurplusFood> createFood({
    required String token,
    required String name,
    required String description,
    required int originalPrice,
    required int discountPrice,
    required int quota,
    required String pickupWindow,
  });

  Future<SurplusFood> updateQuota({
    required String token,
    required int foodId,
    required int quota,
  });

  /// Ubah detail makanan (nama, harga, jam ambil, aktif/nonaktif).
  Future<SurplusFood> updateFood({
    required String token,
    required int foodId,
    String? name,
    String? description,
    int? originalPrice,
    int? discountPrice,
    int? quota,
    String? pickupWindow,
    bool? isActive,
  });

  /// Nonaktifkan makanan (soft delete — pesanan lama tetap utuh).
  Future<SurplusFood> deactivateFood({
    required String token,
    required int foodId,
  });

  /// Unggah foto menu. [contentType] harus `image/jpeg`, `image/png`, atau
  /// `image/webp` — server memeriksa isi file juga, bukan hanya header.
  Future<SurplusFood> uploadPhoto({
    required String token,
    required int foodId,
    required List<int> bytes,
    required String contentType,
  });

  /// Hapus foto → kembali memakai gambar bawaan aplikasi.
  Future<SurplusFood> removePhoto({
    required String token,
    required int foodId,
  });
}

/// Merchant palsu untuk widget test: tanpa jaringan, data di memori.
class FakeMerchantRepository implements MerchantRepository {
  SurplusFood? _food;
  MerchantProfile? _profile;

  FakeMerchantRepository();

  /// Seed menu awal (dipakai test yang mengubah/menghapus menu).
  FakeMerchantRepository.seeded(SurplusFood food) : _food = food;

  @override
  Future<MerchantProfile?> profile({required String token}) async => _profile;

  @override
  Future<MerchantProfile> saveProfile({
    required String token,
    required String storeName,
    String? address,
    int? deliveryFee,
  }) async =>
      _profile = MerchantProfile(
        storeName: storeName,
        address: address,
        deliveryFee: deliveryFee ?? 0,
      );

  @override
  Future<MerchantStats> stats({
    required String token,
    DateTime? from,
    DateTime? to,
  }) async =>
      const MerchantStats(
        totalFoods: 0,
        activeFoods: 0,
        remainingQuota: 0,
        totalOrders: 0,
        pendingOrders: 0,
        completedOrders: 0,
        cancelledOrders: 0,
        revenue: 0,
        portionsSold: 0,
      );

  @override
  Future<List<SurplusFood>> myFoods({required String token}) async =>
      [? _food];

  @override
  Future<SurplusFood> createFood({
    required String token,
    required String name,
    required String description,
    required int originalPrice,
    required int discountPrice,
    required int quota,
    required String pickupWindow,
  }) async =>
      _food = SurplusFood(
        id: 1,
        merchantName: 'Toko Uji',
        name: name,
        description: description,
        originalPrice: originalPrice,
        discountPrice: discountPrice,
        quota: quota,
        pickupWindow: pickupWindow,
      );

  @override
  Future<SurplusFood> updateQuota({
    required String token,
    required int foodId,
    required int quota,
  }) async =>
      _food = _food!.copyWith(quota: quota);

  @override
  Future<SurplusFood> updateFood({
    required String token,
    required int foodId,
    String? name,
    String? description,
    int? originalPrice,
    int? discountPrice,
    int? quota,
    String? pickupWindow,
    bool? isActive,
  }) async =>
      _food = _food!.copyWith(
        name: name,
        description: description,
        originalPrice: originalPrice,
        discountPrice: discountPrice,
        quota: quota,
        pickupWindow: pickupWindow,
        isActive: isActive,
      );

  @override
  Future<SurplusFood> deactivateFood({
    required String token,
    required int foodId,
  }) async =>
      _food = _food!.copyWith(isActive: false);

  @override
  Future<SurplusFood> uploadPhoto({
    required String token,
    required int foodId,
    required List<int> bytes,
    required String contentType,
  }) async =>
      _food = _food!.copyWith(imageUrl: '/uploads/uji.jpg');

  @override
  Future<SurplusFood> removePhoto({
    required String token,
    required int foodId,
  }) async =>
      _food!;
}

class ApiMerchantRepository implements MerchantRepository {
  ApiMerchantRepository({required this.api});

  final ApiClient api;

  @override
  Future<MerchantProfile?> profile({required String token}) async {
    try {
      final body =
          await api.request(method: 'GET', path: '/merchants/me', token: token);
      final merchant = body['merchant'];
      if (merchant is! Map<String, dynamic>) return null;
      return MerchantProfile.fromJson(merchant);
    } on ApiException catch (e) {
      // 404 = belum punya profil toko; itu bukan kesalahan.
      if (e.statusCode == 404 || e.statusCode == 409) return null;
      rethrow;
    }
  }

  @override
  Future<MerchantProfile> saveProfile({
    required String token,
    required String storeName,
    String? address,
    int? deliveryFee,
  }) async {
    final body = await api.request(
      method: 'PUT',
      path: '/merchants/me',
      token: token,
      body: {
        'storeName': storeName,
        'address': ?address,
        'deliveryFee': ?deliveryFee,
      },
    );
    return MerchantProfile.fromJson(body['merchant'] as Map<String, dynamic>);
  }

  @override
  Future<List<SurplusFood>> myFoods({required String token}) async {
    final body = await api.request(
      method: 'GET',
      path: '/merchants/me/foods',
      token: token,
      query: {'limit': '200'},
    );

    final foods = body['foods'];
    if (foods is! List) {
      throw const ApiException('Format daftar makanan tidak sesuai.');
    }
    return foods.whereType<Map<String, dynamic>>().map(SurplusFood.fromJson).toList();
  }

  @override
  Future<MerchantStats> stats({
    required String token,
    DateTime? from,
    DateTime? to,
  }) async {
    final body = await api.request(
      method: 'GET',
      path: '/merchants/me/stats',
      token: token,
      query: {
        if (from != null) 'from': from.toUtc().toIso8601String(),
        if (to != null) 'to': to.toUtc().toIso8601String(),
      },
    );
    return MerchantStats.fromJson(body);
  }

  @override
  Future<SurplusFood> createFood({
    required String token,
    required String name,
    required String description,
    required int originalPrice,
    required int discountPrice,
    required int quota,
    required String pickupWindow,
  }) async {
    final body = await api.request(
      method: 'POST',
      path: '/foods',
      token: token,
      body: {
        'name': name,
        'description': description,
        'originalPrice': originalPrice,
        'discountPrice': discountPrice,
        'quota': quota,
        'pickupWindow': pickupWindow,
      },
    );
    return SurplusFood.fromJson(body['food'] as Map<String, dynamic>);
  }

  @override
  Future<SurplusFood> updateQuota({
    required String token,
    required int foodId,
    required int quota,
  }) async {
    final body = await api.request(
      method: 'PATCH',
      path: '/foods/$foodId',
      token: token,
      body: {'quota': quota},
    );
    return SurplusFood.fromJson(body['food'] as Map<String, dynamic>);
  }

  @override
  Future<SurplusFood> updateFood({
    required String token,
    required int foodId,
    String? name,
    String? description,
    int? originalPrice,
    int? discountPrice,
    int? quota,
    String? pickupWindow,
    bool? isActive,
  }) async {
    final body = await api.request(
      method: 'PATCH',
      path: '/foods/$foodId',
      token: token,
      body: {
        'name': ?name,
        'description': ?description,
        'originalPrice': ?originalPrice,
        'discountPrice': ?discountPrice,
        'quota': ?quota,
        'pickupWindow': ?pickupWindow,
        'isActive': ?isActive,
      },
    );
    return SurplusFood.fromJson(body['food'] as Map<String, dynamic>);
  }

  @override
  Future<SurplusFood> deactivateFood({
    required String token,
    required int foodId,
  }) async {
    final body = await api.request(
      method: 'DELETE',
      path: '/foods/$foodId',
      token: token,
    );
    return SurplusFood.fromJson(body['food'] as Map<String, dynamic>);
  }

  @override
  Future<SurplusFood> uploadPhoto({
    required String token,
    required int foodId,
    required List<int> bytes,
    required String contentType,
  }) async {
    final body = await api.uploadBytes(
      path: '/foods/$foodId/photo',
      bytes: bytes,
      contentType: contentType,
      token: token,
    );
    return SurplusFood.fromJson(body['food'] as Map<String, dynamic>);
  }

  @override
  Future<SurplusFood> removePhoto({
    required String token,
    required int foodId,
  }) async {
    final body = await api.request(
      method: 'DELETE',
      path: '/foods/$foodId/photo',
      token: token,
    );
    return SurplusFood.fromJson(body['food'] as Map<String, dynamic>);
  }
}
