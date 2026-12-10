/// Error yang aman ditampilkan ke pengguna.
///
/// [statusCode] null berarti permintaan tidak sampai ke server (jaringan).
class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => message;
}

/// Sembunyikan detail exception internal/plugin dari UI; tampilkan pesan
/// yang memang ditujukan untuk pengguna ([ApiException]).
String userFacingError(Object error) {
  if (error is ApiException) return error.message;
  return 'Terjadi kendala. Coba lagi sebentar.';
}
