# Deploy Online 24/7 (Backend) + Rilis APK Otomatis

Tujuan: backend hidup di cloud (laptop boleh mati, jaringan bebas), dan APK
release dibangun GitHub Actions setiap kali tag versi dipush.

## 1. Backend di cloud

### Berkas yang dipakai

| Berkas | Fungsi |
| --- | --- |
| `backend/Dockerfile` | multi-stage: `dart:stable` untuk `dart compile exe`, lalu `debian:bookworm-slim` + `libsqlite3-0` |
| `backend/.dockerignore` | `.env`, `data/`, `.dart_tool/`, `test/` tidak masuk image |
| `backend/lib/config.dart` | baca `PORT` + `HOST` dari env (default `8080` / `0.0.0.0`) |
| `backend/bin/server.dart` | bind `config.host`; `--host` tetap menang untuk dev lokal |

### Env yang wajib diset di dashboard Render/Railway

```
JWT_SECRET=<hasil dart run tool/gen_secret.dart>   # >= 32 karakter, acak
DATABASE_FILE=/data/food_rescue.db
UPLOAD_DIR=/data/uploads
CORS_ORIGINS=https://<domain-web-demo>
LOG_SQL=false
BCRYPT_COST=12
```

`PORT` **jangan** diisi manual — Render/Railway menyuntiknya sendiri dan
`AppConfig` sudah membaca `PORT` dari environment (fallback `8080`).

`JWT_SECRET` wajib; server sengaja gagal start (exit 78) kalau kosong/pendek.

### Persistent disk (WAJIB)

SQLite tidak boleh berada di filesystem container — hilang setiap restart.
Pasang volume/disk dan mount ke `/data`:

- **Render**: service → *Disks* → Add Disk, Mount Path `/data`, Size 1 GB.
- **Railway**: service → *Variables/Settings* → Volumes → mount `/data`.
- **Docker lokal**: `docker run -v foodrescue-data:/data ...`

Karena `DATABASE_FILE=/data/food_rescue.db` dan `UPLOAD_DIR=/data/uploads`,
database **dan** foto menu ikut tersimpan di satu volume.

### Deploy

Render (cara paling singkat):

1. New → Web Service → repo ini.
2. Root Directory: `backend`
3. Environment: **Docker**.
4. Health Check Path: `/health`
5. Set env di atas, tambahkan disk `/data`.
6. Deploy. Uji: `curl https://<domain>/health` → `{"status":"ok",...}`.

Railway: New Project → Deploy from repo → root `backend`, Dockerfile otomatis
dikenali, set env + volume `/data`, lalu *Generate Domain*.

Build/run manual:

```bash
cd backend
docker build -t food-rescue-api .
docker run -p 8080:8080 -v foodrescue-data:/data \
  -e JWT_SECRET=$(dart run tool/gen_secret.dart) \
  food-rescue-api
```

Seed data demo (opsional, sekali saja setelah disk terpasang):

```bash
docker run --rm -v foodrescue-data:/data food-rescue-api true   # pastikan volume ada
# atau jalankan seed dari host dengan DATABASE_FILE menunjuk file volume
```

### CORS

`CORS_ORIGINS` diisi origin web demo, mis. `https://foodrescue-demo.onrender.com`.
Methods yang diizinkan sudah tetap: `GET, POST, PUT, PATCH, DELETE, OPTIONS`
(lihat `backend/lib/middleware/cors.dart`). Client Android tidak memakai CORS,
jadi backend tetap aman walau `CORS_ORIGINS` kosong.

## 2. Base URL di Flutter

`food_rescue_app/lib/core/config/api_config.dart` membaca
`--dart-define=API_BASE_URL=...`; tanpa itu dipakai default development
(`10.0.2.2:8080` untuk emulator Android, `127.0.0.1:8080` lainnya).

Build release **wajib HTTPS** — manifest release menolak HTTP polos, jadi
`API_BASE_URL` harus `https://...`.

## 3. Rilis APK otomatis

`.github/workflows/release-apk.yml`:

1. Dipicu push tag `v*` (mis. `v1.0.0`) atau manual (`workflow_dispatch`).
2. Jalankan `flutter analyze`, `flutter test`, lalu `dart test` backend.
3. Build: `flutter build apk --release --dart-define=API_BASE_URL=${{ secrets.API_BASE_URL }}`.
4. Unggah `FoodRescue-1.0.0.apk` ke GitHub Releases.

Secrets yang perlu dibuat (Settings → Secrets and variables → Actions):

| Secret | Wajib | Isi |
| --- | --- | --- |
| `API_BASE_URL` | ya | `https://<domain-backend>` |
| `ANDROID_KEYSTORE_BASE64` | tidak | `base64 -w0 release.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | tidak | password keystore |
| `ANDROID_KEY_ALIAS` | tidak | alias key |
| `ANDROID_KEY_PASSWORD` | tidak | password key |

Tanpa 4 secret keystore, build tetap menghasilkan APK (debug signing) yang bisa
dipasang untuk demo, tapi tidak layak Play Store.
### Cara merilis

```bash
git tag v1.0.0
git push origin v1.0.0
```

## 4. Build lokal (manual)

Debug untuk demo di HP, backend LAN:

```bash
cd food_rescue_app
flutter build apk --debug --dart-define=API_BASE_URL=http://192.168.100.34:8080
```

Release dengan backend cloud:

```bash
cd food_rescue_app
flutter build apk --release --dart-define=API_BASE_URL=https://<domain-backend>
```

Jalankan backend lokal dari HP di Wi-Fi yang sama:

```bash
cd backend
dart run bin/server.dart --host 0.0.0.0
```

## 5. Yang TIDAK boleh di-commit

`.env`, `key.properties`, `*.jks`, `*.db`, `backend/data/`. Semuanya sudah
tercantum di `.gitignore` root dan `backend/.gitignore`.
