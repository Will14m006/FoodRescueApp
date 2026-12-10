import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import '../models/surplus_food_model.dart';
import '../providers/auth_provider.dart';
import '../providers/catalog_provider.dart';
import '../routes/app_routes.dart';
import '../widgets/app_dock.dart';
import '../widgets/circle_icon_button.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/error_state_view.dart';
import '../widgets/food_card.dart';
import '../widgets/food_card_skeleton.dart';
import '../widgets/location_banner.dart';
import '../widgets/responsive_body.dart';

/// Fitur 1: Katalog Surplus (Buyer Feed).
///
/// Tata letak mengikuti referensi desain: header gradient dengan avatar &
/// alamat, banner promo, kategori bulat, lalu grid kartu 2 kolom.
///
/// State management memakai Riverpod. Layar ini hanya "membaca" state dari
/// catalogProvider dan menampilkan UI sesuai kondisinya:
///   - loading   -> skeleton shimmer
///   - data       -> daftar makanan (atau empty state kalau hasil filter 0)
///   - error      -> ErrorStateView dengan tombol Retry
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _clearSearch() {
    _searchController.clear();
    ref.read(searchQueryProvider.notifier).state = '';
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(catalogProvider);
    final searchQuery = ref.watch(searchQueryProvider);
    final category = ref.watch(selectedCategoryProvider);
    final user = ref.watch(currentUserProvider);
    final userName = user?.name ?? 'Food Rescuer';

    return Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: const RoleDock(active: DockTab.home),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _Header(userName: userName),
            // Header sudah hijau & melengkung; kartu promo & pencarian
            // menumpuk di atasnya dengan margin negatif supaya terlihat
            // bersambung seperti referensi.
            Transform.translate(
              offset: const Offset(0, -AppSpacing.lg),
              child: Column(
                children: [
                  if (user != null) const _GreetingBanner(),
                  const _SearchField(),
                ],
              ),
            ),
            Expanded(
              child: ResponsiveBody(
                maxWidth: 1100,
                child: catalogAsync.when(
                  loading: () => _buildSkeletonGrid(),
                  error: (error, stack) => ErrorStateView(
                    message: userFacingError(error),
                    onRetry: () => ref.read(catalogProvider.notifier).retry(),
                  ),
                  data: (foods) {
                    final filtered = _filter(foods, searchQuery, category);

                    return CustomScrollView(
                      slivers: [
                        const SliverToBoxAdapter(child: LocationBanner()),
                        SliverToBoxAdapter(
                          child: _CategoryRow(
                            selected: category,
                            onSelect: (cat) =>
                                ref
                                        .read(selectedCategoryProvider.notifier)
                                        .state =
                                    cat,
                          ),
                        ),
                        if (filtered.isEmpty)
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: EmptyStateView(
                              emoji:
                                  searchQuery.isEmpty &&
                                      category == FoodCategory.all
                                  ? '🍽️'
                                  : '🔍',
                              title:
                                  searchQuery.isEmpty &&
                                      category == FoodCategory.all
                                  ? 'Belum Ada Makanan Tersedia'
                                  : 'Pencarian Tidak Ditemukan',
                              message:
                                  searchQuery.isEmpty &&
                                      category == FoodCategory.all
                                  ? 'Semua makanan surplus hari ini sudah '
                                        'terpesan. Coba lagi besok!'
                                  : 'Tidak ada makanan yang cocok. Coba kata '
                                        'kunci atau kategori lain.',
                              actionLabel:
                                  searchQuery.isEmpty &&
                                      category == FoodCategory.all
                                  ? null
                                  : 'Reset Filter',
                              onAction:
                                  searchQuery.isEmpty &&
                                      category == FoodCategory.all
                                  ? null
                                  : () {
                                      _clearSearch();
                                      ref
                                          .read(
                                            selectedCategoryProvider.notifier,
                                          )
                                          .state = FoodCategory
                                          .all;
                                    },
                            ),
                          )
                        else
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.xl,
                              0,
                              AppSpacing.xl,
                              AppSpacing.xxl + 60,
                            ),
                            sliver: SliverGrid.builder(
                              gridDelegate:
                                  const SliverGridDelegateWithMaxCrossAxisExtent(
                                    maxCrossAxisExtent: 250,
                                    crossAxisSpacing: AppSpacing.md,
                                    mainAxisSpacing: AppSpacing.md,
                                    // Kartu tinggi & rapat seperti referensi:
                                    // lebih banyak konten per layar.
                                    childAspectRatio: 0.86,
                                  ),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
                                final food = filtered[index];
                                return FoodCard(
                                  food: food,
                                  onBook: () => Navigator.pushNamed(
                                    context,
                                    AppRoutes.booking,
                                    arguments: food,
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSkeletonGrid() {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.xl,
        AppSpacing.xxl,
      ),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 250,
        crossAxisSpacing: AppSpacing.md,
        mainAxisSpacing: AppSpacing.md,
        childAspectRatio: 0.86,
      ),
      itemCount: 4,
      itemBuilder: (context, index) => const FoodCardSkeleton(),
    );
  }

  List<SurplusFood> _filter(
    List<SurplusFood> foods,
    String query,
    FoodCategory category,
  ) {
    var result = foods;

    if (category != FoodCategory.all) {
      result = result.where((food) => food.category == category).toList();
    }

    if (query.isEmpty) return result;

    final keyword = query.toLowerCase();
    return result
        .where(
          (food) =>
              food.name.toLowerCase().contains(keyword) ||
              food.merchantName.toLowerCase().contains(keyword),
        )
        .toList();
  }
}

/// Header gradient: avatar, sapaan, dan tombol notifikasi/profil.
class _Header extends ConsumerWidget {
  const _Header({required this.userName});

  final String userName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.xxl + AppSpacing.sm,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.gradientStart, AppColors.gradientEnd],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: AppColors.textOnPrimary.withValues(alpha: 0.22),
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.textOnPrimary.withValues(alpha: 0.5),
                width: 2,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              userName.isNotEmpty ? userName[0].toUpperCase() : '?',
              style: AppTextStyles.bodyStrong.copyWith(
                color: AppColors.textOnPrimary,
                fontSize: 19,
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.eco_rounded,
                      color: AppColors.textOnPrimary,
                      size: 13,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Food Rescue',
                      style: AppTextStyles.caption.copyWith(
                        color: AppColors.textOnPrimary.withValues(alpha: 0.85),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  userName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.bodyStrong.copyWith(
                    color: AppColors.textOnPrimary,
                    fontSize: 17,
                  ),
                ),
              ],
            ),
          ),
          CircleIconButton(
            icon: Icons.receipt_long_rounded,
            tooltip: 'Status Pesanan',
            onPressed: () =>
                Navigator.pushNamed(context, AppRoutes.orderStatus),
          ),
          const SizedBox(width: AppSpacing.sm),
          CircleIconButton(
            icon: Icons.person_rounded,
            tooltip: 'Profil',
            onPressed: () => Navigator.pushNamed(context, AppRoutes.profile),
          ),
        ],
      ),
    );
  }
}

/// Banner promo. Tidak mengklaim "diskon 30%" karena promo seperti itu tidak
/// diatur di backend — isi banner memakai fakta yang memang benar.
class _GreetingBanner extends StatelessWidget {
  const _GreetingBanner();

  @override
  Widget build(BuildContext context) {
    return ResponsiveBody(
      maxWidth: 1100,
      child: Container(
        margin: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.lg,
          AppSpacing.xl,
          AppSpacing.md,
        ),
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [AppColors.primaryDarker, AppColors.primary],
          ),
          borderRadius: BorderRadius.circular(AppRadius.xl),
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryDarker.withValues(alpha: 0.18),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'SELAMATKAN MAKANAN',
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textOnPrimary.withValues(alpha: 0.8),
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Diskon sampai 70%\nsetiap hari',
                    style: AppTextStyles.bodyStrong.copyWith(
                      color: AppColors.textOnPrimary,
                      fontSize: 18,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Makanan enak, harga hemat, planet terjaga.',
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textOnPrimary.withValues(alpha: 0.85),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            const Icon(
              Icons.eco_rounded,
              color: AppColors.textOnPrimary,
              size: 46,
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchField extends ConsumerWidget {
  const _SearchField();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final searchQuery = ref.watch(searchQueryProvider);

    return ResponsiveBody(
      maxWidth: 1100,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: AppColors.outline),
            boxShadow: [
              BoxShadow(
                color: AppColors.primaryDarker.withValues(alpha: 0.05),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: TextField(
            textInputAction: TextInputAction.search,
            onChanged: (value) =>
                ref.read(searchQueryProvider.notifier).state = value,
            decoration: InputDecoration(
              hintText: 'Cari makanan atau toko...',
              hintStyle: AppTextStyles.body.copyWith(
                color: AppColors.textHint,
                fontSize: 13,
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                size: 20,
                color: AppColors.textHint,
              ),
              suffixIcon: searchQuery.isNotEmpty
                  ? IconButton(
                      tooltip: 'Hapus pencarian',
                      icon: const Icon(
                        Icons.clear_rounded,
                        size: 18,
                        color: AppColors.textHint,
                      ),
                      onPressed: () =>
                          ref.read(searchQueryProvider.notifier).state = '',
                    )
                  : null,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 13),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kategori berbentuk butir bulat seperti referensi: yang terpilih hijau,
/// sisanya putih dengan ikon abu.
class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.selected, required this.onSelect});

  final FoodCategory selected;
  final ValueChanged<FoodCategory> onSelect;

  static const _icons = {
    FoodCategory.all: Icons.grid_view_rounded,
    FoodCategory.bakery: Icons.bakery_dining_rounded,
    FoodCategory.main: Icons.rice_bowl_rounded,
    FoodCategory.snack: Icons.cookie_rounded,
    FoodCategory.drink: Icons.local_cafe_rounded,
  };

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 104,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.md,
          AppSpacing.xl,
          AppSpacing.sm,
        ),
        itemCount: FoodCategory.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.md),
        itemBuilder: (context, index) {
          final cat = FoodCategory.values[index];
          final isSelected = cat == selected;

          return Semantics(
            button: true,
            selected: isSelected,
            label: 'Kategori ${cat.label}',
            child: InkWell(
              onTap: () => onSelect(cat),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.primary : AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.lg + 2),
                      border: Border.all(
                        color: isSelected
                            ? AppColors.primary
                            : AppColors.outline,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: AppColors.primary.withValues(
                                  alpha: 0.28,
                                ),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      _icons[cat] ?? Icons.restaurant_rounded,
                      size: 24,
                      color: isSelected
                          ? AppColors.textOnPrimary
                          : AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox(
                    width: 68,
                    child: Text(
                      cat.label,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 11,
                        fontWeight: isSelected
                            ? FontWeight.w800
                            : FontWeight.w500,
                        color: isSelected
                            ? AppColors.primaryDark
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
