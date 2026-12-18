# Multi-stage: image akhir hanya berisi binary hasil AOT + libsqlite3.
# Build: docker build -t food-rescue-api .
# Run  : docker run -p 8080:8080 -v foodrescue-data:/data \
#          -e JWT_SECRET=$(dart run tool/gen_secret.dart) food-rescue-api

FROM dart:stable AS build
WORKDIR /app

# Salin manifest dulu supaya layer `pub get` di-cache selama dependency tetap.
COPY pubspec.* ./
RUN dart pub get

COPY . .
RUN dart compile exe bin/server.dart -o /app/server

FROM debian:bookworm-slim

# libsqlite3-dev: menyediakan libsqlite3.so yang dicari package:sqlite3
# (paket runtime saja hanya punya libsqlite3.so.0). curl = HEALTHCHECK.
RUN apt-get update \
    && apt-get install -y --no-install-recommends libsqlite3-dev curl ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY --from=build /app/server /app/server

# Semua data runtime di /data supaya cukup satu volume yang di-mount.
# Tanpa volume, SQLite di dalam container hilang setiap restart/redeploy.
ENV HOST=0.0.0.0 \
    PORT=8080 \
    DATABASE_FILE=/data/food_rescue.db \
    UPLOAD_DIR=/data/uploads

RUN mkdir -p /data/uploads
VOLUME ["/data"]

EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD curl -fsS "http://127.0.0.1:${PORT}/health" || exit 1

CMD ["/app/server"]
