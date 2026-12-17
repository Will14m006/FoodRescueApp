import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import '../core/ui/app_feedback.dart';
import '../core/utils/formatters.dart';
import '../providers/admin_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/date_range_provider.dart';
import '../repositories/admin_repository.dart';
import '../routes/app_routes.dart';
import '../widgets/app_dock.dart';
import '../widgets/app_text_field.dart';
import '../widgets/circle_icon_button.dart';
import '../widgets/date_range_bar.dart';
import '../widgets/responsive_body.dart';
import 'admin/admin_foods_tab.dart';
import 'admin/admin_orders_tab.dart';
import 'admin/admin_promos_tab.dart';
import 'admin/admin_users_tab.dart';
import '../core/network/api_exception.dart';

/// Dashboard admin: angka sistem, daftar user, katalog lintas toko, pesanan.
///
/// Admin **tidak** bisa mengubah peran siapa pun dari sini — backend tidak
/// menyediakan endpoint itu, dan memang seharusnya tidak. Yang bisa: meninjau
/// data dan menangguhkan akun yang menyalahgunakan aplikasi.
class AdminDashboardScreen extends ConsumerWidget {
  const AdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: AppColors.background,
        bottomNavigationBar: const RoleDock(active: DockTab.home),
        body: SafeArea(
          child: Column(
            children: [
              _Header(),
              const ResponsiveBody(maxWidth: 900, child: _ScopeBar()),
              ResponsiveBody(
                maxWidth: 900,
                child: DateRangeBar(
                  selection: ref.watch(adminRangeProvider),
                  onChanged: (value) =>
                      ref.read(adminRangeProvider.notifier).state = value,
                ),
              ),
              const ResponsiveBody(maxWidth: 900, child: _StatsStrip()),
              const TabBar(
                tabs: [
                  Tab(text: 'Pengguna'),
                  Tab(text: 'Makanan'),
                  Tab(text: 'Pesanan'),
                  Tab(text: 'Voucher'),
                ],
              ),
              const Expanded(
                child: ResponsiveBody(
                  maxWidth: 900,
                  child: TabBarView(
                    children: [
                      AdminUsersTab(),
                      AdminFoodsTab(),
                      AdminOrdersTab(),
                      AdminPromosTab(),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.lg,
        AppSpacing.xl,
        AppSpacing.xl,
      ),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.gradientStart, AppColors.gradientEnd],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.shield_rounded,
            color: AppColors.textOnPrimary,
            size: 22,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Dashboard Admin',
              style: AppTextStyles.bodyStrong.copyWith(
                color: AppColors.textOnPrimary,
                fontSize: 15,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Segarkan',
            onPressed: () {
              ref.invalidate(adminStatsProvider);
              ref.invalidate(adminUsersProvider);
              ref.invalidate(adminFoodsProvider);
              ref.invalidate(adminOrdersProvider);
            },
            icon: const Icon(
              Icons.refresh_rounded,
              color: AppColors.textOnPrimary,
              size: 22,
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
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

/// Pemilih cakupan dashboard: seluruh platform atau satu toko.
///
/// Memilih toko hanya mengubah angka di [_StatsStrip]; daftar akun tetap
/// global karena akun tidak dimiliki toko. Ganti pilihan = satu request baru.
class _ScopeBar extends ConsumerWidget {
  const _ScopeBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storesAsync = ref.watch(adminStoresProvider);
    final scope = ref.watch(adminScopeProvider);
    final stores = storesAsync.valueOrNull ?? const <AdminStoreSummary>[];

    // Toko yang dipilih bisa hilang setelah penyegaran (dihapus admin lain).
    // Kembalikan ke "semua" supaya dashboard tidak menampilkan angka kosong
    // tanpa penjelasan.
    if (scope != null &&
        stores.isNotEmpty &&
        !stores.any((s) => s.merchantId == scope)) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => ref.read(adminScopeProvider.notifier).state = null,
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        0,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppColors.outline),
        ),
        // Tinggi dipatok: menu dropdown mewarisi font tema, dan teks toko
        // yang besar membuat bar ini setinggi beberapa baris.
        child: SizedBox(
          height: 44,
          child: Row(
            children: [
              const Icon(
                Icons.storefront_rounded,
                size: 18,
                color: AppColors.primaryDark,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text('Tampilkan', style: AppTextStyles.caption),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int?>(
                    isExpanded: true,
                    isDense: true,
                    value: scope,
                    style: AppTextStyles.bodyStrong.copyWith(fontSize: 13),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    hint: const Text('Semua toko'),
                    // Menu sengaja pakai font tema yang sama, ukuran wajar.
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Semua toko'),
                      ),
                      for (final store in stores)
                        DropdownMenuItem<int?>(
                          value: store.merchantId,
                          child: Text(
                            store.storeName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      ref.read(adminScopeProvider.notifier).state = value;
                    },
                  ),
                ),
              ),
              // Koreksi alamat/ongkir toko terpilih. Endpoint sudah ada; ini
              // hanya jendela kecil supaya admin tak perlu alat lain.
              if (scope != null &&
                  stores.any((s) => s.merchantId == scope))
                IconButton(
                  tooltip: 'Ubah toko',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  icon: const Icon(
                    Icons.edit_location_alt_outlined,
                    size: 18,
                    color: AppColors.primaryDark,
                  ),
                  onPressed: () => _showStoreEditor(
                    context,
                    ref,
                    stores.firstWhere((s) => s.merchantId == scope),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showStoreEditor(
    BuildContext context,
    WidgetRef ref,
    AdminStoreSummary store,
  ) async {
    final user = ref.read(currentUserProvider);
    if (user == null) return;

    // Nilai dibaca lewat onChanged dan dikembalikan saat "Simpan": controller
    // yang di-dispose setelah dialog ditutup masih dipakai animasi keluar
    // ("used after being disposed"), dan `.text` setelah dispose pasti gagal.
    var addressValue = store.address ?? '';
    var feeValue = '${store.deliveryFee}';

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(store.storeName),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppTextField(
              label: 'Alamat toko',
              hint: 'Jl. Melati 12, Depok',
              initialValue: addressValue,
              onChanged: (v) => addressValue = v,
              maxLines: 2,
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              label: 'Ongkir (Rp, 0 = tanpa antar)',
              hint: '8000',
              initialValue: feeValue,
              onChanged: (v) => feeValue = v,
              keyboardType: TextInputType.number,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (saved != true || !context.mounted) return;

    final rawFee = feeValue.trim();
    final rawAddress = addressValue.trim();
    final deliveryFee = int.tryParse(rawFee);
    if (deliveryFee == null || deliveryFee < 0) {
      AppFeedback.error(context, 'Ongkir harus angka 0 atau lebih.');
      return;
    }

    try {
      await ref
          .read(adminRepositoryProvider)
          .updateMerchant(
            token: user.token,
            merchantId: store.merchantId,
            address: rawAddress,
            deliveryFee: deliveryFee,
          );
      ref.invalidate(adminFoodsProvider);
      if (context.mounted) {
        AppFeedback.success(context, 'Data toko diperbarui.');
      }
    } on Exception catch (error) {
      if (context.mounted) AppFeedback.error(context, userFacingError(error));
    }
  }
}

/// Enam angka ringkas, dua baris. Kartu yang bisa ditekan membuka tab terkait
/// supaya admin tidak perlu mencari manual.
class _StatsStrip extends ConsumerWidget {
  const _StatsStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(adminStatsProvider);

    return statsAsync.when(
      loading: () => const SizedBox(
        height: 76,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stack) => Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Text(
          userFacingError(error),
          style: AppTextStyles.caption.copyWith(color: AppColors.error),
        ),
      ),
      data: (stats) => _StatsGrid(stats: stats),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.stats});

  final AdminStats stats;

  @override
  Widget build(BuildContext context) {
    final cards = [
      (
        label: 'Pengguna',
        value: '${stats.totalUsers}',
        icon: Icons.people_alt_rounded,
      ),
      (label: 'Toko', value: '${stats.stores}', icon: Icons.storefront_rounded),
      (
        label: 'Makanan',
        value: '${stats.activeFoods}',
        icon: Icons.restaurant_rounded,
      ),
      (
        label: 'Pesanan',
        value: '${stats.totalOrders}',
        icon: Icons.receipt_long_rounded,
      ),
      (
        label: 'Porsi terselamatkan',
        value: '${stats.portionsSaved}',
        icon: Icons.eco_rounded,
      ),
      (
        label: 'Pendapatan',
        value: Formatters.rupiah(stats.revenue),
        icon: Icons.payments_rounded,
      ),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        0,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 640 ? 3 : 2;
          final width =
              (constraints.maxWidth - (columns - 1) * AppSpacing.sm) / columns;

          return Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final card in cards)
                SizedBox(
                  width: width,
                  child: Container(
                    padding: const EdgeInsets.all(AppSpacing.sm + 2),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: AppColors.outline),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              card.icon,
                              size: 15,
                              color: AppColors.primaryDark,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                card.label,
                                style: AppTextStyles.caption,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          card.value,
                          style: AppTextStyles.bodyStrong.copyWith(
                            fontSize: 16,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
