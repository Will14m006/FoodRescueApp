import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';

/// Skeleton loading (shimmer) yang dipakai saat katalog sedang dimuat.
///
/// Bentuknya mengikuti tata letak [FoodCard]: judul & harga di atas, foto
/// besar di tengah, lalu baris meta + tombol bulat. Kalau bentuk skeleton
/// berbeda dari kartu aslinya, transisi terasa "melompat".
class FoodCardSkeleton extends StatelessWidget {
  const FoodCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md + 2,
        AppSpacing.md + 2,
        AppSpacing.md + 2,
        AppSpacing.md + 2,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.outline.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SkeletonBlock(height: 12, width: 100),
          const SizedBox(height: 8),
          const _SkeletonBlock(height: 12, width: 70),
          const SizedBox(height: 6),
          const _SkeletonBlock(height: 11, width: 90),
          const SizedBox(height: AppSpacing.sm),
          const Expanded(
            child: _SkeletonBlock(
              width: double.infinity,
              radius: BorderRadius.all(Radius.circular(AppRadius.lg)),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: const [
              Expanded(child: _SkeletonBlock(height: 20, width: double.infinity)),
              SizedBox(width: AppSpacing.sm),
              _SkeletonBlock(
                width: 36,
                height: 36,
                radius: BorderRadius.all(Radius.circular(AppRadius.md)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SkeletonBlock extends StatefulWidget {
  final double? height;
  final double? width;
  final BorderRadius? radius;

  const _SkeletonBlock({
    this.height,
    this.width,
    this.radius,
  });

  @override
  State<_SkeletonBlock> createState() => _SkeletonBlockState();
}

class _SkeletonBlockState extends State<_SkeletonBlock>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Opacity(
          opacity: 0.35 + 0.35 * (_controller.value),
          child: child,
        );
      },
      child: Container(
        height: widget.height,
        width: widget.width,
        decoration: BoxDecoration(
          color: AppColors.surfaceVariant,
          borderRadius: widget.radius ?? BorderRadius.circular(8),
        ),
      ),
    );
  }
}
