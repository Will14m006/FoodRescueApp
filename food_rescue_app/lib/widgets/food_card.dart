import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import '../models/surplus_food_model.dart';
import 'food_image.dart';

/// Card makanan di katalog (Buyer Feed).
///
/// Susunan mengikuti referensi desain: nama → harga → foto besar → info
/// singkat → tombol `+`. Tinggi tiap bagian dipatok (bukan Expanded penuh)
/// supaya kartu tidak meluap di layar sempit atau font besar.
class FoodCard extends StatelessWidget {
  final SurplusFood food;
  final VoidCallback onBook;

  const FoodCard({super.key, required this.food, required this.onBook});

  @override
  Widget build(BuildContext context) {
    // P8 aksesibilitas: satu label ringkas supaya screen reader tidak
    // membacakan potongan-potongan teks card secara terpisah.
    return Semantics(
      label:
          '${food.name} dari ${food.merchantName}, ${food.formattedDiscountPrice}, '
          'sisa ${food.quota} porsi, ambil pukul ${food.pickupWindow}',
      button: false,
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: InkWell(
          onTap: onBook,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(
                color: AppColors.outline.withValues(alpha: 0.6),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TitleAndPrice(food: food),
                _Photo(food: food),
                _MetaRow(food: food, onBook: onBook),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TitleAndPrice extends StatelessWidget {
  const _TitleAndPrice({required this.food});

  final SurplusFood food;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md + 2,
        AppSpacing.md + 2,
        AppSpacing.md + 2,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Nama boleh 2 baris: memotong nama toko jadi "Nasi Goreng Sisa"
          // lebih buruk daripada kartu sedikit lebih tinggi.
          Text(
            food.name,
            style: AppTextStyles.bodyStrong.copyWith(fontSize: 13.5),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          // Wrap (bukan Row + Flexible): harga diskon tidak boleh dipotong.
          // Kalau satu baris tidak cukup, harga asli turun ke baris berikutnya,
          // bukan dipendekkan jadi "Rp 10...".
          const SizedBox(height: 3),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 5,
            runSpacing: 0,
            children: [
              Text(
                food.formattedDiscountPrice,
                style: AppTextStyles.bodyStrong.copyWith(
                  fontSize: 14,
                  color: AppColors.primaryDark,
                  fontWeight: FontWeight.w900,
                ),
                maxLines: 1,
              ),
              Text(
                food.formattedOriginalPrice,
                style: AppTextStyles.caption.copyWith(
                  fontSize: 9.5,
                  decoration: TextDecoration.lineThrough,
                  decorationColor: AppColors.textHint,
                ),
                maxLines: 1,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({required this.food});

  final SurplusFood food;

  @override
  Widget build(BuildContext context) {
    // Foto memakai sisa tinggi kartu: tinggi kartu mengikuti lebar kolom
    // grid, jadi tinggi tetap (mis. 100) meluap di layar sempit. Expanded
    // harus jadi child langsung Column, jadi Padding ada di dalamnya.
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.sm,
          AppSpacing.md,
          AppSpacing.sm,
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: FoodImage(food: food),
              ),
            ),
            // Diskon = alasan utama membeli surplus, jadi tetap terlihat
            // walau foto memakan ruang terbesar.
            Positioned(
              top: 6,
              left: 6,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  '-${food.discountPercent}%',
                  style: AppTextStyles.base.copyWith(
                    color: AppColors.textOnPrimary,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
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

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.food, required this.onBook});

  final SurplusFood food;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md + 2,
        0,
        AppSpacing.md + 2,
        AppSpacing.md + 2,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.access_time_rounded,
                      size: 12,
                      color: AppColors.textHint,
                    ),
                    const SizedBox(width: 3),
                    Flexible(
                      child: Text(
                        food.pickupWindow,
                        style: AppTextStyles.caption.copyWith(fontSize: 10.5),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Sisa ${food.quota} porsi',
                  style: AppTextStyles.caption.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: food.quota <= 2
                        ? AppColors.accentDark
                        : AppColors.primaryDark,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          // Tombol `+` kotak-rounded seperti referensi.
          Semantics(
            button: true,
            label: 'Pesan ${food.name}',
            child: Material(
              color: AppColors.primary,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: InkWell(
                onTap: onBook,
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: const SizedBox(
                  width: 34,
                  height: 34,
                  child: Icon(
                    Icons.add_rounded,
                    color: AppColors.textOnPrimary,
                    size: 21,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
