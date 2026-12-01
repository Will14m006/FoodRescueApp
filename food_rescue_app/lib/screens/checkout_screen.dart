import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import '../core/ui/app_feedback.dart';
import '../core/utils/formatters.dart';
import '../models/order_model.dart';
import '../providers/auth_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/catalog_provider.dart';
import '../providers/checkout_provider.dart';
import '../providers/location_provider.dart';
import '../providers/orders_provider.dart';
import '../repositories/order_repository.dart' show OrderEstimate;
import '../widgets/app_dock.dart';
import '../widgets/circle_icon_button.dart';
import '../widgets/primary_button.dart';
import '../widgets/qris_sheet.dart';

/// Halaman checkout gaya GoFood: detail pesanan, alamat toko, pickup/delivery,
/// catatan, promo dari server, lalu bayar QRIS.
///
/// Semua angka (subtotal, ongkir, potongan, total) berasal dari
/// `POST /orders/estimate` â€” layar ini tidak pernah menghitung total sendiri.
class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  late final TextEditingController _address;
  late final TextEditingController _note;

  @override
  void initState() {
    super.initState();
    final form = ref.read(checkoutStateProvider);
    _address = TextEditingController(
      text: form.address ?? ref.read(currentUserProvider)?.address ?? '',
    );
    _note = TextEditingController(text: form.note ?? '');
  }

  @override
  void dispose() {
    _address.dispose();
    _note.dispose();
    super.dispose();
  }

  void _update(CheckoutState Function(CheckoutState) change) {
    final notifier = ref.read(checkoutStateProvider.notifier);
    notifier.state = change(notifier.state);
  }

  Future<void> _useCurrentLocation() async {
    await ref.read(locationProvider.notifier).request();
    final result = ref.read(locationProvider).valueOrNull;
    if (!mounted) return;

    if (result == null) return;
    if (!result.hasPosition) {
      AppFeedback.error(context, result.errorMessage ?? 'Lokasi tidak tersedia.');
      return;
    }

    final pos = result.position!;
    // Reverse geocoding butuh layanan peta + jaringan; demo cukup menandai
    // bahwa titik GPS sudah terdeteksi, lalu pembeli melengkapi detail alamat.
    final detected =
        '${_address.text.trim()}\n(Titik GPS: ${pos.latitude.toStringAsFixed(5)}, '
        '${pos.longitude.toStringAsFixed(5)})'
            .trim();
    _address.text = detected;
    _update((s) => s.copyWith(address: detected));
    AppFeedback.success(context, 'Lokasi terdeteksi. Cek alamatnya lagi.');
  }

  Future<void> _submit(OrderEstimate estimate) async {
    if (_isDelivery() && _address.text.trim().length < 8) {
      AppFeedback.error(context, 'Alamat pengantaran wajib diisi.');
      return;
    }

    _update(
      (s) => s.copyWith(
        address: _address.text.trim().isEmpty ? null : _address.text.trim(),
        note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      ),
    );

    await ref.read(checkoutProvider.notifier).submit();
    final result = ref.read(checkoutProvider);
    if (!mounted) return;

    final order = result.valueOrNull;
    if (order == null) {
      AppFeedback.error(
        context,
        result.error?.toString() ?? 'Gagal membuat pesanan.',
      );
      return;
    }

    ref.invalidate(ordersProvider);
    ref.invalidate(catalogProvider);
    await _payQris(order);
  }

  bool _isDelivery() =>
      ref.read(checkoutStateProvider).fulfillment == Fulfillment.delivery;

  Future<void> _payQris(Order order) async {
    final paid = await showQrisSheet(context, order: order);
    if (!mounted) return;

    if (paid == true) {
      AppFeedback.success(context, 'Pembayaran berhasil (simulasi QRIS).');
    }
    ref.read(cartProvider.notifier).clear();
    ref.read(checkoutStateProvider.notifier).state = const CheckoutState();
    ref.read(checkoutProvider.notifier).reset();
    Navigator.pushReplacementNamed(context, '/order-status');
  }

  @override
  Widget build(BuildContext context) {
    final lines = ref.watch(cartProvider);
    final form = ref.watch(checkoutStateProvider);
    final estimateAsync = ref.watch(checkoutEstimateProvider);
    final submitting = ref.watch(checkoutProvider).isLoading;

    if (lines.isEmpty) {
      return const Scaffold(
        body: Center(child: Text('Keranjang kosong.')),
      );
    }

    final isDelivery = form.fulfillment == Fulfillment.delivery;
    final canDeliver = lines.first.food.deliveryFee > 0;

    return Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: const RoleDock(active: DockTab.cart),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const _CheckoutHeader(),
            Expanded(
              child: estimateAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stack) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Text(
                      '$error',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.body.copyWith(color: AppColors.error),
                    ),
                  ),
                ),
                data: (estimate) => ListView(
                  padding: EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    AppSpacing.lg,
                    AppSpacing.xl,
                    AppSpacing.xxl + 40 + MediaQuery.viewInsetsOf(context).bottom,
                  ),
                  children: [
                    _StoreCard(estimate: estimate),
                    const SizedBox(height: AppSpacing.lg),

                    _SectionCard(
                      title: 'Detail pesanan',
                      child: Column(
                        children: [
                          for (final line in lines)
                            _LineRow(
                              name: line.food.name,
                              quantity: line.quantity,
                              total: line.lineTotal,
                            ),
                          const Divider(height: AppSpacing.xl),
                          _PriceRow(
                            label: 'Subtotal',
                            value: Formatters.rupiah(estimate.subtotal),
                          ),
                          if (estimate.discount > 0)
                            _PriceRow(
                              label: 'Potongan promo',
                              value: '- ${Formatters.rupiah(estimate.discount)}',
                              color: AppColors.primary,
                            ),
                          if (estimate.deliveryFee > 0)
                            _PriceRow(
                              label: 'Ongkir',
                              value: Formatters.rupiah(estimate.deliveryFee),
                            ),
                          const Divider(height: AppSpacing.xl),
                          _PriceRow(
                            label: 'Total bayar',
                            value: Formatters.rupiah(estimate.totalPrice),
                            bold: true,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    _SectionCard(
                      title: 'Metode pengambilan',
                      child: Column(
                        children: [
                          _FulfillmentTile(
                            icon: Icons.storefront_rounded,
                            title: 'Ambil di toko',
                            subtitle: estimate.merchantAddress == null
                                ? 'Tanpa ongkir'
                                : 'Tanpa ongkir â€¢ ${estimate.merchantAddress}',
                            selected: !isDelivery,
                            onTap: () => _update(
                              (s) => s.copyWith(fulfillment: Fulfillment.pickup),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _FulfillmentTile(
                            icon: Icons.delivery_dining_rounded,
                            title: 'Diantar',
                            subtitle: canDeliver
                                ? 'Ongkir ${Formatters.rupiah(lines.first.food.deliveryFee)}'
                                : 'Toko ini belum menyediakan layanan antar',
                            selected: isDelivery,
                            enabled: canDeliver,
                            onTap: () => _update(
                              (s) =>
                                  s.copyWith(fulfillment: Fulfillment.delivery),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isDelivery) ...[
                      const SizedBox(height: AppSpacing.lg),
                      _SectionCard(
                        title: 'Alamat pengantaran',
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            TextField(
                              controller: _address,
                              minLines: 2,
                              maxLines: 4,
                              textCapitalization: TextCapitalization.sentences,
                              decoration: const InputDecoration(
                                hintText:
                                    'Nama jalan, nomor rumah, patokan...',
                              ),
                              onChanged: (value) => _update(
                                (s) => s.copyWith(address: value.trim()),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            TextButton.icon(
                              onPressed: _useCurrentLocation,
                              icon: const Icon(Icons.my_location_rounded, size: 18),
                              label: const Text('Gunakan lokasi saat ini'),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.lg),

                    _SectionCard(
                      title: 'Catatan untuk toko',
                      child: TextField(
                        controller: _note,
                        maxLines: 3,
                        maxLength: 300,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          hintText: 'Mis. tanpa sambal, ambil jam 8 malam',
                        ),
                        onChanged: (value) => _update(
                          (s) => s.copyWith(note: value.trim()),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),

                    _SectionCard(
                      title: 'Promo',
                      child: Column(
                        children: [
                          _PromoTile(
                            title: 'Tanpa promo',
                            subtitle: 'Bayar harga normal',
                            selected: form.promoId == null,
                            enabled: true,
                            onTap: () => _update((s) => s.copyWith(promoId: null)),
                          ),
                          for (final promo in estimate.promos) ...[
                            const SizedBox(height: AppSpacing.sm),
                            _PromoTile(
                              title: promo.title,
                              subtitle: promo.reason ?? promo.description,
                              selected: form.promoId == promo.id,
                              enabled: promo.eligible,
                              onTap: () =>
                                  _update((s) => s.copyWith(promoId: promo.id)),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.xl),

                    PrimaryButton(
                      text: 'Pesan & Bayar QRIS',
                      icon: Icons.qr_code_2_rounded,
                      isLoading: submitting,
                      onPressed: submitting ? null : () => _submit(estimate),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Pembayaran QRIS di aplikasi ini adalah simulasi untuk '
                      'demo: setelah pesanan dibuat, tombol "Saya sudah bayar" '
                      'menandai pesanan lunas di server.',
                      style: AppTextStyles.caption.copyWith(fontSize: 11),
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

class _CheckoutHeader extends StatelessWidget {
  const _CheckoutHeader();

  @override
  Widget build(BuildContext context) {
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
          CircleIconButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Kembali',
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(width: AppSpacing.md),
          Text(
            'Checkout',
            style: AppTextStyles.headline.copyWith(
              color: AppColors.textOnPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _StoreCard extends StatelessWidget {
  const _StoreCard({required this.estimate});

  final OrderEstimate estimate;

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
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: AppColors.primaryLight,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const Icon(
              Icons.storefront_rounded,
              size: 20,
              color: AppColors.primaryDark,
            ),
          ),
          const SizedBox(width: AppSpacing.sm + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  estimate.merchantName,
                  style: AppTextStyles.bodyStrong.copyWith(fontSize: 14),
                ),
                if (estimate.merchantAddress != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    estimate.merchantAddress!,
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

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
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
          Text(title, style: AppTextStyles.bodyStrong.copyWith(fontSize: 14)),
          const SizedBox(height: AppSpacing.md),
          child,
        ],
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({
    required this.name,
    required this.quantity,
    required this.total,
  });

  final String name;
  final int quantity;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              '$quantityÃ— $name',
              style: AppTextStyles.body.copyWith(fontSize: 13),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            Formatters.rupiah(total),
            style: AppTextStyles.bodyStrong.copyWith(fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _PriceRow extends StatelessWidget {
  const _PriceRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.color,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: bold
                ? AppTextStyles.bodyStrong.copyWith(fontSize: 14)
                : AppTextStyles.body.copyWith(fontSize: 13),
          ),
          Text(
            value,
            style: bold
                ? AppTextStyles.bodyStrong.copyWith(
                    fontSize: 15,
                    color: color ?? AppColors.primaryDark,
                    fontWeight: FontWeight.w900,
                  )
                : AppTextStyles.bodyStrong.copyWith(
                    fontSize: 13,
                    color: color ?? AppColors.textPrimary,
                  ),
          ),
        ],
      ),
    );
  }
}

class _FulfillmentTile extends StatelessWidget {
  const _FulfillmentTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.enabled = true,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = !enabled
        ? AppColors.textHint
        : (selected ? AppColors.primaryDark : AppColors.textPrimary);

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.outline,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: AppSpacing.sm + 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.bodyStrong.copyWith(
                      fontSize: 13,
                      color: color,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: AppTextStyles.caption.copyWith(fontSize: 11),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 18,
              color: selected ? AppColors.primary : AppColors.textHint,
            ),
          ],
        ),
      ),
    );
  }
}

class _PromoTile extends StatelessWidget {
  const _PromoTile({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: selected ? AppColors.primarySoft : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.outline,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.local_offer_rounded,
              size: 18,
              color: enabled ? AppColors.accentDark : AppColors.textHint,
            ),
            const SizedBox(width: AppSpacing.sm + 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.bodyStrong.copyWith(
                      fontSize: 13,
                      color: enabled ? AppColors.textPrimary : AppColors.textHint,
                    ),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      style: AppTextStyles.caption.copyWith(
                        fontSize: 11,
                        color: enabled ? AppColors.textSecondary : AppColors.textHint,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 18,
              color: selected ? AppColors.primary : AppColors.textHint,
            ),
          ],
        ),
      ),
    );
  }
}
