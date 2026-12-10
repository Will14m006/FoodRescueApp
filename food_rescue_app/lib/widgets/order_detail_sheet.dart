import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import '../core/utils/formatters.dart';
import '../models/order_model.dart';

/// Rincian satu pesanan: semua item, ongkir, potongan promo, alamat, catatan.
///
/// P13: kartu pesanan hanya menampilkan pesanan pertama + "N porsi", jadi
/// pembeli tidak bisa memastikan apa saja yang ia pesan. Bottom sheet ini
/// memakai data yang sudah ada di [order] — tidak ada request tambahan.
Future<void> showOrderDetailSheet(BuildContext context, Order order) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _OrderDetailSheet(order: order),
  );
}

class _OrderDetailSheet extends StatelessWidget {
  const _OrderDetailSheet({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    final items = order.items.isEmpty
        ? [
            OrderItem(
              foodId: order.foodId,
              foodName: order.surplusFoodName,
              quantity: order.quantity,
              unitPrice: order.quantity == 0
                  ? 0
                  : order.subtotal ~/ order.quantity,
              lineTotal: order.subtotal,
            ),
          ]
        : order.items;
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.outline,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text('Pesanan #${order.id}', style: AppTextStyles.title),
              const SizedBox(height: 2),
              Text(
                '${order.merchantName} • ${Formatters.dateTime(order.createdAt)}',
                style: AppTextStyles.caption,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Rincian makanan',
                style: AppTextStyles.bodyStrong.copyWith(fontSize: 13.5),
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final item in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.xs + 2),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          '${item.quantity}× ${item.foodName}',
                          style: AppTextStyles.body.copyWith(fontSize: 13),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        Formatters.rupiah(item.lineTotal),
                        style: AppTextStyles.bodyStrong.copyWith(fontSize: 13),
                      ),
                    ],
                  ),
                ),
              const Divider(height: AppSpacing.xl),
              _Row(
                label: 'Subtotal',
                value: Formatters.rupiah(
                  order.subtotal > 0 ? order.subtotal : order.totalPrice,
                ),
              ),
              if (order.discount > 0)
                _Row(
                  label: order.promoTitle ?? 'Potongan voucher',
                  value: '- ${Formatters.rupiah(order.discount)}',
                  color: AppColors.primary,
                ),
              if (order.deliveryFee > 0)
                _Row(
                  label: 'Ongkir',
                  value: Formatters.rupiah(order.deliveryFee),
                ),
              const Divider(height: AppSpacing.xl),
              _Row(
                label: 'Total',
                value: Formatters.rupiah(order.totalPrice),
                bold: true,
              ),
              const SizedBox(height: AppSpacing.lg),
              _Row(
                label: 'Metode',
                value: order.fulfillment.label,
              ),
              if (order.fulfillment == Fulfillment.delivery &&
                  order.deliveryAddress != null) ...[
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Antar ke: ${order.deliveryAddress}',
                  style: AppTextStyles.caption,
                ),
              ],
              if (order.note != null) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Catatan untuk toko',
                  style: AppTextStyles.bodyStrong.copyWith(fontSize: 13.5),
                ),
                const SizedBox(height: 2),
                Text(order.note!, style: AppTextStyles.caption),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    required this.value,
    this.color,
    this.bold = false,
  });

  final String label;
  final String value;
  final Color? color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final style = bold
        ? AppTextStyles.bodyStrong.copyWith(color: color ?? AppColors.textPrimary)
        : AppTextStyles.body.copyWith(color: color ?? AppColors.textPrimary);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          const SizedBox(width: AppSpacing.sm),
          Text(value, style: style),
        ],
      ),
    );
  }
}
