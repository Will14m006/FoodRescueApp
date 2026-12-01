import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import '../core/ui/app_feedback.dart';
import '../core/utils/formatters.dart';
import '../models/surplus_food_model.dart';
import '../providers/cart_provider.dart';
import '../routes/app_routes.dart';
import '../widgets/circle_icon_button.dart';
import '../widgets/food_image.dart';
import '../widgets/primary_button.dart';
import '../widgets/responsive_body.dart';

/// Detail satu makanan surplus.
///
/// Bukan lagi halaman pemesanan langsung: pembeli menambahkan ke keranjang,
/// lalu memesan lewat halaman checkout. Alurnya sama seperti GoFood.
///
/// Nama pemesan tidak ditanyakan: server memakai nama akun yang login.
class FoodDetailScreen extends ConsumerStatefulWidget {
  final SurplusFood food;

  const FoodDetailScreen({super.key, required this.food});

  @override
  ConsumerState<FoodDetailScreen> createState() => _FoodDetailScreenState();
}

class _FoodDetailScreenState extends ConsumerState<FoodDetailScreen> {
  int _quantity = 1;

  SurplusFood get food => widget.food;

  void _addToCart() {
    final cart = ref.read(cartProvider.notifier);

    if (!cart.canAdd(food)) {
      _confirmReplaceStore(cart.merchantName ?? 'toko lain');
      return;
    }

    if (!cart.add(food, quantity: _quantity)) {
      AppFeedback.error(context, 'Sisa porsi hanya ${food.quota}.');
      return;
    }

    AppFeedback.success(context, 'Ditambahkan ke keranjang.');
    Navigator.pop(context);
  }

  Future<void> _confirmReplaceStore(String currentStore) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        title: const Text('Ganti toko?'),
        content: Text(
          'Keranjangmu berisi makanan dari $currentStore. Satu pesanan hanya '
          'untuk satu toko. Kosongkan keranjang dan tambahkan ${food.name}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Ganti'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    ref.read(cartProvider.notifier).clear();
    ref.read(cartProvider.notifier).add(food, quantity: _quantity);
    AppFeedback.success(context, 'Keranjang diganti.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cartCount = ref.watch(cartCountProvider);
    final lineTotal = food.discountPrice * _quantity;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md + 2,
                AppSpacing.md + 2,
                AppSpacing.md + 2,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  CircleIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: 'Kembali',
                    onPressed: () => Navigator.pop(context),
                    background: AppColors.surface,
                    foreground: AppColors.textPrimary,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Text(
                      'Detail Makanan',
                      style: AppTextStyles.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (cartCount > 0)
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        Navigator.pushNamed(context, AppRoutes.cart);
                      },
                      icon: const Icon(Icons.shopping_cart_rounded, size: 18),
                      label: Text('($cartCount)'),
                    ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.sm,
                  AppSpacing.xl,
                  AppSpacing.xxl,
                ),
                child: ResponsiveBody(
                  maxWidth: 640,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.xl),
                        child: AspectRatio(
                          aspectRatio: 16 / 10,
                          child: FoodImage(food: food),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(food.merchantName, style: AppTextStyles.caption),
                      if (food.merchantAddress != null)
                        Text(
                          food.merchantAddress!,
                          style: AppTextStyles.caption.copyWith(fontSize: 11.5),
                        ),
                      const SizedBox(height: 2),
                      Text(
                        food.name,
                        style: AppTextStyles.headline.copyWith(fontSize: 20),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          Text(
                            food.formattedDiscountPrice,
                            style: AppTextStyles.bodyStrong.copyWith(
                              fontSize: 18,
                              color: AppColors.primaryDark,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          Text(
                            food.formattedOriginalPrice,
                            style: AppTextStyles.caption.copyWith(
                              decoration: TextDecoration.lineThrough,
                              decorationColor: AppColors.textHint,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.accentLight,
                              borderRadius: BorderRadius.circular(AppRadius.pill),
                            ),
                            child: Text(
                              '-${food.discountPercent}%',
                              style: AppTextStyles.base.copyWith(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: AppColors.accentDark,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.md + 2),
                        decoration: BoxDecoration(
                          color: AppColors.warningLight,
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.timer_outlined,
                              size: 20,
                              color: AppColors.warning,
                            ),
                            const SizedBox(width: AppSpacing.sm + 2),
                            Expanded(
                              child: Text(
                                'Ambil pukul ${food.pickupWindow}. '
                                'Sisa ${food.quota} porsi.',
                                style: AppTextStyles.body.copyWith(
                                  fontSize: 13,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        food.description,
                        style: AppTextStyles.body.copyWith(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      Row(
                        children: [
                          Text('Jumlah', style: AppTextStyles.bodyStrong),
                          const Spacer(),
                          _Stepper(
                            value: _quantity,
                            onMinus: _quantity > 1
                                ? () => setState(() => _quantity -= 1)
                                : null,
                            onPlus: _quantity < food.quota
                                ? () => setState(() => _quantity += 1)
                                : null,
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Subtotal', style: AppTextStyles.caption),
                                Text(
                                  Formatters.rupiah(lineTotal),
                                  style: AppTextStyles.bodyStrong.copyWith(
                                    fontSize: 17,
                                    color: AppColors.primaryDark,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            flex: 2,
                            child: PrimaryButton(
                              text: 'Tambah ke Keranjang',
                              icon: Icons.add_shopping_cart_rounded,
                              onPressed: _addToCart,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.value,
    required this.onMinus,
    required this.onPlus,
  });

  final int value;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 36,
          height: 36,
          child: IconButton(
            tooltip: 'Kurangi',
            padding: EdgeInsets.zero,
            iconSize: 18,
            onPressed: onMinus,
            style: IconButton.styleFrom(
              backgroundColor: AppColors.surfaceVariant,
              foregroundColor: AppColors.textPrimary,
            ),
            icon: const Icon(Icons.remove_rounded),
          ),
        ),
        SizedBox(
          width: 40,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyStrong.copyWith(fontSize: 15),
          ),
        ),
        SizedBox(
          width: 36,
          height: 36,
          child: IconButton(
            tooltip: 'Tambah',
            padding: EdgeInsets.zero,
            iconSize: 18,
            onPressed: onPlus,
            style: IconButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.textOnPrimary,
            ),
            icon: const Icon(Icons.add_rounded),
          ),
        ),
      ],
    );
  }
}
