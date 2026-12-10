import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import '../core/utils/formatters.dart';
import '../repositories/order_repository.dart' show PromoOption;

/// Hasil pemilihan voucher. Null dari [openVoucherScreen] = batal;
/// [promoId] null di dalam objek = "tanpa voucher".
class VoucherSelection {
  const VoucherSelection(this.promoId);

  final int? promoId;
}

/// Halaman daftar voucher, gaya "apply voucher" GoFood.
///
/// Voucher yang tidak memenuhi syarat tetap tampil tetapi tidak bisa ditekan
/// dan diberi warna abu-abu gelap, dengan alasan dari server di bawahnya.
Future<VoucherSelection?> openVoucherScreen(
  BuildContext context, {
  required List<PromoOption> promos,
  required int? selectedId,
}) {
  return Navigator.push<VoucherSelection>(
    context,
    MaterialPageRoute(
      builder: (_) => VoucherScreen(promos: promos, selectedId: selectedId),
    ),
  );
}

class VoucherScreen extends StatelessWidget {
  const VoucherScreen({
    super.key,
    required this.promos,
    required this.selectedId,
  });

  final List<PromoOption> promos;
  final int? selectedId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        title: const Text('Pilih Voucher'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.lg,
          AppSpacing.xl,
          AppSpacing.xxl,
        ),
        children: [
          _VoucherTile(
            title: 'Tanpa voucher',
            subtitle: 'Bayar harga normal',
            selected: selectedId == null,
            enabled: true,
            onTap: () =>
                Navigator.pop(context, const VoucherSelection(null)),
          ),
          if (promos.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xxl),
              child: Text(
                'Belum ada voucher yang tersedia.',
                textAlign: TextAlign.center,
                style: AppTextStyles.body,
              ),
            ),
          for (final promo in promos) ...[
            const SizedBox(height: AppSpacing.sm),
            _VoucherTile(
              title: promo.title,
              subtitle: promo.eligible
                  ? 'Hemat ${Formatters.rupiah(promo.discount)}'
                  : promo.reason ?? promo.description,
              selected: selectedId == promo.id,
              enabled: promo.eligible,
              onTap: () =>
                  Navigator.pop(context, VoucherSelection(promo.id)),
            ),
          ],
        ],
      ),
    );
  }
}

class _VoucherTile extends StatelessWidget {
  const _VoucherTile({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final background = !enabled
        ? AppColors.surfaceVariant
        : (selected ? AppColors.primarySoft : AppColors.surface);
    final titleColor = enabled
        ? (selected ? AppColors.primaryDark : AppColors.textPrimary)
        : AppColors.textSecondary;

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md + 2),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.outline,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.confirmation_number_outlined,
              size: 20,
              color: enabled ? AppColors.accentDark : AppColors.textHint,
            ),
            const SizedBox(width: AppSpacing.sm + 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.bodyStrong.copyWith(
                      fontSize: 13,
                      color: titleColor,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: AppTextStyles.caption.copyWith(
                      fontSize: 11,
                      color: enabled
                          ? AppColors.textSecondary
                          : AppColors.textHint,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.chevron_right_rounded,
              size: 18,
              color: selected ? AppColors.primary : AppColors.textHint,
            ),
          ],
        ),
      ),
    );
  }
}
