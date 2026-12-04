# P12 · 02 — Mitigasi Risiko Penyimpanan Sensitif

Lanjutan dari [01 · Identifikasi risiko](./P12_01_IDENTIFIKASI_RISIKO.md).
Risiko yang ditutup: **token sesi + PII tersimpan plaintext di
`SharedPreferences`, dan ikut backup otomatis Android**.

## Ringkasan hasil

| Sebelum | Sesudah |
|---|---|
| Token JWT ditulis `plaintext` ke `SharedPreferences` | Token di `flutter_secure_storage` (Keystore/Keychain) |
| Profil (nama, email, telepon, alamat) + token satu JSON | Profil tetap di prefs, **token dihapus dari JSON** |
| `android:allowBackup` tidak diset → default `true` | `allowBackup="false"` + `dataExtractionRules` mengosongkan cloud-backup & device-transfer |
| Sesama file bocor = akun diambil alih | Token butuh akses Keystore perangkat; backup tidak membawanya |

Test: **92 lulus**, `flutter analyze` bersih.

## 1 — Token dipisah ke penyimpanan terenkripsi

Berkas baru `lib/core/session/secret_vault.dart`:

```dart
abstract class SecretVault {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}
```

`SecureSecretVault` memakai `FlutterSecureStorage`:

```dart
const FlutterSecureStorage(
  aOptions: AndroidOptions(),   // AES-GCM + kunci dibungkus Keystore
  iOptions: IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
  ),
);
```

`first_unlock_this_device` dipilih supaya item Keychain **tidak** ikut pindah
perangkat lewat iCloud dan hanya bisa dibaca setelah perangkat pernah dibuka.

Vault sengaja **tidak pernah melempar** dan **tidak** jatuh kembali ke
penyimpanan plaintext. Kalau plugin gagal (Keystore rusak, web tanpa secure
context), nilainya dianggap tidak ada dan dicatat via `AppLog.warn` — sesi
hilang masih lebih aman daripada token bocor.

## 2 — `SessionStore`: token dan profil dipisah

`lib/core/session/session_store.dart`

| Data | Tempat | Alasan |
|---|---|---|
| `token` | `SecretVault` (`food_rescue_token`) | Kunci akun — satu-satunya yang benar-benar rahasia |
| `id`, `name`, `email`, `role`, `phone`, `address` | `SharedPreferences` (`food_rescue_session`) | PII ringkas, bukan kredensial; dibutuhkan agar form terisi saat offline |

`write()` menulis token ke vault lalu JSON **tanpa** `token`.
`clear()` menghapus keduanya.

## 3 — Migrasi sesi lama (tanpa memaksa login ulang)

Sesi versi lama masih menyimpan token di JSON. `read()` menanganinya sekali:

```dart
var token = await _vault.read(_tokenKey);

final legacyToken = json['token'];
if (token == null && legacyToken is String && legacyToken.isNotEmpty) {
  token = legacyToken;
  await _vault.write(_tokenKey, legacyToken);
  await _stripLegacyToken(json);   // JSON ditulis ulang tanpa token
}
```

Pengguna lama tetap masuk, dan token plaintext hilang dari disk pada
pembacaan pertama.

## 4 — Backup Android ditutup

`android/app/src/main/AndroidManifest.xml`

```xml
<application
    android:allowBackup="false"
    android:fullBackupContent="false"
    android:dataExtractionRules="@xml/data_extraction_rules"
    ...>
```

`android/app/src/main/res/xml/data_extraction_rules.xml` — Android 12+:

```xml
<data-extraction-rules>
    <cloud-backup>
        <exclude domain="sharedpref" path="." />
        <exclude domain="file" path="." />
        <exclude domain="database" path="." />
    </cloud-backup>
    <device-transfer>
        ... sama ...
    </device-transfer>
</data-extraction-rules>
```

`allowBackup="false"` masih diperlukan untuk Android ≤ 11 yang tidak membaca
`dataExtractionRules`.

## 5 — Test regresi

`test/orders_persistence_test.dart` (7 test, +3 baru):

| Test | Membuktikan |
|---|---|
| `token tidak pernah ditulis ke SharedPreferences` | JSON prefs berisi email tapi **tidak** berisi token; token ada di vault |
| `sesi lama dengan token di JSON dimigrasikan ke vault` | Token lama pindah ke vault, JSON ditulis ulang tanpa token |
| `logout menghapus sesi di prefs dan vault` | `clear()` benar-benar membersihkan dua tempat |
| `vault berisi token tapi JSON hilang = belum login` | Token yatim tidak menghasilkan sesi setengah jadi |

Fake `InMemorySecretVault` di `test/support/fakes.dart` membuat test tidak
menyentuh plugin platform.

## 6 — Batas yang belum ditutup

| Hal | Status |
|---|---|
| Rotasi/revoke token server saat logout | Di luar lingkup P12 (butuh tabel token/denylist) |
| Enkripsi PII (`name`, `email`, `phone`, `address`) di prefs | Sengaja tidak — bukan kredensial, dan enkripsi lokal tanpa kunci pengguna hanya menambah lapisan semu |
| APK release diverifikasi ulang | **Tidak bisa di mesin ini**: NDK `28.2.13676358` tidak terpasang, jadi `flutter build apk` berhenti di konfigurasi sebelum kompilasi. Manifest & `data_extraction_rules` sudah divalidasi sebagai XML yang sah. |
| Web production | `flutter_secure_storage` di web butuh **secure context** (HTTPS atau localhost). Di `http://` biasa vault gagal dan pengguna harus login ulang tiap sesi — bukan kebocoran, tapi perlu diingat saat deploy. |

`minSdk` proyek = 24 (dari Flutter 3.47.5), di atas syarat
`flutter_secure_storage` v11 (API 23).

## 7 — Bukti verifikasi

```
flutter analyze  -> No issues found!
flutter test     -> 00:16 +92: All tests passed!
flutter build web --release -> Built build/web
XML manifest     -> OK (allowBackup=false, dataExtractionRules terpasang)
XML rules        -> OK (3 exclude per domain)
flutter build apk --debug -> gagal: NDK 28.2.13676358 tidak terpasang (bukan error kode)
```
