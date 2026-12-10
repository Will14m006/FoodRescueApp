import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import '../core/ui/app_feedback.dart';
import '../core/utils/formatters.dart';
import '../models/order_model.dart';
import '../providers/checkout_provider.dart';

/// Halaman bayar QRIS **simulasi**.
///
/// Tidak ada penyedia pembayaran yang dipanggil: kode QR digambar lokal dari
/// id pesanan, dan tombol "Saya sudah bayar" memanggil `POST /orders/<id>/pay`
/// yang menandai pesanan lunas. Untuk Midtrans nanti, ganti [showQrisSheet]
/// dengan halaman checkout gateway — skema pesanan tidak perlu berubah.
///
/// [onPay] menentukan notifier mana yang dipakai. Default = checkout (alur
/// setelah membuat pesanan); halaman Status Pesanan mengirim notifier pesanan
/// supaya "bayar nanti" benar-benar berfungsi, bukan cuma pesan.
Future<bool?> showQrisSheet(
  BuildContext context, {
  required Order order,
  Future<void> Function()? onPay,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    backgroundColor: Colors.transparent,
    builder: (_) => _QrisSheet(order: order, onPay: onPay),
  );
}

class _QrisSheet extends ConsumerStatefulWidget {
  const _QrisSheet({required this.order, this.onPay});

  final Order order;
  final Future<void> Function()? onPay;

  @override
  ConsumerState<_QrisSheet> createState() => _QrisSheetState();
}

class _QrisSheetState extends ConsumerState<_QrisSheet> {
  bool _saving = false;

  Future<void> _confirmPaid() async {
    setState(() => _saving = true);
    try {
      final pay = widget.onPay;
      if (pay != null) {
        await pay();
      } else {
        await ref.read(checkoutProvider.notifier).pay(widget.order.id);
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppFeedback.error(context, userFacingError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.9,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.lg,
            AppSpacing.xl,
            AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.outline,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.qr_code_2_rounded,
                    color: AppColors.primaryDark,
                    size: 22,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text('Bayar dengan QRIS', style: AppTextStyles.title),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Pesanan #${order.id} • ${order.merchantName}',
                style: AppTextStyles.caption,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
              Container(
                padding: const EdgeInsets.all(AppSpacing.lg),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: AppColors.outline),
                ),
                child: Column(
                  children: [
                    AspectRatio(
                      aspectRatio: 1,
                      child: CustomPaint(
                        painter: _QrisPainter(seed: order.id),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      Formatters.rupiah(order.totalPrice),
                      style: AppTextStyles.headline.copyWith(
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'NMID: ID1024362487${order.id.toString().padLeft(4, '0')}',
                      style: AppTextStyles.caption.copyWith(fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.warningLight,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 18,
                      color: AppColors.warning,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        'Mode demo: QRIS ini dibuat aplikasi, bukan dari bank. '
                        'Tekan tombol di bawah untuk mensimulasikan pembayaran '
                        'berhasil.',
                        style: AppTextStyles.caption.copyWith(fontSize: 11.5),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _saving ? null : _confirmPaid,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_circle_rounded, size: 18),
                  label: Text(_saving ? 'Memproses...' : 'Saya sudah bayar'),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: _saving
                    ? null
                    : () => Navigator.pop(context, false),
                child: Text(
                  widget.onPay == null
                      ? 'Bayar nanti di halaman pesanan'
                      : 'Nanti saja',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Gambar "QRIS" palsu yang deterministik dari id pesanan.
///
/// Bukan QR yang bisa dipindai — memang tidak perlu, karena tidak ada gateway
/// yang membacanya. Tujuannya supaya halaman checkout bisa didemokan tanpa
/// jaringan dan tanpa aset gambar.
class _QrisPainter extends CustomPainter {
  _QrisPainter({required this.seed});

  final int seed;

  static const _modules = 25;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / _modules;
    final paint = Paint()..color = AppColors.textPrimary;
    final white = Paint()..color = Colors.white;

    canvas.drawRect(Offset.zero & size, white);

    // Generator sederhana: pola tetap per pesanan, bukan acak tiap repaint.
    var value = seed * 2654435761 & 0x7fffffff;
    int next() {
      value = (value * 1103515245 + 12345) & 0x7fffffff;
      return value;
    }

    for (var y = 0; y < _modules; y++) {
      for (var x = 0; x < _modules; x++) {
        // Tiga finder pattern di sudut, seperti QR asli.
        final inFinder = (x < 7 && y < 7) ||
            (x >= _modules - 7 && y < 7) ||
            (x < 7 && y >= _modules - 7);
        if (inFinder) continue;
        if (next() % 100 < 46) {
          canvas.drawRect(
            Rect.fromLTWH(x * cell, y * cell, cell, cell),
            paint,
          );
        }
      }
    }

    void finder(double left, double top) {
      final outer = Rect.fromLTWH(
        left * cell,
        top * cell,
        cell * 7,
        cell * 7,
      );
      canvas.drawRect(outer, paint);
      canvas.drawRect(outer.deflate(cell), white);
      canvas.drawRect(outer.deflate(cell * 2), paint);
    }

    finder(0, 0);
    finder((_modules - 7).toDouble(), 0);
    finder(0, (_modules - 7).toDouble());
  }

  @override
  bool shouldRepaint(covariant _QrisPainter oldDelegate) =>
      oldDelegate.seed != seed;
}
