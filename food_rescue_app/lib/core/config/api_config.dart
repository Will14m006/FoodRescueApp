import 'package:flutter/foundation.dart';

/// Alamat backend, ditentukan saat build:
///   flutter build apk --release --dart-define=API_BASE_URL=https://api.contoh.id
///
/// Tanpa `--dart-define`, dipakai default development supaya `flutter run`
/// langsung nyambung:
///   - emulator Android : `10.0.2.2` (alias host dari dalam emulator)
///   - lainnya          : `127.0.0.1`
///
/// Build release WAJIB menyertakan `API_BASE_URL` berisi HTTPS: manifest
/// release menolak HTTP polos. CI sudah menolak build tanpa secret itu.
abstract class ApiConfig {
  static const _override = String.fromEnvironment('API_BASE_URL');

  static String get baseUrl =>
      _override.isNotEmpty ? _override : _defaultBaseUrl;

  static String get _defaultBaseUrl {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8080';
    }
    return 'http://127.0.0.1:8080';
  }
}
