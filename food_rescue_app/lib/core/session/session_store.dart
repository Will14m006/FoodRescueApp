import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../models/user_role.dart';
import '../../repositories/auth_repository.dart';
import 'secret_vault.dart';

/// Sesi login yang disimpan di perangkat.
///
/// Yang disimpan **hanya** token dan profil ringkas — password tidak pernah
/// ikut tersimpan.
class StoredSession {
  final String token;
  final int id;
  final String name;
  final String email;
  final UserRole role;

  /// Kontak & alamat ringkas. Bukan rahasia; hanya supaya form checkout
  /// terisi saat aplikasi dibuka tanpa jaringan.
  final String? phone;
  final String? address;

  const StoredSession({
    required this.token,
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.phone,
    this.address,
  });

  factory StoredSession.fromUser(AuthUser user) => StoredSession(
        token: user.token,
        id: user.id,
        name: user.name,
        email: user.email,
        role: user.role,
        phone: user.phone,
        address: user.address,
      );

  /// Sesi disimpan dengan kontak & alamat supaya checkout tetap terisi
  /// setelah aplikasi dibuka ulang — server tetap sumber kebenaran, ini hanya
  /// untuk kenyamanan mengisi form.
  AuthUser toUser() => AuthUser(
        id: id,
        name: name,
        email: email,
        role: role,
        token: token,
        phone: phone,
        address: address,
      );
}

/// Penyimpanan sesi, dipisah menurut sensitivitas:
///
/// - **Token** (kunci akun) di [SecretVault] — Keystore/Keychain, tidak ikut
///   backup dan tidak terbaca sebagai teks biasa.
/// - **Profil ringkas** (nama, email, telepon, alamat) di `SharedPreferences`.
///   Bukan rahasia; tetap berguna agar form terisi saat server tak terjangkau.
///
/// Sesi lama yang tokennya masih di JSON akan dipindahkan otomatis saat
/// dibaca, lalu token di JSON dihapus.
class SessionStore {
  SessionStore({SharedPreferencesAsync? prefs, SecretVault? vault})
      : _prefs = prefs ?? SharedPreferencesAsync(),
        _vault = vault ?? SecureSecretVault();

  final SharedPreferencesAsync _prefs;
  final SecretVault _vault;

  static const _key = 'food_rescue_session';
  static const _tokenKey = 'food_rescue_token';

  Future<StoredSession?> read() async {
    final raw = await _prefs.getString(_key);
    if (raw == null || raw.isEmpty) return null;

    final Map<String, dynamic> json;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      json = decoded;
    } on FormatException {
      // Data rusak/korup: anggap belum login, jangan crash saat start.
      return null;
    }

    final id = json['id'];
    if (id is! int) return null;

    var token = await _vault.read(_tokenKey);

    // Migrasi dari versi yang menyimpan token plaintext di JSON. JSON hanya
    // dibersihkan setelah token benar-benar terbaca ulang dari vault —
    // kalau tulis gagal (Keystore rusak), token lama tetap di tempatnya
    // supaya pengguna tidak ter-logout tanpa sebab.
    final legacyToken = json['token'];
    if (token == null && legacyToken is String && legacyToken.isNotEmpty) {
      token = legacyToken;
      await _vault.write(_tokenKey, legacyToken);
      if (await _vault.read(_tokenKey) == legacyToken) {
        await _stripLegacyToken(json);
      }
    }

    if (token == null || token.isEmpty) return null;

    return StoredSession(
      token: token,
      id: id,
      name: json['name'] as String? ?? 'Pengguna',
      email: json['email'] as String? ?? '',
      role: UserRole.fromName(json['role'] as String?),
      phone: json['phone'] as String?,
      address: json['address'] as String?,
    );
  }

  Future<void> write(StoredSession session) async {
    await _vault.write(_tokenKey, session.token);
    await _prefs.setString(
      _key,
      jsonEncode({
        'id': session.id,
        'name': session.name,
        'email': session.email,
        'role': session.role.name,
        'phone': ?session.phone,
        'address': ?session.address,
      }),
    );
  }

  Future<void> clear() async {
    await _vault.delete(_tokenKey);
    await _prefs.remove(_key);
  }

  /// Tulis ulang JSON tanpa `token` setelah migrasi.
  Future<void> _stripLegacyToken(Map<String, dynamic> json) {
    final rest = Map<String, dynamic>.of(json)..remove('token');
    return _prefs.setString(_key, jsonEncode(rest));
  }
}
