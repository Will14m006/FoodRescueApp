import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/media/food_photo_picker.dart';
import '../core/network/api_exception.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import '../core/ui/app_feedback.dart';
import '../core/utils/formatters.dart';
import '../models/order_model.dart';
import '../models/surplus_food_model.dart';
import '../providers/auth_provider.dart';
import '../providers/date_range_provider.dart';
import '../providers/merchant_provider.dart';
import '../providers/orders_provider.dart';
import '../repositories/merchant_repository.dart';
import '../routes/app_routes.dart';
import '../widgets/circle_icon_button.dart';
import '../widgets/app_dock.dart';
import '../widgets/date_range_bar.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/food_image.dart';
import '../widgets/responsive_body.dart';

/// Dashboard merchant: toko, stok, dan pesanan yang harus diverifikasi.
class MerchantDashboardScreen extends ConsumerWidget {
  const MerchantDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final profileAsync = ref.watch(merchantProfileProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: const RoleDock(active: DockTab.home),
      body: SafeArea(
        child: Column(
          children: [
            _Header(
              storeName: profileAsync.valueOrNull?.storeName,
              name: user?.name,
            ),
            Expanded(
              child: ResponsiveBody(
                maxWidth: 900,
                child: profileAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, stack) => EmptyStateView(
                    emoji: '⚠️',
                    title: 'Gagal memuat toko',
                    message: userFacingError(error),
                    actionLabel: 'Coba Lagi',
                    onAction: () => ref.invalidate(merchantProfileProvider),
                  ),
                  data: (profile) {
                    if (profile == null) {
                      // Form bisa lebih tinggi dari layar saat keyboard aktif.
                      // Tanpa scroll, area alamat/ongkir tidak terjangkau.
                      return SingleChildScrollView(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
                        child: _SetupStoreForm(
                          onSaved: () =>
                              ref.invalidate(merchantProfileProvider),
                        ),
                      );
                    }
                    return _MerchantBody(profile: profile);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.storeName, required this.name});

  final String? storeName;
  final String? name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          Row(
            children: [
              const Icon(
                Icons.storefront_rounded,
                color: AppColors.textOnPrimary,
                size: 22,
              ),
              const SizedBox(width: AppSpacing.sm),
              // Expanded + ellipsis: layar sempit / font sistem besar tidak
              // boleh mendorong ikon kanan keluar layar (RenderFlex overflow).
              Expanded(
                child: Text(
                  'Dashboard Merchant',
                  style: AppTextStyles.bodyStrong.copyWith(
                    color: AppColors.textOnPrimary,
                    fontSize: 15,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              CircleIconButton(
                icon: Icons.receipt_long_rounded,
                tooltip: 'Pesanan Masuk',
                onPressed: () =>
                    Navigator.pushNamed(context, AppRoutes.orderStatus),
              ),
              const SizedBox(width: AppSpacing.sm),
              CircleIconButton(
                icon: Icons.person_rounded,
                tooltip: 'Profil',
                onPressed: () =>
                    Navigator.pushNamed(context, AppRoutes.profile),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md + 4),
          Text(
            storeName ?? 'Lengkapi profil toko',
            // Ukuran headline, bukan display: nama toko panjang tidak boleh
            // mendorong header menjadi setengah layar.
            style: AppTextStyles.headline.copyWith(
              color: AppColors.textOnPrimary,
              height: 1.3,
            ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: AppSpacing.sm + 2),
          Row(
            children: [
              const Icon(
                Icons.badge_outlined,
                color: AppColors.textOnPrimary,
                size: 14,
              ),
              const SizedBox(width: 4),
              Text(
                'Masuk sebagai ${name ?? 'Merchant'}',
                style: AppTextStyles.body.copyWith(
                  color: AppColors.textOnPrimary.withValues(alpha: 0.9),
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MerchantBody extends ConsumerWidget {
  const _MerchantBody({required this.profile});

  final MerchantProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(merchantStatsProvider);
    final ordersAsync = ref.watch(ordersProvider);
    final foodsAsync = ref.watch(merchantFoodsProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(merchantStatsProvider);
        await ref.read(ordersProvider.notifier).refresh();
        await ref.read(merchantFoodsProvider.notifier).refresh();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          AppSpacing.lg,
          AppSpacing.xl,
          AppSpacing.xxl + 40,
        ),
        children: [
          DateRangeBar(
            selection: ref.watch(merchantRangeProvider),
            onChanged: (value) =>
                ref.read(merchantRangeProvider.notifier).state = value,
          ),
          statsAsync.when(
            loading: () => const SizedBox(
              height: 90,
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, stack) => _ErrorCard(message: userFacingError(error)),
            data: (stats) => _StatsGrid(stats: stats),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              const Icon(
                Icons.place_outlined,
                size: 15,
                color: AppColors.textHint,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '${profile.address ?? 'Alamat toko belum diisi'}  •  '
                  'Ongkir ${profile.deliveryFee == 0 ? 'belum aktif' : Formatters.rupiah(profile.deliveryFee)}',
                  style: AppTextStyles.caption.copyWith(fontSize: 11.5),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (sheetContext) => Padding(
                    padding: EdgeInsets.only(
                      bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
                    ),
                    child: SingleChildScrollView(
                      child: _SetupStoreForm(
                        onSaved: () {
                          Navigator.pop(sheetContext);
                          ref.invalidate(merchantProfileProvider);
                        },
                      ),
                    ),
                  ),
                ),
                child: const Text('Edit'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          _SectionTitle(
            title: 'Pesanan masuk',
            subtitle:
                'Terima pesanan, tandai siap, lalu berikan kode ke pembeli.',
          ),
          const SizedBox(height: AppSpacing.md),
          ordersAsync.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, stack) => _ErrorCard(message: userFacingError(error)),
            data: (orders) {
              final pending = orders.where((o) => o.status.isActive).toList();
              if (pending.isEmpty) {
                return const _Hint('Tidak ada pesanan yang perlu ditindak.');
              }
              return Column(
                children: [
                  for (final order in pending) ...[
                    _PendingOrderCard(order: order),
                    const SizedBox(height: AppSpacing.sm + 2),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              Expanded(
                child: _SectionTitle(title: 'Stok makanan', subtitle: null),
              ),
              TextButton.icon(
                onPressed: () => _showAddFoodSheet(context, ref),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Tambah'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          foodsAsync.when(
            loading: () => const LinearProgressIndicator(),
            error: (error, stack) => _ErrorCard(message: userFacingError(error)),
            data: (foods) {
              if (foods.isEmpty) {
                return const _Hint(
                  'Belum ada makanan. Tambahkan makanan surplus pertama.',
                );
              }
              return Column(
                children: [
                  for (final food in foods) ...[
                    _FoodRow(food: food),
                    const SizedBox(height: AppSpacing.sm + 2),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({required this.stats});

  final MerchantStats stats;

  @override
  Widget build(BuildContext context) {
    final cards = [
      (
        label: 'Pesanan',
        value: '${stats.totalOrders}',
        icon: Icons.receipt_long_rounded,
      ),
      (
        label: 'Porsi terjual',
        value: '${stats.portionsSold}',
        icon: Icons.restaurant_rounded,
      ),
      (
        label: 'Pendapatan',
        value: Formatters.rupiah(stats.revenue),
        icon: Icons.payments_rounded,
      ),
      (
        label: 'Sisa porsi',
        value: '${stats.remainingQuota}',
        icon: Icons.inventory_2_rounded,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 640 ? 4 : 2;
        final width =
            (constraints.maxWidth - (columns - 1) * AppSpacing.sm) / columns;

        return Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final card in cards)
              SizedBox(
                width: width,
                child: _StatTile(
                  icon: card.icon,
                  label: card.label,
                  value: card.value,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 16, color: AppColors.primaryDark),
          ),
          const SizedBox(height: AppSpacing.xs + 2),
          Text(
            value,
            style: AppTextStyles.bodyStrong.copyWith(fontSize: 16),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(label, style: AppTextStyles.caption),
        ],
      ),
    );
  }
}

class _PendingOrderCard extends ConsumerWidget {
  const _PendingOrderCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md + 2),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  order.surplusFoodName,
                  style: AppTextStyles.bodyStrong.copyWith(fontSize: 15),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                Formatters.rupiah(order.totalPrice),
                style: AppTextStyles.bodyStrong.copyWith(
                  color: AppColors.primary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${order.buyerName} · ${order.quantity} porsi',
            style: AppTextStyles.caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            order.status.buyerHint,
            style: AppTextStyles.caption.copyWith(
              color: Color(order.status.colorValue),
              fontSize: 11.5,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (order.status == OrderStatus.ready && order.pickupCode != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Text(
                'Kode untuk pembeli: ${order.pickupCode}',
                textAlign: TextAlign.center,
                style: AppTextStyles.bodyStrong.copyWith(
                  color: AppColors.primaryDark,
                  fontSize: 13,
                ),
              ),
            ),
          if (order.status == OrderStatus.ready && order.pickupCode != null)
            const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              if (order.status == OrderStatus.pending)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _accept(context, ref, order),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Terima pesanan'),
                  ),
                ),
              if (order.status == OrderStatus.preparing)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _markReady(context, ref, order),
                    icon: const Icon(Icons.room_service_rounded, size: 18),
                    label: const Text('Tandai siap'),
                  ),
                ),
              if (order.status == OrderStatus.pending ||
                  order.status == OrderStatus.preparing) ...[
                const SizedBox(width: AppSpacing.sm),
                TextButton(
                  onPressed: () => _cancel(context, ref, order),
                  style: TextButton.styleFrom(foregroundColor: AppColors.error),
                  child: const Text('Tolak'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _accept(
    BuildContext context,
    WidgetRef ref,
    Order order,
  ) async {
    try {
      await ref.read(ordersProvider.notifier).accept(order.id);
      if (context.mounted) {
        AppFeedback.success(context, 'Pesanan diterima. Mulai siapkan ya.');
      }
    } on Exception catch (e) {
      if (context.mounted) AppFeedback.error(context, userFacingError(e));
    }
  }

  Future<void> _markReady(
    BuildContext context,
    WidgetRef ref,
    Order order,
  ) async {
    try {
      await ref.read(ordersProvider.notifier).markReady(order.id);
      if (context.mounted) {
        AppFeedback.success(
          context,
          'Pesanan siap. Berikan kode ${order.pickupCode} ke pembeli.',
        );
      }
    } on Exception catch (e) {
      if (context.mounted) AppFeedback.error(context, userFacingError(e));
    }
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref, Order order) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Batalkan Pesanan'),
        content: Text(
          'Batalkan pesanan ${order.buyerName}? Kuota akan dikembalikan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Tidak'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Ya, Batalkan'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    try {
      await ref.read(ordersProvider.notifier).cancel(order.id);
      if (context.mounted) AppFeedback.info(context, 'Pesanan dibatalkan.');
    } on Exception catch (e) {
      if (context.mounted) AppFeedback.error(context, userFacingError(e));
    }
  }
}

class _FoodRow extends ConsumerWidget {
  const _FoodRow({required this.food});

  final SurplusFood food;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
              child: FoodImage(food: food, showEmojiFallback: false),
            ),
          ),
          const SizedBox(width: AppSpacing.sm + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  food.name,
                  style: AppTextStyles.bodyStrong.copyWith(fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${food.formattedDiscountPrice} · sisa ${food.quota}'
                  '${food.isActive ? '' : ' · nonaktif'}',
                  style: AppTextStyles.caption,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _showActions(context, ref),
            child: const Text('Kelola'),
          ),
        ],
      ),
    );
  }

  void _showActions(BuildContext context, WidgetRef ref) {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(
                food.name,
                style: AppTextStyles.bodyStrong.copyWith(fontSize: 15),
                textAlign: TextAlign.center,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(food.imageUrl == null ? 'Tambah foto' : 'Ganti foto'),
              onTap: () {
                Navigator.pop(sheetContext);
                _changePhoto(context, ref);
              },
            ),
            if (food.imageUrl != null)
              ListTile(
                leading: const Icon(Icons.hide_image_outlined),
                title: const Text('Hapus foto'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _removePhoto(context, ref);
                },
              ),
            ListTile(
              leading: const Icon(Icons.inventory_2_outlined),
              title: const Text('Ubah stok'),
              onTap: () {
                Navigator.pop(sheetContext);
                _editQuota(context, ref);
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit detail'),
              onTap: () {
                Navigator.pop(sheetContext);
                _editDetail(context, ref);
              },
            ),
            ListTile(
              leading: Icon(
                food.isActive
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: food.isActive ? AppColors.error : AppColors.primary,
              ),
              title: Text(
                food.isActive ? 'Nonaktifkan' : 'Aktifkan kembali',
                style: TextStyle(
                  color: food.isActive ? AppColors.error : AppColors.primary,
                ),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                _toggleActive(context, ref);
              },
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }

  Future<void> _changePhoto(BuildContext context, WidgetRef ref) async {
    final picked = await showPhotoSourceSheet(context);
    if (picked == null) return;

    // Batas server 2 MB. Ditahan di klien supaya tidak membuang bandwidth
    // hanya untuk ditolak 413.
    if (picked.bytes.length > 2 * 1024 * 1024) {
      if (context.mounted) {
        AppFeedback.error(context, 'Foto terlalu besar (maksimal 2 MB).');
      }
      return;
    }

    try {
      await ref
          .read(merchantFoodsProvider.notifier)
          .uploadPhoto(
            foodId: food.id,
            bytes: picked.bytes,
            contentType: picked.contentType,
          );
      if (context.mounted) AppFeedback.success(context, 'Foto diperbarui.');
    } on Exception catch (e) {
      if (context.mounted) AppFeedback.error(context, userFacingError(e));
    }
  }

  Future<void> _removePhoto(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(merchantFoodsProvider.notifier).removePhoto(food.id);
      if (context.mounted) {
        AppFeedback.info(context, 'Foto dihapus, memakai gambar bawaan.');
      }
    } on Exception catch (e) {
      if (context.mounted) AppFeedback.error(context, userFacingError(e));
    }
  }

  Future<void> _toggleActive(BuildContext context, WidgetRef ref) async {
    final makeActive = !food.isActive;

    if (!makeActive) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Nonaktifkan Makanan'),
          content: Text(
            '"${food.name}" akan hilang dari katalog pembeli. '
            'Pesanan yang sudah masuk tetap tersimpan.',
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
              child: const Text('Nonaktifkan'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    try {
      await ref
          .read(merchantFoodsProvider.notifier)
          .updateFood(foodId: food.id, isActive: makeActive);
      if (context.mounted) {
        AppFeedback.success(
          context,
          makeActive ? 'Makanan diaktifkan kembali.' : 'Makanan dinonaktifkan.',
        );
      }
    } on Exception catch (e) {
      if (context.mounted) AppFeedback.error(context, userFacingError(e));
    }
  }

  Future<void> _editDetail(BuildContext context, WidgetRef ref) async {
    // Controller hidup di dalam _EditFoodSheet (State) dan di-dispose setelah
    // sheet selesai animasi tutup. Controller milik pemanggil yang di-dispose
    // terlalu cepat memicu "used after being disposed" → `_dependents.isEmpty`.
    final edit = await showModalBottomSheet<_FoodEdit>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => _EditFoodSheet(food: food),
    );

    if (edit == null || !context.mounted) return;

    try {
      await ref
          .read(merchantFoodsProvider.notifier)
          .updateFood(
            foodId: food.id,
            name: edit.name,
            description: edit.description,
            originalPrice: edit.originalPrice,
            discountPrice: edit.discountPrice,
            pickupWindow: edit.pickupWindow,
          );
      if (context.mounted) AppFeedback.success(context, 'Makanan diperbarui.');
    } on Exception catch (e) {
      if (context.mounted) AppFeedback.error(context, userFacingError(e));
    }
  }

  Future<void> _editQuota(BuildContext context, WidgetRef ref) async {
    // Nilai baca ditangkap lewat onChanged. Controller yang di-dispose tepat
    // setelah dialog ditutup masih dipakai animasi keluar → "used after being
    // disposed" lalu assert `_dependents.isEmpty` (layar merah).
    var typed = '${food.quota}';
    final value = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Stok ${food.name}'),
        content: TextField(
          autofocus: true,
          keyboardType: TextInputType.number,
          onChanged: (v) => typed = v,
          decoration: InputDecoration(
            labelText: 'Sisa porsi',
            hintText: '${food.quota}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(
              dialogContext,
              int.tryParse(typed.trim()),
            ),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    if (value == null || value < 0 || !context.mounted) return;

    try {
      await ref
          .read(merchantFoodsProvider.notifier)
          .updateQuota(food.id, value);
      if (context.mounted) AppFeedback.success(context, 'Stok diperbarui.');
    } on Exception catch (e) {
      if (context.mounted) AppFeedback.error(context, userFacingError(e));
    }
  }
}

/// Hasil formulir edit makanan.
class _FoodEdit {
  const _FoodEdit({
    required this.name,
    required this.description,
    required this.originalPrice,
    required this.discountPrice,
    required this.pickupWindow,
  });

  final String name;
  final String description;
  final int originalPrice;
  final int discountPrice;
  final String pickupWindow;
}

/// Formulir edit makanan. Controller milik widget ini, jadi aman di-dispose
/// saat sheet (termasuk animasi tutupnya) sudah benar-benar selesai.
class _EditFoodSheet extends StatefulWidget {
  const _EditFoodSheet({required this.food});

  final SurplusFood food;

  @override
  State<_EditFoodSheet> createState() => _EditFoodSheetState();
}

class _EditFoodSheetState extends State<_EditFoodSheet> {
  late final _name = TextEditingController(text: widget.food.name);
  late final _description = TextEditingController(
    text: widget.food.description,
  );
  late final _original = TextEditingController(
    text: '${widget.food.originalPrice}',
  );
  late final _discount = TextEditingController(
    text: '${widget.food.discountPrice}',
  );
  late final _window = TextEditingController(text: widget.food.pickupWindow);

  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _original.dispose();
    _discount.dispose();
    _window.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    final original = int.tryParse(_original.text.trim());
    final discount = int.tryParse(_discount.text.trim());
    final window = _window.text.trim();

    final String? error;
    if (name.length < 2) {
      error = 'Nama makanan minimal 2 karakter.';
    } else if (original == null || original <= 0) {
      error = 'Harga asli harus angka lebih dari 0.';
    } else if (discount == null || discount <= 0) {
      error = 'Harga diskon harus angka lebih dari 0.';
    } else if (discount > original) {
      error = 'Harga diskon tidak boleh lebih besar dari harga asli.';
    } else if (window.isEmpty) {
      error = 'Jam ambil tidak boleh kosong.';
    } else {
      error = null;
    }

    if (error != null) {
      setState(() => _error = error);
      return;
    }

    Navigator.pop(
      context,
      _FoodEdit(
        name: name,
        description: _description.text.trim(),
        originalPrice: original!,
        discountPrice: discount!,
        pickupWindow: window,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Edit makanan', style: AppTextStyles.headline),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nama makanan'),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _description,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Deskripsi'),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _original,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Harga asli'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: TextField(
                    controller: _discount,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Harga diskon',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _window,
              decoration: const InputDecoration(labelText: 'Jam ambil'),
            ),
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                _error!,
                style: AppTextStyles.caption.copyWith(color: AppColors.error),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _save,
                child: const Text('Simpan Perubahan'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppTextStyles.bodyStrong.copyWith(fontSize: 16)),
        if (subtitle != null) Text(subtitle!, style: AppTextStyles.caption),
      ],
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.outline),
      ),
      child: Text(message, style: AppTextStyles.caption),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: AppColors.errorLight,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Text(
        message,
        style: AppTextStyles.caption.copyWith(color: AppColors.error),
      ),
    );
  }
}

/// Merchant baru wajib membuat profil toko dulu sebelum bisa menambah makanan.
class _SetupStoreForm extends ConsumerStatefulWidget {
  const _SetupStoreForm({required this.onSaved});

  final VoidCallback onSaved;

  @override
  ConsumerState<_SetupStoreForm> createState() => _SetupStoreFormState();
}

class _SetupStoreFormState extends ConsumerState<_SetupStoreForm> {
  final _controller = TextEditingController();
  final _addressController = TextEditingController();
  final _feeController = TextEditingController(text: '0');

  @override
  void initState() {
    super.initState();
    final profile = ref.read(merchantProfileProvider).valueOrNull;
    if (profile != null) {
      _controller.text = profile.storeName;
      _addressController.text = profile.address ?? '';
      _feeController.text = '${profile.deliveryFee}';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _addressController.dispose();
    _feeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(merchantProfileProvider);

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Profil toko', style: AppTextStyles.headline),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Nama, alamat, dan ongkir tampil di checkout pembeli.',
            style: AppTextStyles.body,
          ),
          const SizedBox(height: AppSpacing.xl),
          TextField(
            controller: _controller,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Nama toko',
              hintText: 'Warung Bu Siti',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _addressController,
            minLines: 2,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Alamat toko',
              hintText: 'Jl. Melati 12, Depok',
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: _feeController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Ongkir tetap (Rp)',
              hintText: '0',
              helperText: 'Isi 0 kalau toko tidak melayani pengantaran.',
            ),
          ),
          if (state.hasError) ...[
            const SizedBox(height: AppSpacing.md),
            Text(
              userFacingError(state.error!),
              style: AppTextStyles.caption.copyWith(color: AppColors.error),
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          ElevatedButton(
            onPressed: state.isLoading
                ? null
                : () async {
                    final name = _controller.text.trim();
                    if (name.length < 2) {
                      AppFeedback.error(
                        context,
                        'Nama toko minimal 2 karakter.',
                      );
                      return;
                    }
                    final fee = int.tryParse(_feeController.text.trim()) ?? 0;
                    if (fee < 0) {
                      AppFeedback.error(context, 'Ongkir tidak boleh negatif.');
                      return;
                    }
                    await ref
                        .read(merchantProfileProvider.notifier)
                        .saveProfile(
                          name,
                          address: _addressController.text.trim().isEmpty
                              ? null
                              : _addressController.text.trim(),
                          deliveryFee: fee,
                        );
                    if (!context.mounted) return;
                    if (ref.read(merchantProfileProvider).hasError) return;
                    AppFeedback.success(context, 'Profil toko disimpan.');
                    widget.onSaved();
                  },
            child: Text(state.isLoading ? 'Menyimpan...' : 'Simpan'),
          ),
        ],
      ),
    );
  }
}

Future<void> _showAddFoodSheet(BuildContext context, WidgetRef ref) async {
  // Controller hidup di dalam _AddFoodSheet (State) dan di-dispose setelah
  // sheet selesai animasi tutup. Controller milik pemanggil yang di-dispose
  // terlalu cepat memicu "used after being disposed" → `_dependents.isEmpty`.
  final result = await showModalBottomSheet<_FoodCreate>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => const _AddFoodSheet(),
  );

  if (result == null || !context.mounted) return;

  try {
    final created = await ref
        .read(merchantFoodsProvider.notifier)
        .create(
          name: result.name,
          description: result.description,
          originalPrice: result.originalPrice,
          discountPrice: result.discountPrice,
          quota: result.quota,
          pickupWindow: result.pickupWindow,
        );

    // Foto diunggah setelah makanan punya id. Gagal unggah tidak membatalkan
    // makanan yang sudah dibuat — pesan error saja, makanan tetap ada tanpa
    // foto (bisa ditambahkan lewat menu Kelola).
    if (result.photo != null && created != null) {
      try {
        await ref
            .read(merchantFoodsProvider.notifier)
            .uploadPhoto(
              foodId: created.id,
              bytes: result.photo!.bytes,
              contentType: result.photo!.contentType,
            );
      } on Exception catch (e) {
        if (context.mounted) {
          AppFeedback.error(context, 'Makanan dibuat, tapi foto gagal: $e');
        }
        return;
      }
    }

    if (context.mounted) {
      AppFeedback.success(context, 'Makanan ditambahkan.');
      ref.invalidate(merchantStatsProvider);
    }
  } on Exception catch (e) {
    if (context.mounted) AppFeedback.error(context, userFacingError(e));
  }
}

/// Isi formulir tambah makanan.
class _FoodCreate {
  const _FoodCreate({
    required this.name,
    required this.description,
    required this.originalPrice,
    required this.discountPrice,
    required this.quota,
    required this.pickupWindow,
    this.photo,
  });

  final String name;
  final String description;
  final int originalPrice;
  final int discountPrice;
  final int quota;
  final String pickupWindow;
  final PickedPhoto? photo;
}

/// Formulir tambah makanan. Controller milik widget ini.
class _AddFoodSheet extends StatefulWidget {
  const _AddFoodSheet();

  @override
  State<_AddFoodSheet> createState() => _AddFoodSheetState();
}

class _AddFoodSheetState extends State<_AddFoodSheet> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  final _original = TextEditingController(text: '25000');
  final _discount = TextEditingController(text: '10000');
  final _quota = TextEditingController(text: '5');
  final _window = TextEditingController(text: '19:00 - 21:00');

  // Foto dipilih dulu, diunggah SETELAH makanan berhasil dibuat — server
  // membutuhkan id makanan, dan makanan yang gagal dibuat tidak boleh
  // meninggalkan file yatim.
  PickedPhoto? _picked;

  String? _formError;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _original.dispose();
    _discount.dispose();
    _quota.dispose();
    _window.dispose();
    super.dispose();
  }

  void _save() {
    // Validasi di sini, bukan setelah sheet ditutup: pesan error harus
    // terlihat di samping field yang salah.
    final o = int.tryParse(_original.text.trim());
    final d = int.tryParse(_discount.text.trim());
    final q = int.tryParse(_quota.text.trim());
    final String? error;
    if (_name.text.trim().length < 2) {
      error = 'Nama makanan minimal 2 karakter.';
    } else if (o == null || o <= 0) {
      error = 'Harga asli harus angka lebih dari 0.';
    } else if (d == null || d <= 0) {
      error = 'Harga diskon harus angka lebih dari 0.';
    } else if (d > o) {
      error =
          'Harga diskon tidak boleh lebih besar dari harga asli '
          '(Rp ${Formatters.rupiah(o)}).';
    } else if (q == null || q < 1) {
      error = 'Kuota minimal 1 porsi.';
    } else {
      error = null;
    }

    if (error != null) {
      setState(() => _formError = error);
      return;
    }

    Navigator.pop(
      context,
      _FoodCreate(
        name: _name.text.trim(),
        description: _description.text.trim(),
        originalPrice: o!,
        discountPrice: d!,
        quota: q!,
        pickupWindow: _window.text.trim().isEmpty
            ? '19:00 - 21:00'
            : _window.text.trim(),
        photo: _picked,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Tambah makanan', style: AppTextStyles.headline),
            const SizedBox(height: AppSpacing.lg),
            // Pratinjau foto
            InkWell(
              onTap: () async {
                final result = await showPhotoSourceSheet(context);
                if (result != null) setState(() => _picked = result);
              },
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: Container(
                height: 130,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: AppColors.outline),
                ),
                clipBehavior: Clip.antiAlias,
                child: _picked == null
                    ? const Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_a_photo_outlined,
                            color: AppColors.primary,
                            size: 26,
                          ),
                          SizedBox(height: 6),
                          Text(
                            'Tambah foto menu (opsional)',
                            style: TextStyle(fontSize: 12),
                          ),
                        ],
                      )
                    : Image.memory(
                        Uint8List.fromList(_picked!.bytes),
                        fit: BoxFit.cover,
                        width: double.infinity,
                      ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nama makanan'),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _description,
              decoration: const InputDecoration(labelText: 'Deskripsi'),
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _original,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Harga asli'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: TextField(
                    controller: _discount,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Harga diskon',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _quota,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Kuota'),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _window,
                    decoration: const InputDecoration(labelText: 'Jam ambil'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xl),
            if (_formError != null) ...[
              Text(
                _formError!,
                style: AppTextStyles.caption.copyWith(color: AppColors.error),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            ElevatedButton(onPressed: _save, child: const Text('Simpan')),
          ],
        ),
      ),
    );
  }
}

