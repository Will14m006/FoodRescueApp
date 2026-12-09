import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import '../core/ui/app_feedback.dart';
import '../core/utils/formatters.dart';
import '../providers/cart_provider.dart';
import '../routes/app_routes.dart';
import '../widgets/app_dock.dart';
import '../widgets/circle_icon_button.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/food_image.dart';
import '../widgets/primary_button.dart';
import '../widgets/responsive_body.dart';

/// Keranjang belanja: satu toko, banyak makanan.
///
/// Alurnya seperti GoFood — keranjang dulu, lalu halaman checkout. Pesanan
/// baru dibuat di checkout, setelah pembeli memilih pickup/delivery, promo,
/// dan membayar.
class CartScreen extends ConsumerWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lines = ref.watch(cartProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: const RoleDock(active: DockTab.cart),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const _CartHeader(),
            Expanded(
              child: ResponsiveBody(
                maxWidth: 720,
                child: lines.isEmpty
                    ? EmptyStateView(
                        emoji: '🛒',
                        title: 'Keranjang Kosong',
                        message:
                            'Tambahkan makanan surplus dari toko favoritmu '
                            'lewat tombol + di katalog.',
                        actionLabel: 'Lihat Katalog',
                        onAction: () => Navigator.popUntil(
                          context,
                          (route) => route.isFirst,
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.xl,
                          AppSpacing.lg,
                          AppSpacing.xl,
                          AppSpacing.xxl + 40,
                        ),
                        children: [
                          _StoreCard(
                            storeName: lines.first.food.merchantName,
                            address: lines.first.food.merchantAddress,
                          ),
                          const SizedBox(height: AppSpacing.md + 2),
                          for (final line in lines) ...[
                            _CartRow(line: line),
                            const SizedBox(height: AppSpacing.sm + 2),
                          ],
                          const SizedBox(height: AppSpacing.sm),
                          _SubtotalCard(
                            count: ref.watch(cartCountProvider),
                            subtotal: ref.watch(cartProvider.notifier).subtotal,
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          PrimaryButton(
                            text: 'Lanjut ke Checkout',
                            icon: Icons.arrow_forward_rounded,
                            onPressed: () => Navigator.pushNamed(
                              context,
                              AppRoutes.checkout,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          TextButton(
                            onPressed: () =>
                                _confirmClear(context, ref),
                            child: const Text('Kosongkan keranjang'),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Konfirmasi sebelum mengosongkan keranjang.
///
/// P13: dulu satu tap langsung menghapus semua pilihan tanpa bisa di-undo —
/// salah tap berarti menyusun ulang keranjang dari awal.
Future<void> _confirmClear(BuildContext context, WidgetRef ref) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      title: const Text('Kosongkan Keranjang'),
      content: const Text(
        'Semua makanan di keranjang akan dihapus. Lanjutkan?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.error,
            foregroundColor: AppColors.textOnPrimary,
          ),
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Ya, Kosongkan'),
        ),
      ],
    ),
  );

  if (confirmed != true || !context.mounted) return;
  ref.read(cartProvider.notifier).clear();
  AppFeedback.info(context, 'Keranjang dikosongkan.');
}

class _CartHeader extends StatelessWidget {  const _CartHeader();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.xxl,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.gradientStart, AppColors.gradientEnd],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Kembali',
            onPressed: () => Navigator.popUntil(context, (r) => r.isFirst),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Keranjang',
            style: AppTextStyles.headline.copyWith(
              color: AppColors.textOnPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs + 2),
          Text(
            'Satu pesanan untuk satu toko',
            style: AppTextStyles.body.copyWith(
              color: AppColors.textOnPrimary.withValues(alpha: 0.9),
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _StoreCard extends StatelessWidget {
  const _StoreCard({required this.storeName, this.address});

  final String storeName;
  final String? address;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md + 2),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.outline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.storefront_rounded,
            size: 20,
            color: AppColors.primaryDark,
          ),
          const SizedBox(width: AppSpacing.sm + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  storeName,
                  style: AppTextStyles.bodyStrong.copyWith(fontSize: 14),
                ),
                if (address != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    address!,
                    style: AppTextStyles.caption.copyWith(fontSize: 11.5),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CartRow extends ConsumerWidget {
  const _CartRow({required this.line});

  final CartLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.read(cartProvider.notifier);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm + 2),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.outline),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.md),
            child: SizedBox(
              width: 56,
              height: 56,
              child: FoodImage(food: line.food),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  line.food.name,
                  style: AppTextStyles.bodyStrong.copyWith(fontSize: 13.5),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  Formatters.rupiah(line.food.discountPrice),
                  style: AppTextStyles.bodyStrong.copyWith(
                    color: AppColors.primaryDark,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          _QuantityStepper(
            quantity: line.quantity,
            onMinus: () => cart.decrease(line.food.id),
            onPlus: () {
              final added = cart.add(line.food);
              if (!added) {
                AppFeedback.error(
                  context,
                  'Sisa porsi hanya ${line.food.quota}.',
                );
              }
            },
          ),
        ],
      ),
    );
  }
}

class _QuantityStepper extends StatelessWidget {
  const _QuantityStepper({
    required this.quantity,
    required this.onMinus,
    required this.onPlus,
  });

  final int quantity;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepButton(
          icon: Icons.remove_rounded,
          tooltip: 'Kurangi',
          onPressed: onMinus,
          filled: false,
        ),
        SizedBox(
          width: 28,
          child: Text(
            '$quantity',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyStrong.copyWith(fontSize: 13),
          ),
        ),
        _StepButton(
          icon: Icons.add_rounded,
          tooltip: 'Tambah',
          onPressed: onPlus,
          filled: true,
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    required this.filled,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 32,
      height: 32,
      child: IconButton(
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        iconSize: 18,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          backgroundColor:
              filled ? AppColors.primary : AppColors.primarySoft,
          foregroundColor:
              filled ? AppColors.textOnPrimary : AppColors.primaryDark,
        ),
        icon: Icon(icon),
      ),
    );
  }
}

class _SubtotalCard extends StatelessWidget {
  const _SubtotalCard({required this.count, required this.subtotal});

  final int count;
  final int subtotal;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md + 2),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('Subtotal ($count porsi)', style: AppTextStyles.body),
          Text(
            Formatters.rupiah(subtotal),
            style: AppTextStyles.bodyStrong.copyWith(
              color: AppColors.primaryDark,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }
}
