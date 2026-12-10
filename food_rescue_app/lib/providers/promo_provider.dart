import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/utils/formatters.dart';
import 'auth_provider.dart';

/// Promo seperti yang dilihat admin (semua kolom aturan).
class PromoModel {
  final int id;
  final String title;
  final String description;
  final String type;
  final int value;
  final int maxDiscount;
  final int minSpend;
  final String appliesTo;
  final bool isActive;
  final bool firstOrderOnly;
  final int newAccountDays;
  final int maxUsesPerUser;

  const PromoModel({
    required this.id,
    required this.title,
    this.description = '',
    this.type = 'percent',
    this.value = 0,
    this.maxDiscount = 0,
    this.minSpend = 0,
    this.appliesTo = 'none',
    this.isActive = true,
    this.firstOrderOnly = false,
    this.newAccountDays = 0,
    this.maxUsesPerUser = 0,
  });

  factory PromoModel.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! int) throw const ApiException('Data promo tidak valid.');
    return PromoModel(
      id: id,
      title: (json['title'] as String?)?.trim() ?? 'Voucher',
      description: (json['description'] as String?) ?? '',
      type: json['type'] as String? ?? 'percent',
      value: json['value'] as int? ?? 0,
      maxDiscount: json['maxDiscount'] as int? ?? 0,
      minSpend: json['minSpend'] as int? ?? 0,
      appliesTo: json['appliesTo'] as String? ?? 'none',
      isActive: json['isActive'] as bool? ?? true,
      firstOrderOnly: json['firstOrderOnly'] as bool? ?? false,
      newAccountDays: json['newAccountDays'] as int? ?? 0,
      maxUsesPerUser: json['maxUsesPerUser'] as int? ?? 0,
    );
  }

  /// Satu baris ringkas aturan utama.
  String get summary {
    switch (type) {
      case 'freeDelivery':
        return 'Gratis ongkir';
      case 'nominal':
        return 'Potongan ${Formatters.rupiah(value)}';
      default:
        return '$value%'
            '${maxDiscount > 0 ? ' (maks ${Formatters.rupiah(maxDiscount)})' : ''}';
    }
  }

  String get schedule {
    final target = switch (appliesTo) {
      'delivery' => 'Antar',
      'pickup' => 'Ambil',
      _ => 'Semua',
    };
    return minSpend > 0
        ? '$target • min ${Formatters.rupiah(minSpend)}'
        : target;
  }
}

/// Isi formulir promo. Semua nilai dikirim apa adanya; server yang menilai.
class PromoInput {
  final String title;
  final String description;
  final String type;
  final int value;
  final int maxDiscount;
  final int minSpend;
  final String appliesTo;
  final bool isActive;
  final bool firstOrderOnly;
  final int newAccountDays;
  final int maxUsesPerUser;

  const PromoInput({
    required this.title,
    required this.type,
    required this.value,
    this.description = '',
    this.maxDiscount = 0,
    this.minSpend = 0,
    this.appliesTo = 'none',
    this.isActive = true,
    this.firstOrderOnly = false,
    this.newAccountDays = 0,
    this.maxUsesPerUser = 0,
  });

  Map<String, dynamic> toJson() => {
    'title': title,
    'description': description,
    'type': type,
    'value': value,
    'maxDiscount': maxDiscount,
    'minSpend': minSpend,
    'appliesTo': appliesTo,
    'isActive': isActive,
    'firstOrderOnly': firstOrderOnly,
    'newAccountDays': newAccountDays,
    'maxUsesPerUser': maxUsesPerUser,
  };
}

/// Daftar promo admin. Di-invalidate setelah simpan/ubah status.
final adminPromosProvider = FutureProvider<List<PromoModel>>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) throw StateError('Hanya admin yang bisa melihat promo.');

  final body = await ref
      .read(apiClientProvider)
      .request(method: 'GET', path: '/admin/promos', token: user.token);
  final promos = body['promos'];
  if (promos is! List) {
    throw const ApiException('Format daftar promo tidak sesuai.');
  }
  return promos
      .whereType<Map<String, dynamic>>()
      .map(PromoModel.fromJson)
      .toList();
});

/// Buat (id null) atau ubah promo, lalu segarkan daftar.
Future<void> savePromo(
  WidgetRef ref, {
  required PromoInput input,
  int? promoId,
}) async {
  final user = ref.read(currentUserProvider);
  if (user == null) throw StateError('Sesi tidak valid.');
  await ref.read(apiClientProvider).request(
    method: promoId == null ? 'POST' : 'PATCH',
    path: promoId == null ? '/admin/promos' : '/admin/promos/$promoId',
    token: user.token,
    body: input.toJson(),
  );
  ref.invalidate(adminPromosProvider);
}

/// Nyalakan/matikan promo tanpa menghapusnya.
Future<void> setPromoActive(
  WidgetRef ref, {
  required int promoId,
  required bool isActive,
}) async {
  final user = ref.read(currentUserProvider);
  if (user == null) throw StateError('Sesi tidak valid.');
  await ref.read(apiClientProvider).request(
    method: 'PATCH',
    path: '/admin/promos/$promoId',
    token: user.token,
    body: {'isActive': isActive},
  );
  ref.invalidate(adminPromosProvider);
}
