import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import '../core/utils/formatters.dart';
import '../models/order_model.dart';

/// P9: satu widget card pesanan untuk Status Pesanan & Riwayat Pesanan.
///
/// Bedanya hanya aksi opsional di bagian bawah. Rincian multi-item diringkas
/// jadi satu baris ("3 porsi") supaya kartu tetap pendek.
///
/// P13: kartu bisa diketuk untuk melihat rincian lengkap ([onTap]) — dulu
/// pembeli hanya melihat nama makanan pertama dan tidak bisa memastikan isi
/// pesanannya.
class OrderCard extends StatelessWidget {
  /// Aksi Update (Selesai / Batalkan). Null = card read-only (riwayat).
  final Widget? actions;
  final Order order;
  final VoidCallback? onTap;

  const OrderCard({super.key, required this.order, this.actions, this.onTap});

  Color get _statusColor => Color(order.status.colorValue);

  bool get _isDelivery => order.fulfillment == Fulfillment.delivery;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md + 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(),
            const SizedBox(height: AppSpacing.xs + 2),
            Text(
              'Atas nama: ${order.buyerName}  •  ${order.quantity} porsi',
              style: AppTextStyles.caption,
            ),
            if (order.items.length > 1) ...[
              const SizedBox(height: 4),
              for (final item in order.items)
                Text(
                  '${item.quantity}× ${item.foodName}',
                  style: AppTextStyles.caption.copyWith(fontSize: 11.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
            const SizedBox(height: AppSpacing.xs + 2),
            _buildPriceRow(),
            if (_isDelivery && order.deliveryAddress != null) ...[
              const SizedBox(height: 4),
              Text(
                'Antar ke: ${order.deliveryAddress}',
                style: AppTextStyles.caption.copyWith(fontSize: 11.5),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            if (order.note != null) ...[
              const SizedBox(height: 4),
              Text(
                'Catatan: ${order.note}',
                style: AppTextStyles.caption.copyWith(
                  fontSize: 11.5,
                  fontStyle: FontStyle.italic,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            if (actions != null) ...[
              const SizedBox(height: AppSpacing.md),
              actions!,
            ] else ...[
              const SizedBox(height: AppSpacing.xs + 2),
              Text(
                Formatters.dateTime(order.createdAt),
                style: AppTextStyles.caption.copyWith(
                  color: AppColors.textHint,
                  fontSize: 11,
                ),
              ),
            ],
          ],
        ),
      ),
    );

    if (onTap == null) return card;

    // Material + InkWell supaya ada ripple; GestureDetector tidak memberi
    // umpan balik visual apa pun saat diketuk.
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: card,
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        Expanded(
          child: Text(
            order.surplusFoodName,
            style: AppTextStyles.bodyStrong.copyWith(fontSize: 15),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        StatusBadge(label: order.status.label, color: _statusColor),
      ],
    );
  }

  Widget _buildPriceRow() {
    return Row(
      children: [
        Text(
          'Total: ${Formatters.rupiah(order.totalPrice)}',
          style: AppTextStyles.bodyStrong.copyWith(
            color: AppColors.primary,
            fontSize: 13,
          ),
        ),
        const SizedBox(width: AppSpacing.md + 2),
        Flexible(
          child: order.pickupCode == null
              ? Text(
                  _isDelivery ? 'Diantar' : 'Ambil di toko',
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textHint,
                    fontSize: 11,
                  ),
                )
              : Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    order.pickupCode!,
                    style: AppTextStyles.base.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primaryDark,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
        ),
      ],
    );
  }
}

/// Badge status (PENDING / COMPLETED / CANCELLED) — dipakai bersama.
class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;

  const StatusBadge({super.key, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        label,
        style: AppTextStyles.base.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}
