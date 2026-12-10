import '../core/network/api_client.dart';
import '../core/network/api_exception.dart';
import '../models/order_model.dart';
import '../models/surplus_food_model.dart';
import '../models/user_role.dart';

/// Angka ringkas `GET /admin/stats`.
class AdminStats {
  final int totalUsers;
  final int buyers;
  final int merchants;
  final int admins;
  final int stores;
  final int activeFoods;
  final int remainingQuota;
  final int totalOrders;
  final int pendingOrders;
  final int completedOrders;
  final int cancelledOrders;
  final int revenue;

  const AdminStats({
    required this.totalUsers,
    required this.buyers,
    required this.merchants,
    required this.admins,
    required this.stores,
    required this.activeFoods,
    required this.remainingQuota,
    required this.totalOrders,
    required this.pendingOrders,
    required this.completedOrders,
    required this.cancelledOrders,
    required this.revenue,
    this.suspended = 0,
    this.portionsSaved = 0,
  });

  /// Akun yang ditangguhkan admin.
  final int suspended;

  /// Total porsi yang benar-benar terselamatkan (pesanan tidak batal).
  final int portionsSaved;

  factory AdminStats.fromJson(Map<String, dynamic> json) {
    final users = json['users'];
    final merchants = json['merchants'];
    final foods = json['foods'];
    final orders = json['orders'];
    if (users is! Map || merchants is! Map || foods is! Map || orders is! Map) {
      throw const ApiException('Statistik admin tidak valid.');
    }

    int pick(Map source, String key) => source[key] as int? ?? 0;

    return AdminStats(
      totalUsers: pick(users, 'total'),
      buyers: pick(users, 'buyer'),
      merchants: pick(users, 'merchant'),
      admins: pick(users, 'admin'),
      stores: pick(merchants, 'total'),
      activeFoods: pick(foods, 'active'),
      remainingQuota: pick(foods, 'remainingQuota'),
      totalOrders: pick(orders, 'total'),
      pendingOrders: pick(orders, 'pending'),
      completedOrders: pick(orders, 'completed'),
      cancelledOrders: pick(orders, 'cancelled'),
      revenue: pick(orders, 'revenue'),
      suspended: pick(users, 'suspended'),
      portionsSaved: pick(orders, 'portionsSaved'),
    );
  }
}

/// Satu baris daftar user admin. **Tidak** ada `passwordHash` — backend tidak
/// pernah mengirimkannya, dan model ini juga tidak punya tempat untuk itu.
class AdminUser {
  final int id;
  final String name;
  final String email;
  final UserRole role;
  final DateTime? createdAt;
  final bool isActive;

  /// Nomor telepon opsional (`+62...`). Admin tidak wajib punya.
  final String? phone;

  const AdminUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.createdAt,
    this.isActive = true,
    this.phone,
  });

  factory AdminUser.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! int) throw const ApiException('Data user tidak valid.');

    return AdminUser(
      id: id,
      name: (json['name'] as String?)?.trim() ?? 'Pengguna',
      email: json['email'] as String? ?? '',
      role: UserRole.fromName(json['role'] as String?),
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? ''),
      isActive: json['isActive'] as bool? ?? true,
      phone: json['phone'] as String?,
    );
  }
}

/// Detail satu user + statistik pesanannya (`GET /admin/users/<id>`).
class AdminUserDetail {
  final AdminUser user;
  final int orders;
  final int spent;

  const AdminUserDetail({
    required this.user,
    required this.orders,
    required this.spent,
  });

  factory AdminUserDetail.fromJson(Map<String, dynamic> json) {
    final user = json['user'];
    final stats = json['stats'];
    if (user is! Map<String, dynamic> || stats is! Map) {
      throw const ApiException('Detail user tidak valid.');
    }
    return AdminUserDetail(
      user: AdminUser.fromJson(user),
      orders: stats['orders'] as int? ?? 0,
      spent: stats['spent'] as int? ?? 0,
    );
  }
}

/// Ringkasan satu toko untuk filter dashboard admin: total pesanan,
/// pendapatan (tanpa pesanan batal), dan pesanan yang masih menunggu.
class AdminStoreSummary {
  final String storeName;
  final int merchantId;
  final int orders;
  final int revenue;
  final int pending;

  /// Alamat & ongkir untuk koreksi data dari sisi admin. Merchant juga bisa
  /// mengubahnya sendiri lewat `PUT /merchants/me`.
  final String? address;
  final int deliveryFee;

  const AdminStoreSummary({
    required this.storeName,
    required this.merchantId,
    required this.orders,
    required this.revenue,
    required this.pending,
    this.address,
    this.deliveryFee = 0,
  });

  AdminStoreSummary copyWith({int? orders, int? revenue, int? pending}) {
    return AdminStoreSummary(
      storeName: storeName,
      merchantId: merchantId,
      orders: orders ?? this.orders,
      revenue: revenue ?? this.revenue,
      pending: pending ?? this.pending,
      address: address,
      deliveryFee: deliveryFee,
    );
  }
}

abstract class AdminRepository {
  /// Statistik ringkas. [from]/[to] membatasi angka pesanan & pendapatan ke
  /// periode tertentu; tanpa keduanya = seluruh riwayat.
  Future<AdminStats> stats({
    required String token,
    int? merchantId,
    DateTime? from,
    DateTime? to,
  });
  Future<List<AdminUser>> users({
    required String token,
    UserRole? role,
    String? query,
  });

  /// Detail user + jumlah pesanan dan total belanja.
  Future<AdminUserDetail> userDetail({
    required String token,
    required int userId,
  });

  /// Buat akun merchant sekaligus profil tokonya (satu transaksi server).
  Future<AdminUser> createMerchant({
    required String token,
    required String name,
    required String email,
    required String password,
    required String storeName,
    String? phone,
  });

  /// Tangguhkan (`false`) atau aktifkan kembali (`true`) akun.
  Future<AdminUser> setUserActive({
    required String token,
    required int userId,
    required bool isActive,
  });

  /// Semua makanan lintas toko (termasuk nonaktif).
  Future<List<SurplusFood>> foods({required String token});

  /// Semua pesanan lintas toko, opsional filter status & periode.
  Future<List<Order>> orders({
    required String token,
    OrderStatus? status,
    DateTime? from,
    DateTime? to,
  });

  /// Ubah alamat/ongkir toko (`PATCH /admin/merchants/<id>`).
  Future<void> updateMerchant({
    required String token,
    required int merchantId,
    String? address,
    int? deliveryFee,
  });
}

class ApiAdminRepository implements AdminRepository {
  ApiAdminRepository({required this.api});

  final ApiClient api;

  @override
  Future<AdminStats> stats({
    required String token,
    int? merchantId,
    DateTime? from,
    DateTime? to,
  }) async {
    final body = await api.request(
      method: 'GET',
      path: '/admin/stats',
      token: token,
      query: {
        if (merchantId != null) 'merchantId': '$merchantId',
        if (from != null) 'from': from.toUtc().toIso8601String(),
        if (to != null) 'to': to.toUtc().toIso8601String(),
      },
    );
    return AdminStats.fromJson(body);
  }

  @override
  Future<List<AdminUser>> users({
    required String token,
    UserRole? role,
    String? query,
  }) async {
    final body = await api.request(
      method: 'GET',
      path: '/admin/users',
      token: token,
      query: {
        'limit': '200',
        if (role != null) 'role': role.name,
        if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
      },
    );

    final users = body['users'];
    if (users is! List) {
      throw const ApiException('Format daftar user tidak sesuai.');
    }
    return users
        .whereType<Map<String, dynamic>>()
        .map(AdminUser.fromJson)
        .toList();
  }

  @override
  Future<AdminUserDetail> userDetail({
    required String token,
    required int userId,
  }) async {
    final body = await api.request(
      method: 'GET',
      path: '/admin/users/$userId',
      token: token,
    );
    return AdminUserDetail.fromJson(body);
  }

  @override
  Future<AdminUser> createMerchant({
    required String token,
    required String name,
    required String email,
    required String password,
    required String storeName,
    String? phone,
  }) async {
    final body = await api.request(
      method: 'POST',
      path: '/admin/merchants',
      token: token,
      body: {
        'name': name,
        'email': email,
        'password': password,
        'storeName': storeName,
        'phone': ?phone,
      },
    );
    final user = body['user'];
    if (user is! Map<String, dynamic>) {
      throw const ApiException('Respons admin tidak sesuai.');
    }
    return AdminUser.fromJson(user);
  }

  @override
  Future<AdminUser> setUserActive({
    required String token,
    required int userId,
    required bool isActive,
  }) async {
    final body = await api.request(
      method: 'PATCH',
      path: '/admin/users/$userId',
      token: token,
      body: {'isActive': isActive},
    );
    final user = body['user'];
    if (user is! Map<String, dynamic>) {
      throw const ApiException('Respons admin tidak sesuai.');
    }
    return AdminUser.fromJson(user);
  }

  @override
  Future<List<SurplusFood>> foods({required String token}) async {
    final body = await api.request(
      method: 'GET',
      path: '/admin/foods',
      token: token,
      query: {'limit': '200'},
    );
    final foods = body['foods'];
    if (foods is! List) {
      throw const ApiException('Format daftar makanan tidak sesuai.');
    }
    return foods
        .whereType<Map<String, dynamic>>()
        .map(SurplusFood.fromJson)
        .toList();
  }

  @override
  Future<List<Order>> orders({
    required String token,
    OrderStatus? status,
    DateTime? from,
    DateTime? to,
  }) async {
    final body = await api.request(
      method: 'GET',
      path: '/admin/orders',
      token: token,
      query: {
        'limit': '200',
        if (status != null) 'status': status.jsonValue,
        if (from != null) 'from': from.toUtc().toIso8601String(),
        if (to != null) 'to': to.toUtc().toIso8601String(),
      },
    );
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
  Future<void> updateMerchant({
    required String token,
    required int merchantId,
    String? address,
    int? deliveryFee,
  }) async {
    await api.request(
      method: 'PATCH',
      path: '/admin/merchants/$merchantId',
      token: token,
      body: {
        'address': ?address,
        'deliveryFee': ?deliveryFee,
      },
    );
  }
}
