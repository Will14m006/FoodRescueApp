import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import '../core/ui/app_feedback.dart';
import '../models/order_model.dart';
import '../models/user_role.dart';
import '../providers/auth_provider.dart';
import '../providers/orders_provider.dart';
import '../widgets/app_dock.dart';
import '../widgets/circle_icon_button.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/order_card.dart';
import '../widgets/order_detail_sheet.dart';
import '../widgets/qris_sheet.dart';
import '../widgets/responsive_body.dart';
import '../core/network/api_exception.dart';

/// P7: Status Pesanan — **hanya pesanan yang masih berjalan** (`pending`).
///
/// Pesanan selesai/batal pindah ke tab Riwayat, supaya dua tab itu punya arti
/// yang jelas dan tidak tumpang tindih.
///
/// Aksi Update (CRUD) memang berada di sini, BUKAN di Riwayat. Riwayat
/// sifatnya read-only (hanya lihat data tersimpan).
class OrderStatusScreen extends ConsumerWidget {
  const OrderStatusScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ordersAsync = ref.watch(ordersProvider);
    final role = ref.watch(currentRoleProvider);
    final isBuyer = role == UserRole.buyer;
    final active = isBuyer
        ? ref.watch(activeOrdersProvider)
        : (ordersAsync.valueOrNull ?? const <Order>[]);

    return Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: const RoleDock(active: DockTab.orders),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const _StatusHeader(),
            Expanded(
              child: ResponsiveBody(
                maxWidth: 720,
                child: ordersAsync.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, stack) => EmptyStateView(
                    emoji: '❌',
                    title: 'Gagal Memuat',
                    message: userFacingError(error),
                    actionLabel: 'Coba Lagi',
                    onAction: () => ref.read(ordersProvider.notifier).refresh(),
                  ),
                  data: (_) {
                    if (active.isEmpty) {
                      return EmptyStateView(
                        emoji: '📦',
                        title: 'Tidak Ada Pesanan Berjalan',
                        message: isBuyer
                            ? 'Pesanan yang masih menunggu akan muncul di sini. '
                                  'Yang sudah selesai ada di tab Riwayat.'
                            : 'Pesanan dari pembeli yang perlu ditindak akan '
                                  'muncul di sini.',
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.xl,
                        AppSpacing.lg + 4,
                        AppSpacing.xl,
                        AppSpacing.xxl + 40,
                      ),
                      itemCount: active.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: AppSpacing.md + 2),
                      itemBuilder: (context, index) {
                        final order = active[index];

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            OrderCard(
                              order: order,
                              onTap: () => showOrderDetailSheet(context, order),
                              actions: isBuyer
                                  ? _BuyerActions(order: order)
                                  : _StaffActions(order: order),
                            ),
                            if (isBuyer) ...[
                              const SizedBox(height: 6),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Text(
                                  order.status.buyerHint,
                                  style: AppTextStyles.caption.copyWith(
                                    color: Color(order.status.colorValue),
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        );
                      },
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
}

class _StatusHeader extends StatelessWidget {
  const _StatusHeader();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.lg + 4,
        AppSpacing.xl,
        AppSpacing.xxl + 4,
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
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Status Pesanan',
            style: AppTextStyles.headline.copyWith(
              color: AppColors.textOnPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs + 2),
          Text(
            'Pantau & kelola pesanan kamu di sini',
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

/// Aksi untuk pembeli.
///
/// - belum lunas: Bayar QRIS / Batalkan
/// - `ready`    : Konfirmasi Terima (masukkan kode dari toko)
/// - lainnya    : Batalkan saja
///
/// Pembeli **tidak** menandai siap — itu hak toko.
class _BuyerActions extends ConsumerWidget {
  final Order order;

  const _BuyerActions({required this.order});

  Future<void> _payNow(BuildContext context, WidgetRef ref) async {
    final paid = await showQrisSheet(
      context,
      order: order,
      onPay: () => ref.read(ordersProvider.notifier).pay(order.id),
    );
    if (paid == true && context.mounted) {
      AppFeedback.success(
        context,
        'Pembayaran berhasil. Menunggu restoran mengonfirmasi pesanan.',
      );
    }
  }

  Future<void> _confirmReceived(BuildContext context, WidgetRef ref) async {
    // Nilai ditangkap lewat onChanged, bukan TextEditingController: controller
    // yang di-dispose tepat setelah dialog ditutup masih dipakai animasi
    // keluar dialog ("used after being disposed") dan merusak tree.
    var typed = '';
    final code = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        title: const Text('Konfirmasi Terima'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Masukkan kode dari restoran untuk menyelesaikan pesanan.',
              style: AppTextStyles.caption,
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              autofocus: true,
              textCapitalization: TextCapitalization.characters,
              onChanged: (value) => typed = value,
              decoration: const InputDecoration(hintText: 'RESCUE-XXXXXXXX'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, typed.trim()),
            child: const Text('Konfirmasi'),
          ),
        ],
      ),
    );
    if (code == null || code.isEmpty || !context.mounted) return;

    try {
      await ref
          .read(ordersProvider.notifier)
          .complete(orderId: order.id, pickupCode: code);
      if (context.mounted) {
        AppFeedback.success(context, 'Pesanan selesai. Selamat menikmati!');
      }
    } on Exception catch (e) {
      if (context.mounted) AppFeedback.error(context, userFacingError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!order.isPaid) {
      return Row(
        children: [
          Expanded(
            child: _ActionButton(
              icon: Icons.qr_code_2_rounded,
              label: 'Bayar QRIS',
              color: AppColors.warning,
              onTap: () => _payNow(context, ref),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: _ActionButton(
              icon: Icons.cancel_outlined,
              label: 'Batalkan',
              color: AppColors.error,
              onTap: () => _cancelOrder(context, ref, order),
              isDestructive: true,
            ),
          ),
        ],
      );
    }

    if (order.status == OrderStatus.ready) {
      return _ActionButton(
        icon: Icons.where_to_vote_rounded,
        label: 'Konfirmasi Terima',
        color: AppColors.primary,
        onTap: () => _confirmReceived(context, ref),
      );
    }

    // Menunggu toko / disiapkan: satu-satunya aksi pembeli adalah membatalkan.
    return _ActionButton(
      icon: Icons.cancel_outlined,
      label: 'Batalkan Pesanan',
      color: AppColors.error,
      onTap: () => _cancelOrder(context, ref, order),
      isDestructive: true,
    );
  }
}

/// Aksi untuk merchant/admin: terima → siapkan → serahkan kode.
class _StaffActions extends ConsumerWidget {
  final Order order;

  const _StaffActions({required this.order});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(ordersProvider.notifier);

    Future<void> run(
      Future<void> Function() action,
      String success,
    ) async {
      try {
        await action();
        if (context.mounted) AppFeedback.success(context, success);
      } on Exception catch (e) {
        if (context.mounted) AppFeedback.error(context, userFacingError(e));
      }
    }

    switch (order.status) {
      case OrderStatus.pending:
        return Row(
          children: [
            Expanded(
              child: _ActionButton(
                icon: Icons.check_circle_outline_rounded,
                label: 'Terima Pesanan',
                color: AppColors.primary,
                onTap: () => run(
                  () => notifier.accept(order.id),
                  'Pesanan diterima. Mulai siapkan ya.',
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _ActionButton(
                icon: Icons.cancel_outlined,
                label: 'Tolak',
                color: AppColors.error,
                onTap: () => _cancelOrder(context, ref, order),
                isDestructive: true,
              ),
            ),
          ],
        );

      case OrderStatus.preparing:
        return Row(
          children: [
            Expanded(
              child: _ActionButton(
                icon: Icons.room_service_rounded,
                label: 'Tandai Siap',
                color: AppColors.primary,
                onTap: () => run(
                  () => notifier.markReady(order.id),
                  'Pesanan ditandai siap. Serahkan kodenya ke pembeli.',
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: _ActionButton(
                icon: Icons.cancel_outlined,
                label: 'Batalkan',
                color: AppColors.error,
                onTap: () => _cancelOrder(context, ref, order),
                isDestructive: true,
              ),
            ),
          ],
        );

      case OrderStatus.ready:
        // Toko menyerahkan kode; pembeli yang mengonfirmasi.
        return _ActionButton(
          icon: Icons.key_rounded,
          label: order.pickupCode == null
              ? 'Menunggu konfirmasi pembeli'
              : 'Kode: ${order.pickupCode}',
          color: AppColors.primary,
          onTap: () => AppFeedback.info(
            context,
            order.pickupCode == null
                ? 'Pembeli mengonfirmasi lewat kodenya sendiri.'
                : 'Sebutkan kode ${order.pickupCode} ke pembeli/driver. '
                    'Mereka yang menekan Konfirmasi Terima.',
          ),
        );

      case OrderStatus.completed:
      case OrderStatus.cancelled:
        return const SizedBox.shrink();
    }
  }
}

/// P8: pembatalan minta konfirmasi + memberi umpan balik.
Future<void> _cancelOrder(
  BuildContext context,
  WidgetRef ref,
  Order order,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      title: const Text('Batalkan Pesanan'),
      content: Text(
        'Pesanan "${order.surplusFoodName}" akan dibatalkan dan tidak bisa '
        'dikembalikan. Lanjutkan?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Tidak'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.error,
            foregroundColor: AppColors.textOnPrimary,
          ),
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

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool isDestructive;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    // P8: tombol Material supaya ada ripple, label semantik, tinggi >= 44px.
    return SizedBox(
      height: 44,
      child: TextButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 16, color: color),
        label: Text(
          label,
          style: AppTextStyles.base.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
        style: TextButton.styleFrom(
          backgroundColor: isDestructive
              ? AppColors.errorLight
              : color.withValues(alpha: 0.08),
          foregroundColor: color,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
        ),
      ),
    );
  }
}
