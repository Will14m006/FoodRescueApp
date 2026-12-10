"""Buat slide presentasi Food Rescue (5 poin wajib). Jalankan: python docs/presentasi/make_slides.py"""
from pathlib import Path

from pptx import Presentation
from pptx.dml.color import RGBColor
from pptx.enum.shapes import MSO_SHAPE
from pptx.enum.text import PP_ALIGN, MSO_ANCHOR
from pptx.util import Inches, Pt

OUT = Path(__file__).with_name("FoodRescue_Presentasi.pptx")
SHOTS = Path(__file__).resolve().parents[1] / "screenshots"

GREEN = RGBColor(0x1B, 0x7A, 0x4B)
DARK = RGBColor(0x14, 0x2A, 0x20)
MINT = RGBColor(0xE3, 0xF4, 0xEA)
GREY = RGBColor(0x5B, 0x6B, 0x63)
WHITE = RGBColor(0xFF, 0xFF, 0xFF)
ORANGE = RGBColor(0xF2, 0x8C, 0x28)

prs = Presentation()
prs.slide_width = Inches(13.333)
prs.slide_height = Inches(7.5)
BLANK = prs.slide_layouts[6]
W = prs.slide_width
H = prs.slide_height


def slide():
    return prs.slides.add_slide(BLANK)


def text(s, x, y, w, h, content, size=18, color=DARK, bold=False, align=PP_ALIGN.LEFT,
         anchor=MSO_ANCHOR.TOP):
    box = s.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(h))
    tf = box.text_frame
    tf.word_wrap = True
    tf.vertical_anchor = anchor
    tf.margin_left = tf.margin_right = Inches(0.05)
    lines = content.split("\n")
    for i, line in enumerate(lines):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.alignment = align
        p.space_after = Pt(6)
        # "**teks**" -> teks tebal
        for j, chunk in enumerate(line.split("**")):
            r = p.add_run()
            r.text = chunk
            r.font.size = Pt(size)
            r.font.bold = bold or j % 2 == 1
            r.font.color.rgb = color
            r.font.name = "Segoe UI"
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
        shp.adjustments[0] = 0.08
    shp.text_frame.word_wrap = True
    return shp


def header(s, kicker, title, num):
    """Kepala slide: nomor poin + judul + garis aksen."""
    rect(s, 0, 0, 0.32, 7.5, GREEN, radius=False)
    text(s, 0.75, 0.38, 10.5, 0.4, kicker.upper(), 13, GREEN, bold=True)
    text(s, 0.75, 0.78, 11.6, 0.9, title, 34, DARK, bold=True)
    text(s, 11.6, 0.45, 1.2, 0.6, num, 40, MINT, bold=True, align=PP_ALIGN.RIGHT)


def footer(s, n):
    text(s, 0.75, 6.95, 6, 0.35, "Food Rescue · PBL Pemrograman Mobile", 10, GREY)
    text(s, 11.9, 6.95, 0.8, 0.35, str(n), 10, GREY, align=PP_ALIGN.RIGHT)


def bullets(s, x, y, w, items, size=17, gap=0.06):
    box = s.shapes.add_textbox(Inches(x), Inches(y), Inches(w), Inches(4.6))
    tf = box.text_frame
    tf.word_wrap = True
    for i, (head, body) in enumerate(items):
        p = tf.paragraphs[0] if i == 0 else tf.add_paragraph()
        p.space_after = Pt(12)
        r = p.add_run()
        r.text = "•  "
        r.font.size = Pt(size)
        r.font.color.rgb = GREEN
        r.font.bold = True
        if head:
            r = p.add_run()
            r.text = head
            r.font.size = Pt(size)
            r.font.bold = True
            r.font.color.rgb = DARK
        r = p.add_run()
        r.text = body
        r.font.size = Pt(size)
        r.font.color.rgb = GREY


# ---------------------------------------------------------------- 1. Judul
s = slide()
rect(s, 0, 0, W, H, GREEN, radius=False)
rect(s, 0, 5.0, W, 2.5, RGBColor(0x16, 0x66, 0x3E), radius=False)
text(s, 1.0, 1.35, 11, 0.5, "PROYEK AKHIR · PEMROGRAMAN MOBILE", 16, MINT, bold=True)
text(s, 1.0, 1.9, 11.3, 2.2, "Food Rescue", 68, WHITE, bold=True)
text(s, 1.0, 3.15, 11.3, 1.2,
     "Selamatkan makanan surplus, hemat hemat makanan", 24, MINT)
text(s, 1.35, 5.55, 7, 1.0,
     "Pembeli  ·  Toko  ·  Admin\nFlutter + Dart backend (shelf + SQLite)", 16, WHITE)
text(s, 8.4, 5.55, 4, 1.0,
     "Nama: ________________\nNIM: ________________", 14, MINT)

# ------------------------------------------------------ 2. Masalah & pengguna
s = slide()
header(s, "Poin 1 — masalah & pengguna sasaran", "Masalah nyata yang diselesaikan", "1")

rect(s, 0.75, 1.95, 5.5, 4.6, MINT)
text(s, 1.05, 2.15, 4.9, 0.4, "MASALAH", 13, GREEN, bold=True)
bullets(s, 1.0, 2.6, 5.0, [
    ("Makanan layak dibuang. ", "Warung, kafe, bakery membuang sisa makanan "
     "tiap tutup karena tidak habis terjual."),
    ("Pembeli nanggung harga. ", "Mahasiswa & pekerja butuh makan layak dengan "
     "budget terbatas, terutama malam hari."),
    ("Tidak ada jembatan. ", "Belum ada platform lokal yang mempertemukan "
     "ketersediaan sisa dengan pembeli secara real-time."),
], size=15)

rect(s, 6.65, 1.95, 5.95, 2.15, WHITE, line=GREEN)
text(s, 6.95, 2.1, 5.4, 0.4, "PENGGUNA SASARAN", 13, GREEN, bold=True)
text(s, 6.95, 2.55, 5.4, 1.4,
     "**Pembeli** — mahasiswa/pekerja hemat.\n"
     "**Toko** — warung, kafe, bakery yang punya sisa.\n"
     "**Admin** — pengawas akun, menu, dan voucher.", 15)

rect(s, 6.65, 4.3, 5.95, 2.25, GREEN)
text(s, 6.95, 4.45, 5.4, 0.4, "PERAN APLIKASI", 13, MINT, bold=True)
text(s, 6.95, 4.9, 5.4, 1.5,
     "Toko mengunggah sisa makanan dengan diskon, pembeli memesan dan "
     "ambil/antar, pesanan diverifikasi dengan kode pickup. "
     "Makanan tidak terbuang, pembeli hemat.", 15, WHITE)
footer(s, 2)

# --------------------------------------------------------- 3. Fitur vs target
s = slide()
header(s, "Poin 2 — fitur selesai", "Hasil akhir dibandingkan target awal", "2")

rows = [
    ("Autentikasi + peran (pembeli/toko/admin)", "Selesai"),
    ("Katalog surplus, pencarian, kategori", "Selesai"),
    ("Keranjang & checkout multi-item", "Selesai"),
    ("Ongkir flat per toko (0 = tanpa antar)", "Selesai"),
    ("Voucher / promo tanpa kode", "Selesai"),
    ("QRIS simulasi + status pembayaran", "Selesai ¹"),
    ("Alur pesanan + kode pickup", "Selesai"),
    ("Dashboard toko: menu, pesanan, statistik", "Selesai"),
    ("Dashboard admin: akun, menu, pesanan, voucher", "Selesai"),
    ("Filter periode hari/bulan/rentang (P20)", "Selesai"),
    ("GPS, kamera, notifikasi lokal", "Selesai"),
    ("Payment gateway & push server", "Belum ²"),
]
tx, ty = 0.9, 1.95
text(s, tx, ty - 0.35, 6, 0.3, "TARGET", 12, GREY, bold=True)
text(s, tx + 6.4, ty - 0.35, 4, 0.3, "HASIL", 12, GREY, bold=True)
for i, (item, state) in enumerate(rows):
    y = ty + i * 0.375
    done = state.startswith("Selesai")
    rect(s, 0.75, y, 11.85, 0.33, MINT if i % 2 == 0 else WHITE, radius=False)
    text(s, tx, y + 0.02, 6.4, 0.3, item, 13)
    color = GREEN if done else ORANGE
    text(s, tx + 6.4, y + 0.02, 5.2, 0.3, state, 13, color, bold=True)
text(s, 0.75, 6.55, 12, 0.35,
     "¹ simulasi backend, bukan uang nyata   ·   ² tercatat di roadmap (slide UAT)", 10, GREY)
footer(s, 3)

# ------------------------------------------------------------ 4. Arsitektur
s = slide()
header(s, "Poin 3 — arsitektur aplikasi", "Alur data: antarmuka → API → database", "3")

CLIENT = [
    ("screens/  (UI layer)", 2.95, 1.15),
    ("providers/  (Riverpod state)", 3.85, 1.15),
    ("repositories/  (API per domain)", 4.75, 1.15),
    ("core/network/ApiClient  (JWT, timeout, error)", 5.65, 1.15),
]
rect(s, 0.7, 1.85, 5.3, 4.2, MINT)
text(s, 0.95, 2.0, 4.8, 0.35, "FLUTTER APP — Android APK / Chrome", 12, GREEN, bold=True)
for i, (label, y, h) in enumerate(CLIENT):
    shp = rect(s, 1.0, y, 4.7, 0.6, WHITE, line=GREEN)
    tf = shp.text_frame
    p = tf.paragraphs[0]
    p.alignment = PP_ALIGN.CENTER
    r = p.add_run()
    r.text = label
    r.font.size = Pt(13)
    r.font.color.rgb = DARK
    if i < len(CLIENT) - 1:
        text(s, 3.1, y + 0.6, 0.4, 0.15, "▼", 9, GREEN, align=PP_ALIGN.CENTER)
text(s, 1.0, 6.3, 4.7, 0.4, "Sesi di Keystore / secure storage", 11, GREY)

# panah jaringan
text(s, 6.05, 3.0, 1.3, 1.4, "HTTP\nJSON\nJWT", 13, GREEN, bold=True, align=PP_ALIGN.CENTER,
     anchor=MSO_ANCHOR.MIDDLE)
shp = s.shapes.add_shape(MSO_SHAPE.RIGHT_ARROW, Inches(6.1), Inches(4.35), Inches(1.15), Inches(0.35))
shp.fill.solid(); shp.fill.fore_color.rgb = GREEN; shp.line.fill.background()
shp = s.shapes.add_shape(MSO_SHAPE.LEFT_ARROW, Inches(6.1), Inches(2.6), Inches(1.15), Inches(0.35))
shp.fill.solid(); shp.fill.fore_color.rgb = MINT; shp.line.color.rgb = GREEN

rect(s, 7.35, 1.85, 5.3, 4.2, WHITE, line=GREEN)
text(s, 7.6, 2.0, 4.8, 0.35, "DART BACKEND — shelf, satu proses", 12, GREEN, bold=True)
server = [
    ("Middleware: SecurityHeaders → CORS → accessLog → errorHandler", 2.35),
    ("authGuard: JWT + peran + akun aktif", 3.05),
    ("routes: auth · foods · orders · merchants · admin", 3.75),
    ("promo_engine · pickup_code (Random.secure)", 4.45),
    ("drift → SQLite  data/food_rescue.db", 5.15),
]
for i, (label, y) in enumerate(server):
    shp = rect(s, 7.65, y, 4.7, 0.58, MINT if i < 4 else GREEN)
    p = shp.text_frame.paragraphs[0]
    p.alignment = PP_ALIGN.CENTER
    r = p.add_run()
    r.text = label
    r.font.size = Pt(12)
    r.font.bold = i == 4
    r.font.color.rgb = WHITE if i == 4 else DARK

text(s, 0.75, 6.25, 12.2, 0.6,
     "Aturan: widget tidak pernah memanggil HTTP · server tidak percaya klien "
     "(harga, ongkir, voucher, kuota, kode dihitung di server) · error selalu "
     "berbentuk {code, message}.", 11, GREY)
footer(s, 4)

# ---------------------------------------------------------- 5. Demo alur
s = slide()
header(s, "Poin 4 — demo langsung", "Satu alur utama + satu kondisi gagal", "4")

steps = [
    ("1", "Login pembeli", "Katalog surplus tampil"),
    ("2", "Tambah ke keranjang", "Multi-item dari satu toko"),
    ("3", "Checkout + voucher", "Ongkir & potongan dihitung server"),
    ("4", "Bayar QRIS (simulasi)", "Status menunggu konfirmasi"),
    ("5", "Toko: terima → siap", "Laptop, dashboard toko"),
    ("6", "Pembeli konfirmasi pickup", "Kode RESCUE-XXXXXXXX → selesai"),
]
for i, (num, title, sub) in enumerate(steps):
    x = 0.75 + i * 2.02
    rect(s, x, 2.0, 1.8, 1.7, MINT)
    text(s, x + 0.12, 2.08, 0.5, 0.4, num, 20, GREEN, bold=True)
    text(s, x + 0.12, 2.5, 1.6, 0.7, title, 13, DARK, bold=True)
    text(s, x + 0.12, 3.2, 1.6, 0.45, sub, 10, GREY)

rect(s, 0.75, 4.1, 5.8, 2.35, WHITE, line=ORANGE)
text(s, 1.0, 4.2, 5.3, 0.35, "KONDISI GAGAL YANG DITUNJUKKAN", 12, ORANGE, bold=True)
text(s, 1.0, 4.6, 5.3, 1.7,
     "1.  Voucher tidak memenuhi syarat → tampil abu-abu & terkunci, "
     "alasan dari server.\n"
     "2.  Kode pickup salah → server menolak, pesanan tetap menunggu.\n"
     "3.  Form tidak valid / jaringan putus → pesan ramah + tombol coba lagi.",
     13)

rect(s, 6.85, 4.1, 5.75, 2.35, GREEN)
text(s, 7.1, 4.2, 5.2, 0.35, "YANG INGIN DITUNJUKKAN", 12, MINT, bold=True)
text(s, 7.1, 4.6, 5.2, 1.7,
     "HP = pembeli, laptop = toko & admin, di Wi-Fi yang sama.\n"
     "Aksi di satu layar langsung terlihat di layar lain — data nyata, "
     "bukan mockup.", 13, WHITE)
footer(s, 5)

# ----------------------------------------------------------- 6. Pengujian
s = slide()
header(s, "Poin 5 — pengujian & UAT", "Siapa menguji, apa temuannya", "5")

rect(s, 0.75, 1.9, 3.6, 1.35, MINT)
text(s, 0.95, 1.98, 3.2, 0.35, "PENGUJI", 12, GREEN, bold=True)
text(s, 0.95, 2.35, 3.2, 0.85,
     "Pengembang + 2–3 teman kelas\n(di HP & laptop, satu Wi-Fi)", 12)

rect(s, 4.65, 1.9, 4.0, 1.35, MINT)
text(s, 4.85, 1.98, 3.6, 0.35, "SKENARIO", 12, GREEN, bold=True)
text(s, 4.85, 2.35, 3.6, 0.85,
     "17 skenario: daftar, checkout, voucher, pembayaran, alur pesanan, "
     "filter periode, izin GPS/kamera", 12)

rect(s, 8.95, 1.9, 3.65, 1.35, MINT)
text(s, 9.15, 1.98, 3.3, 0.35, "OTOMATIS", 12, GREEN, bold=True)
text(s, 9.15, 2.35, 3.3, 0.85,
     "232 tes backend + 121 tes Flutter — semua lulus", 12)

rect(s, 0.75, 3.45, 5.9, 2.95, WHITE, line=GREEN)
text(s, 1.0, 3.55, 5.4, 0.35, "TEMUAN PENTING (SUDAH DITUTUP)", 12, GREEN, bold=True)
text(s, 1.0, 3.95, 5.4, 2.35,
     "**Simpan alamat toko gagal di web.** CORS tidak mengizinkan PUT, "
     "browser memblokir request → pesan \"tidak bisa terhubung\".\n"
     "→ PUT ditambahkan + tes. Bila dibiarkan: alur pengantaran mati "
     "di laptop meski HP normal.\n\n"
     "**Tombol tangguhkan admin macet** setelah satu kali tekan → "
     "diperbaiki; admin tidak perlu restart aplikasi.", 11)

rect(s, 6.95, 3.45, 5.65, 2.95, RGBColor(0xFD, 0xF1, 0xE1))
text(s, 7.2, 3.55, 5.1, 0.35, "MASIH TERBUKA — DAMPAKNYA", 12, ORANGE, bold=True)
text(s, 7.2, 3.95, 5.1, 2.35,
     "**QRIS masih simulasi** → belum ada uang yang berpindah / rekonsiliasi.\n"
     "**Notifikasi hanya lokal** → pembeli tak tahu pesanan siap saat app "
     "tertutup.\n"
     "**SQLite satu mesin** → belum siap banyak pengguna serentak.\n"
     "Semua tercatat di roadmap presentasi.", 11)
footer(s, 6)

# -------------------------------------------------------------- 7. Penutup
s = slide()
rect(s, 0, 0, W, H, GREEN, radius=False)
text(s, 1.0, 1.6, 11.3, 1.0, "Terima kasih", 48, WHITE, bold=True)
text(s, 1.0, 2.75, 11.3, 1.6,
     "Food Rescue — makanan terselamatkan, pembeli hemat,\n"
     "toko tidak merugi.", 22, MINT)
text(s, 1.0, 4.6, 11.3, 1.4,
     "Repository: github.com/Will14m006/FoodRescueApp\n"
     "Dokumen: docs/PRESENTASI_DEMO.md · SKENARIO_DEMO.md · "
     "ARSITEKTUR_PENJELASAN.md · UAT_PENGUJIAN.md", 13, WHITE)
text(s, 1.0, 6.3, 11.3, 0.5, "Pertanyaan?", 18, MINT, bold=True)

# ------------------------------------------------- gambar tangkapan layar
pics = [("p8_03_dashboard_mobile.png", "Dashboard pembeli"),
        ("p8_04_dashboard_desktop.png", "Tampilan laptop")]
for name, caption in pics:
    path = SHOTS / name
    if not path.exists():
        continue
    s = slide()
    header(s, "Lampiran — tangkapan layar", caption, "+")
    pic = s.shapes.add_picture(str(path), Inches(0), Inches(0))
    max_h = Inches(5.6)
    max_w = Inches(11.0)
    scale = min(max_w / pic.width, max_h / pic.height)
    pic.width = int(pic.width * scale)
    pic.height = int(pic.height * scale)
    pic.left = int((W - pic.width) / 2)
    pic.top = Inches(1.85)
    footer(s, "A")

prs.save(OUT)
print(f"OK {OUT} — {len(prs.slides)} slide")
