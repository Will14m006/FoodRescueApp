# P12 · 01 — Identifikasi Risiko

> Instruksi: "Pilih satu risiko pada izin perangkat, penyimpanan sensitif, log.
> Sebutkan fitur, pemicu, serta data atau akses yang terpapar."

## Risiko yang dipilih: **penyimpanan sensitif**

Token sesi (JWT) dan data pribadi pengguna disimpan **plaintext** di
`SharedPreferences`, dan Android mengizinkan pencadangan otomatis file itu.

Ini yang dipilih karena dampaknya paling langsung: satu file yang bisa dibaca
= akun bisa dipakai orang lain. Izin perangkat (kamera/lokasi) hanya aktif saat
layar tertentu dibuka dan tidak menyimpan apa pun; log hanya berisi
method + path, bukan token.

## Fitur yang terpapar

`SessionStore` — menyimpan sesi supaya pengguna tidak perlu login ulang setiap
membuka aplikasi.

| Berkas | Baris | Isi |
|---|---|---|
| `lib/core/session/session_store.dart` | 62–65 | `SharedPreferencesAsync` (tanpa enkripsi) |
| `lib/core/session/session_store.dart` | 97–107 | menulis `token`, `id`, `name`, `email`, `role`, `phone`, `address` |
| `lib/main.dart` | 52 | instance `SharedPreferencesAsync` dibuat saat start |
| `android/app/src/main/AndroidManifest.xml` | `<application>` | **tidak** ada `android:allowBackup="false"` → default `true` |
| `lib/providers/auth_provider.dart` | 30–50 | sesi lokal dipakai lagi kalau `GET /auth/me` gagal (mode offline) |

## Pemicu

1. **Backup otomatis Android** — tanpa `allowBackup="false"`, file
   `shared_preferences` ikut ke Google Drive / `adb backup`. Siapa pun yang
   punya akses ke akun Google perangkat atau ke komputer lewat ADB bisa
   menarik file itu.
2. **Perangkat root / akses filesystem** — `/data/data/<pkg>/shared_prefs/`
   (atau `files/datastore/`) terbaca apa adanya, tanpa perlu menebak kunci.
3. **Perangkat dipakai bersama / hilang** — sesi masih sah sampai
   `JWT_TTL_MINUTES=60` habis, dan aplikasi tetap memakai sesi lokal saat
   server tidak terjangkau (poin 5 di tabel atas).

## Data / akses yang terpapar

| Data | Dampak bila bocor |
|---|---|
| `token` (JWT) | **Akses penuh ke akun** selama ≤60 menit: baca ubah profil, buat/batalkan pesanan, lihat riwayat, dan untuk merchant mengubah katalog & ongkir. Signature diverifikasi server, jadi token tidak bisa dipalsukan — tapi token asli tetap berlaku. |
| `id`, `role` | Menentukan sasaran; `role: admin` menandai akun paling berharga. |
| `name`, `email`, `phone` | PII langsung: identitas + nomor yang bisa dipakai phishing/SIM swap. |
| `address` | Alamat rumah pengguna — risiko fisik, bukan cuma digital. |

Yang **tidak** terpapar: password (tidak pernah disimpan di klien, hanya
bcrypt di server) dan isi database server.

## Tingkat risiko

**Sedang–Tinggi.** Bukan celah yang bisa dieksploitasi dari jarak jauh tanpa
perangkat, tapi begitu perangkat atau backup-nya diakses, dampaknya adalah
pengambilalihan akun penuh sampai token kedaluwarsa. Mitigasi ada di tahap
berikutnya.

## Arah mitigasi (untuk tahap 02)

- Pindahkan `token` ke `flutter_secure_storage` (Keystore/Keychain); PII
  ringkas boleh tetap di prefs karena bukan rahasia.
- `android:allowBackup="false"` + `dataExtractionRules` yang mengecualikan
  berkas sesi.
- Pertimbangkan `token` tidak dipakai ulang saat offline untuk aksi tulis.
