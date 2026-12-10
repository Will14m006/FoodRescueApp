import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../core/utils/app_log.dart';

/// Hasil pengecekan izin lokasi.
enum LocationPermissionState {
  granted,
  denied,
  deniedForever,
  serviceDisabled,
}

class LocationResult {
  final Position? position;

  /// Alamat hasil reverse geocoding. Null kalau layanan alamat tidak bisa
  /// dihubungi — UI lalu menampilkan koordinat sebagai cadangan.
  final String? address;
  final LocationPermissionState permission;
  final String? errorMessage;

  const LocationResult({
    this.position,
    this.address,
    required this.permission,
    this.errorMessage,
  });

  bool get hasPosition => position != null;

  /// Teks siap tempel ke kolom alamat: alamat kalau ada, kalau tidak
  /// koordinat supaya pembeli tetap bisa menambahkan patokan sendiri.
  String get displayText {
    if (address != null && address!.isNotEmpty) return address!;
    final pos = position;
    if (pos == null) return '';
    return '${pos.latitude.toStringAsFixed(5)}, '
        '${pos.longitude.toStringAsFixed(5)}';
  }
}

abstract class LocationRepository {
  /// Minta izin (kalau belum) lalu ambil posisi. Tidak pernah melempar —
  /// semua kegagalan dikembalikan sebagai [LocationResult] supaya UI bisa
  /// menampilkan pesan izin yang jelas.
  Future<LocationResult> getCurrentPosition();
  Future<bool> openAppSettings();
}

/// Nama tempat dari koordinat. Memakai Nominatim (OpenStreetMap) lewat `http`
/// yang sudah menjadi dependensi, jadi tidak menambah paket baru.
class ReverseGeocoder {
  ReverseGeocoder({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// `null` kalau tidak ada jaringan / layanan menolak. Pemanggil wajib punya
  /// cadangan: alamat bukan syarat untuk memesan.
  Future<String?> addressOf(Position position) async {
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'format': 'jsonv2',
        'lat': position.latitude.toString(),
        'lon': position.longitude.toString(),
        'zoom': '18',
        'addressdetails': '1',
      });
      final response = await _client.get(
        uri,
        // Kebijakan Nominatim: identitas aplikasi wajib jelas.
        headers: {'User-Agent': 'FoodRescueApp/1.0'},
      ).timeout(const Duration(seconds: 5));

      if (response.statusCode != 200) return null;

      final json = jsonDecode(response.body);
      if (json is! Map<String, dynamic>) return null;
      final display = json['display_name'];
      if (display is! String || display.trim().isEmpty) return null;
      return display.trim();
    } on Exception catch (e) {
      AppLog.warn('Reverse geocoding gagal: $e');
      return null;
    }
  }
}

/// P7 Advanced Feature #2: Lokasi (GPS).
///
/// Dipakai untuk menampilkan titik jemput terdekat dan mengisi alamat
/// pengantaran. Menangani semua kasus izin:
///   - GPS mati          -> serviceDisabled
///   - izin ditolak      -> denied
///   - ditolak permanen  -> deniedForever (+ arahkan ke Settings)
class GeolocatorLocationRepository implements LocationRepository {
  GeolocatorLocationRepository({ReverseGeocoder? geocoder})
    : _geocoder = geocoder ?? ReverseGeocoder();

  final ReverseGeocoder _geocoder;

  @override
  Future<LocationResult> getCurrentPosition() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const LocationResult(
          permission: LocationPermissionState.serviceDisabled,
          errorMessage: 'GPS belum aktif. Nyalakan lokasi di perangkat kamu.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        return const LocationResult(
          permission: LocationPermissionState.denied,
          errorMessage: 'Izin lokasi ditolak. Kamu tetap bisa memesan tanpa lokasi.',
        );
      }

      if (permission == LocationPermission.deniedForever) {
        return const LocationResult(
          permission: LocationPermissionState.deniedForever,
          errorMessage:
              'Izin lokasi diblokir permanen. Aktifkan lewat pengaturan aplikasi.',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 15),
        ),
      );

      return LocationResult(
        position: position,
        address: await _geocoder.addressOf(position),
        permission: LocationPermissionState.granted,
      );
    } on Exception catch (e) {
      AppLog.error('Lokasi gagal', e);
      return const LocationResult(
        permission: LocationPermissionState.denied,
        errorMessage: 'Lokasi tidak bisa diambil. Isi alamat manual saja.',
      );
    }
  }

  @override
  Future<bool> openAppSettings() => Geolocator.openAppSettings();
}

/// State lokasi user. Null = belum diminta / belum ada.
class LocationNotifier extends AsyncNotifier<LocationResult?> {
  @override
  LocationResult? build() => null;

  Future<void> request() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(locationRepositoryProvider).getCurrentPosition(),
    );
  }

  Future<void> openSettings() async {
    await ref.read(locationRepositoryProvider).openAppSettings();
  }
}

final locationRepositoryProvider = Provider<LocationRepository>((ref) {
  return GeolocatorLocationRepository();
});

final locationProvider =
    AsyncNotifierProvider<LocationNotifier, LocationResult?>(LocationNotifier.new);
