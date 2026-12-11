"""Buat slide presentasi Food Rescue (5 poin wajib). Jalankan: python docs/presentasi/make_slides.py"""
from pathlib import Path

from pptx import Presentation
from pptx.dml.color import RGBColor
from pptx.enum.shapes import MSO_SHAPE
from pptx.enum.text import PP_ALIGN, MSO_ANCHOR
from pptx.util import Inches, Pt

OUT = Path(__file__).with_name("FoodRescue_Presentasi.pptx")

GREEN = RGBColor(0x1B, 0x7A, 0x4B)
DARK = RGBColor(0x14, 0x2A, 0x20)
MINT = RGBColor(0xE3, 0xF4, 0xEA)
GREY = RGBColor(0x4E, 0x5D, 0x55)
WHITE = RGBColor(0xFF, 0xFF, 0xFF)
ORANGE = RGBColor(0xC2, 0x6A, 0x12)
CREAM = RGBColor(0xFD, 0xF3, 0xE6)

FONT = "Arial"

prs = Presentation()
prs.slide_width = Inches(13.333)
prs.slide_height = Inches(7.5)
BLANK = prs.slide_layouts[6]
SLIDE_W = prs.slide_width
SLIDE_H = prs.slide_height


def slide():
    return prs.slides.add_slide(BLANK)


def _fill_runs(p, line, size, color, bold, font):
    # "**teks**" -> teks tebal
    for j, chunk in enumerate(line.split("**")):
        if not chunk:
            continue
        r = p.add_run()
        r.text = chunk
        r.font.size = Pt(size)
        r.font.bold = bold or j % 2 == 1
        r.font.color.rgb = color
        r.font.name = font


def text(s, x, y, w, h, content, size=18, color=DARK, bold=False, align=PP_ALIGN.LEFT,
         anchor=MSO_ANCHOR.TOP, font=FONT, line_spacing=1.0):
    box = s.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    tf = box.text_frame
    tf.word_wrap = True
    tf.vertical_anchor = anchor
    tf.margin_left = tf.margin_right = Inches(0.05)
    tf.margin_top = tf.margin_bottom = 0
    for i, line in enumerate(content.split("\n")):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.alignment = align
        p.space_after = Pt(4)
        p.line_spacing = line_spacing
        _fill_runs(p, line, size, color, bold, font)
    return box


def rect(s, x, y, w, h, fill, radius=True, line=None):
    shp = s.shapes.add_shape(
        MSO_SHAPE.ROUNDED_RECTANGLE if radius else MSO_SHAPE.RECTANGLE,
        Inches(x), Inches(y), Inches(w), Inches(h))
    shp.fill.solid()
    shp.fill.fore_color.rgb = fill
    if line is None:
        shp.line.fill.background()
    else:
        shp.line.color.rgb = line
        shp.line.width = Pt(1.25)
    shp.shadow.inherit = False
    if radius:
        shp.adjustments[0] = 0.07
    tf = shp.text_frame
    tf.word_wrap = True
    tf.margin_left = tf.margin_right = Inches(0.12)
    tf.margin_top = tf.margin_bottom = Inches(0.06)
    return shp


def box_text(shp, content, size, color, bold=False, align=PP_ALIGN.CENTER):
    tf = shp.text_frame
    tf.vertical_anchor = MSO_ANCHOR.MIDDLE
    for i, line in enumerate(content.split("\n")):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.alignment = align
        _fill_runs(p, line, size, color, bold, FONT)


def header(s, kicker, title, num):
    """Kepala slide: nomor poin + judul + garis aksen."""
    rect(s, 0, 0, 0.3, 7.5, GREEN, radius=False)
    text(s, 0.75, 0.4, 10.5, 0.35, kicker.upper(), 12, GREEN, bold=True)
    text(s, 0.75, 0.8, 10.9, 0.8, title, 32, DARK, bold=True)
    text(s, 11.5, 0.42, 1.3, 0.9, num, 40, MINT, bold=True, align=PP_ALIGN.RIGHT)


def footer(s, n):
    text(s, 0.75, 6.95, 6, 0.35, "Food Rescue  ·  PBL Pemrograman Mobile", 10, GREY)
    text(s, 11.9, 6.95, 0.8, 0.35, str(n), 10, GREY, align=PP_ALIGN.RIGHT)


def bullets(s, x, y, w, items, size=15, space=12):
    box = s.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(4.4))
    tf = box.text_frame
    tf.word_wrap = True
    tf.margin_left = tf.margin_right = tf.margin_top = 0
    for i, (head, body) in enumerate(items):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.space_after = Pt(space)
        r = p.add_run()
        r.text = "•  "
        r.font.size = Pt(size)
        r.font.color.rgb = GREEN
        r.font.bold = True
        r.font.name = FONT
        if head:
            r = p.add_run()
            r.text = head
            r.font.size = Pt(size)
            r.font.bold = True
            r.font.color.rgb = DARK
            r.font.name = FONT
        r = p.add_run()
        r.text = body
        r.font.size = Pt(size)
        r.font.color.rgb = GREY
        r.font.name = FONT


# ---------------------------------------------------------------- 1. Judul
s = slide()
rect(s, 0, 0, SLIDE_W, SLIDE_H, GREEN, radius=False)
rect(s, 0, 5.2, SLIDE_W, 2.3, RGBColor(0x15, 0x63, 0x3C), radius=False)
text(s, 1.1, 1.4, 11, 0.45, "PROYEK AKHIR  ·  PEMROGRAMAN MOBILE", 16, MINT, bold=True)
text(s, 1.1, 1.95, 11.3, 1.6, "Food Rescue", 64, WHITE, bold=True)
text(s, 1.1, 3.3, 11.3, 0.9,
     "Menghubungkan makanan surplus dengan pembeli hemat", 24, MINT)
text(s, 1.1, 5.65, 6.6, 1.0,
     "Pembeli  ·  Toko  ·  Admin\nFlutter + Dart backend (shelf + SQLite)", 15, WHITE)
text(s, 8.3, 5.65, 4.0, 1.0,
     "Nama: ________________\nNIM:  ________________", 14, MINT)

# ------------------------------------------------------ 2. Masalah & pengguna
s = slide()
header(s, "Poin 1 — masalah & pengguna sasaran", "Masalah nyata yang diselesaikan", "1")

rect(s, 0.75, 1.95, 5.6, 4.7, MINT)
text(s, 1.0, 2.15, 5.0, 0.35, "MASALAH", 12, GREEN, bold=True)
bullets(s, 1.0, 2.55, 5.1, [
    ("Makanan layak dibuang. ", "Warung, kafe, dan bakery membuang sisa "
     "makanan tiap tutup karena tidak habis terjual."),
    ("Pembeli menanggung harga. ", "Mahasiswa & pekerja butuh makan layak "
     "dengan budget terbatas, terutama malam hari."),
    ("Tidak ada jembatan. ", "Belum ada platform lokal yang mempertemukan "
     "sisa makanan dengan pembeli secara real-time."),
])

rect(s, 6.65, 1.95, 5.95, 2.25, WHITE, line=GREEN)
text(s, 6.9, 2.15, 5.5, 0.35, "PENGGUNA SASARAN", 12, GREEN, bold=True)
text(s, 6.9, 2.55, 5.5, 1.5,
     "**Pembeli** — mahasiswa & pekerja hemat.\n"
     "**Toko** — warung, kafe, bakery yang punya sisa.\n"
     "**Admin** — pengawas akun, menu, dan voucher.", 14)

rect(s, 6.65, 4.45, 5.95, 2.2, GREEN)
text(s, 6.9, 4.62, 5.5, 0.35, "PERAN APLIKASI", 12, MINT, bold=True)
text(s, 6.9, 5.0, 5.5, 1.55,
     "Toko mengunggah sisa makanan dengan diskon. Pembeli memesan lalu "
     "ambil atau antar. Pesanan diverifikasi dengan kode pickup. "
     "Makanan tidak terbuang, pembeli hemat.", 14, WHITE)

# --------------------------------------------------------- 3. Fitur vs target
s = slide()
header(s, "Poin 2 — fitur selesai", "Hasil akhir dibandingkan target awal", "2")

rows = [
    ("Autentikasi + peran (pembeli / toko / admin)", "Selesai"),
    ("Katalog surplus, pencarian, kategori", "Selesai"),
    ("Keranjang & checkout multi-item", "Selesai"),
    ("Ongkir flat per toko (0 = tanpa antar)", "Selesai"),
    ("Voucher / promo tanpa kode", "Selesai"),
    ("QRIS simulasi + status pembayaran", "Selesai  *"),
    ("Alur pesanan + kode pickup", "Selesai"),
    ("Dashboard toko: menu, pesanan, statistik", "Selesai"),
    ("Dashboard admin: akun, menu, pesanan, voucher", "Selesai"),
    ("Filter periode hari / bulan / rentang", "Selesai"),
    ("GPS, kamera, notifikasi lokal", "Selesai"),
    ("Payment gateway asli & push server", "Belum  **"),
]
tx, ty = 0.95, 2.02
text(s, tx, ty - 0.38, 6, 0.3, "TARGET PROYEK AWAL", 11, GREY, bold=True)
text(s, tx + 6.5, ty - 0.38, 4.5, 0.3, "HASIL AKHIR", 11, GREY, bold=True)
for i, (item, state) in enumerate(rows):
    y = ty + i * 0.365
    rect(s, 0.75, y, 11.85, 0.32, MINT if i % 2 == 0 else WHITE, radius=False)
    text(s, tx, y + 0.03, 6.6, 0.28, item, 12.5)
    done = state.startswith("Selesai")
    text(s, tx + 6.5, y + 0.03, 5.0, 0.28, state, 12.5,
         GREEN if done else ORANGE, bold=True)
text(s, 0.75, 6.58, 12.0, 0.32,
     "* simulasi backend, bukan uang nyata      ** tercatat di roadmap (slide 6)",
     10, GREY)

# ------------------------------------------------------------ 4. Arsitektur
s = slide()
header(s, "Poin 3 — arsitektur aplikasi", "Alur data: antarmuka → API → database", "3")

rect(s, 0.7, 1.9, 5.3, 4.35, MINT)
text(s, 0.95, 2.05, 4.9, 0.35, "FLUTTER APP  —  Android APK / Chrome", 11.5,
     GREEN, bold=True)
layers = [
    ("screens/   (UI layer)", 2.45),
    ("providers/   (Riverpod state)", 3.1),
    ("repositories/   (API per domain)", 3.75),
    ("core/network/ApiClient  (JWT, timeout, error)", 4.4),
]
for i, (label, y) in enumerate(layers):
    shp = rect(s, 1.0, y, 4.7, 0.5, WHITE, line=GREEN)
    box_text(shp, label, 12, DARK)
    if i < len(layers) - 1:
        text(s, 3.2, y + 0.5, 0.4, 0.16, "▼", 8, GREEN, align=PP_ALIGN.CENTER)
shp = rect(s, 1.0, 5.3, 4.7, 0.62, GREEN)
box_text(shp, "core/storage  —  sesi di Keystore / secure storage", 11, WHITE, bold=True)

arr = s.shapes.add_shape(MSO_SHAPE.RIGHT_ARROW, Inches(6.1), Inches(4.1), Inches(1.15),
                         Inches(0.3))
arr.fill.solid(); arr.fill.fore_color.rgb = GREEN; arr.line.fill.background()
arr = s.shapes.add_shape(MSO_SHAPE.LEFT_ARROW, Inches(6.1), Inches(2.95), Inches(1.15),
                         Inches(0.3))
arr.fill.solid(); arr.fill.fore_color.rgb = MINT
arr.line.color.rgb = GREEN; arr.line.width = Pt(1)
text(s, 6.0, 3.45, 1.35, 0.6, "HTTP · JSON · JWT", 10, GREEN, bold=True,
     align=PP_ALIGN.CENTER)

rect(s, 7.35, 1.9, 5.3, 4.35, WHITE, line=GREEN)
text(s, 7.6, 2.05, 4.9, 0.35, "DART BACKEND  —  shelf, satu proses", 11.5,
     GREEN, bold=True)
server = [
    ("Middleware:  SecurityHeaders → CORS → accessLog → errorHandler", 2.45),
    ("authGuard:  JWT + peran + status akun", 3.1),
    ("routes:  auth · foods · orders · merchants · admin", 3.75),
    ("promo_engine  ·  pickup_code (Random.secure)", 4.4),
]
for label, y in server:
    shp = rect(s, 7.65, y, 4.7, 0.5, MINT)
    box_text(shp, label, 10.5, DARK)
shp = rect(s, 7.65, 5.3, 4.7, 0.62, GREEN)
box_text(shp, "drift  →  SQLite   data/food_rescue.db", 11, WHITE, bold=True)

text(s, 0.75, 6.42, 12.0, 0.5,
     "Aturan: widget tidak pernah memanggil HTTP  ·  server tidak percaya klien "
     "(harga, ongkir, voucher, kuota, kode dihitung di server)  ·  error selalu "
     "{code, message}.", 10, GREY)

# ---------------------------------------------------------- 5. Demo alur
s = slide()
header(s, "Poin 4 — demo langsung", "Satu alur utama + satu kondisi gagal", "4")

steps = [
    ("1", "Login pembeli", "Katalog surplus tampil"),
    ("2", "Tambah ke keranjang", "Multi-item dari satu toko"),
    ("3", "Checkout + voucher", "Ongkir & potongan dari server"),
    ("4", "Bayar QRIS (simulasi)", "Status menunggu konfirmasi"),
    ("5", "Toko: terima → siap", "Laptop, dashboard toko"),
    ("6", "Konfirmasi pickup", "Kode RESCUE → selesai"),
]
gap = 0.13
bw = (11.85 - gap * 5) / 6
for i, (num, title, sub) in enumerate(steps):
    x = 0.75 + i * (bw + gap)
    rect(s, x, 1.95, bw, 1.75, MINT)
    text(s, x + 0.14, 2.02, 0.5, 0.35, num, 18, GREEN, bold=True)
    text(s, x + 0.14, 2.4, bw - 0.26, 0.7, title, 12.5, DARK, bold=True,
         line_spacing=0.95)
    text(s, x + 0.14, 3.08, bw - 0.26, 0.55, sub, 9.5, GREY, line_spacing=0.95)

rect(s, 0.75, 3.95, 5.85, 2.55, CREAM, line=ORANGE)
text(s, 1.0, 4.1, 5.4, 0.32, "KONDISI GAGAL YANG DITUNJUKKAN", 11.5, ORANGE,
     bold=True)
text(s, 1.0, 4.5, 5.4, 1.9,
     "1.  Voucher tidak memenuhi syarat → abu-abu & terkunci, alasan dari server.\n"
     "2.  Kode pickup salah → server menolak, pesanan tetap menunggu.\n"
     "3.  Form tidak valid / jaringan putus → pesan ramah + coba lagi.", 12)

rect(s, 6.85, 3.95, 5.75, 2.55, GREEN)
text(s, 7.1, 4.1, 5.3, 0.32, "CARA MENUNJUKKAN", 11.5, MINT, bold=True)
text(s, 7.1, 4.5, 5.3, 1.9,
     "HP = pembeli, laptop = toko & admin, satu jaringan Wi-Fi.\n"
     "Aksi di satu layar langsung terlihat di layar lain: data nyata, "
     "bukan mockup.", 12, WHITE)

# ----------------------------------------------------------- 6. Pengujian
s = slide()
header(s, "Poin 5 — pengujian & UAT", "Siapa menguji, apa temuannya", "5")

cards = [
    ("PENGUJI", "Pengembang + 2–3 teman kelas (di HP & laptop, satu Wi-Fi)", 0.75, 3.75),
    ("SKENARIO", "17 skenario: daftar, checkout, voucher, pembayaran, alur pesanan, filter periode, izin GPS/kamera",
     4.72, 3.75),
    ("OTOMATIS", "232 tes backend + 121 tes Flutter, semuanya lulus", 8.69, 3.9),
]
for label, body, x, w in cards:
    rect(s, x, 1.9, w, 1.45, MINT)
    text(s, x + 0.2, 2.03, w - 0.4, 0.3, label, 11, GREEN, bold=True)
    text(s, x + 0.2, 2.38, w - 0.4, 0.9, body, 11.5, DARK)

rect(s, 0.75, 3.55, 5.85, 3.0, WHITE, line=GREEN)
text(s, 1.0, 3.72, 5.4, 0.32, "TEMUAN PENTING  (SUDAH DITUTUP)", 11, GREEN, bold=True)
text(s, 1.0, 4.1, 5.4, 2.35,
     "**Simpan alamat toko gagal di web.** CORS tidak mengizinkan PUT, "
     "browser memblokir request, muncul pesan \"tidak bisa terhubung\". "
     "PUT ditambahkan + tes. Bila dibiarkan, alur pengantaran mati di laptop "
     "meski HP normal.\n\n"
     "**Tombol tangguhkan admin macet** setelah satu kali tekan. "
     "Diperbaiki, admin tidak perlu restart aplikasi.", 11)

rect(s, 6.85, 3.55, 5.75, 3.0, CREAM)
text(s, 7.1, 3.72, 5.3, 0.32, "MASIH TERBUKA  —  DAMPAKNYA", 11, ORANGE, bold=True)
text(s, 7.1, 4.1, 5.3, 2.35,
     "**QRIS masih simulasi** → belum ada uang berpindah / rekonsiliasi.\n"
     "**Notifikasi hanya lokal** → pembeli tak tahu pesanan siap saat aplikasi "
     "tertutup.\n"
     "**SQLite satu mesin** → belum siap banyak pengguna serentak.\n"
     "Semua tercatat di roadmap.", 11)

# -------------------------------------------------------------- 7. Penutup
s = slide()
rect(s, 0, 0, SLIDE_W, SLIDE_H, GREEN, radius=False)
text(s, 1.1, 1.7, 11.2, 1.0, "Terima kasih", 46, WHITE, bold=True)
text(s, 1.1, 2.85, 11.2, 1.3,
     "Food Rescue — makanan terselamatkan, pembeli hemat,\ntoko tidak merugi.",
     22, MINT)
text(s, 1.1, 4.7, 11.2, 1.2,
     "Repository: github.com/Will14m006/FoodRescueApp\n"
     "Dokumen: docs/PRESENTASI_DEMO.md · SKENARIO_DEMO.md · "
     "ARSITEKTUR_PENJELASAN.md · UAT_PENGUJIAN.md", 12, WHITE)
text(s, 1.1, 6.3, 11.2, 0.5, "Pertanyaan?", 18, MINT, bold=True)

# ------------------------------------------------- gambar tangkapan layar
# Lampiran screenshot sengaja tidak dipakai: gambar dari repo memakai data
# lama (harga/stok berbeda) dan membuat file lebih rapuh di PowerPoint.

prs.save(OUT)
# python-pptx menulis sldSz type="screen4x3" walau ukurannya 16:9; PowerPoint
# lalu menawarkan "Repaired". Tulis ulang atribut itu setelah save.
import zipfile, shutil, tempfile, re  # noqa: E402

tmp = OUT.with_suffix(".tmp.pptx")
with zipfile.ZipFile(OUT) as zin, zipfile.ZipFile(tmp, "w", zipfile.ZIP_DEFLATED) as zout:
    for item in zin.infolist():
        data = zin.read(item.filename)
        if item.filename == "ppt/presentation.xml":
            data = re.sub(rb'<p:sldSz[^>]*type="[^"]*"[^>]*>',
                          lambda m: re.sub(rb' type="[^"]*"', b"", m.group(0)), data)
        zout.writestr(item, data)
shutil.move(str(tmp), str(OUT))
print(f"OK {OUT} — {len(prs.slides)} slide")
