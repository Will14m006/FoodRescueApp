import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../utils/app_log.dart';

/// Tempat menyimpan satu nilai rahasia (token) di penyimpanan yang dilindungi
/// OS: Keystore di Android, Keychain di iOS.
///
/// Dipisah jadi antarmuka kecil supaya test bisa memakai versi memori tanpa
/// plugin platform — `FlutterSecureStorage` tidak jalan di `flutter test`.
abstract class SecretVault {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Implementasi nyata.
///
/// Android: AES-GCM dengan kunci yang dibungkus Keystore (default v11) —
/// berkas di disk selalu terenkripsi, tidak ada opsi plaintext.
/// iOS: `first_unlock_this_device` supaya item tidak ikut pindah perangkat
/// lewat backup iCloud dan hanya bisa dibaca setelah perangkat pernah dibuka.
///
/// Tidak pernah melempar: kegagalan plugin (mis. web tanpa secure context,
/// Keystore rusak) dianggap "tidak ada nilai" dan dicatat lewat [AppLog].
/// **Tidak** jatuh kembali ke penyimpanan plaintext — sesi yang hilang lebih
/// aman daripada token yang bocor.
class SecureSecretVault implements SecretVault {
  SecureSecretVault({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } on Exception catch (e) {
      AppLog.warn('secure storage: gagal membaca $key', e);
      return null;
    }
  }

  @override
  Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
    } on Exception catch (e) {
      AppLog.warn('secure storage: gagal menulis $key', e);
    }
  }

  @override
  Future<void> delete(String key) async {
    try {
      await _storage.delete(key: key);
    } on Exception catch (e) {
      AppLog.warn('secure storage: gagal menghapus $key', e);
    }
  }
}
