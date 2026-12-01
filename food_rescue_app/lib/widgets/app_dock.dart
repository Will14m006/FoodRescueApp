import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_text_styles.dart';
import '../models/order_model.dart';
import '../models/user_role.dart';
import '../providers/auth_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/orders_provider.dart';
import '../routes/app_routes.dart';

/// Satu tab di [AppDock].
class DockItem {
  const DockItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.onTap,
    this.isActive = false,
    this.badge,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final VoidCallback onTap;
  final bool isActive;

  /// Angka kecil di pojok ikon (mis. jumlah pesanan menunggu). Null = tidak
  /// ditampilkan; 0 juga tidak ditampilkan.
  final int? badge;
}

/// Tab dock yang mungkin aktif. Dipakai, bukan indeks angka, supaya jumlah
/// tab per peran boleh berbeda (admin hanya 3) tanpa salah sorot.
enum DockTab { home, cart, orders, history, users, profile }

/// Dock navigasi bawah **sesuai peran**. Satu sumber kebenaran untuk semua
/// layar: daftar tab pembeli/merchant/admin berbeda, tapi bentuknya sama.
///
/// Jumlah pesanan menunggu dipakai sebagai badge di tab Pesanan supaya
/// pengguna tahu ada yang harus ditindak tanpa membuka tab itu.
class RoleDock extends ConsumerWidget {
  const RoleDock({super.key, this.active = DockTab.home});

  /// Tab yang sedang dibuka.
  final DockTab active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final role = user?.role ?? UserRole.buyer;
    final ordersAsync = ref.watch(ordersProvider);
    final pending =
        ordersAsync.valueOrNull
            ?.where((o) => o.status == OrderStatus.pending)
            .length ??
        0;
    final cartCount = ref.watch(cartCountProvider);

    final items = switch (role) {
      UserRole.buyer => [
        _item(
          Icons.storefront_outlined,
          Icons.storefront_rounded,
          'Katalog',
          DockTab.home,
          () => _popTo(context),
        ),
        _item(
          Icons.shopping_cart_outlined,
          Icons.shopping_cart_rounded,
          'Keranjang',
          DockTab.cart,
          () => _push(context, AppRoutes.cart, DockTab.cart),
          badge: cartCount,
        ),
        _item(
          Icons.receipt_long_outlined,
          Icons.receipt_long_rounded,
          'Pesanan',
          DockTab.orders,
          () {
            ref.read(ordersProvider.notifier).refresh();
            _push(context, AppRoutes.orderStatus, DockTab.orders);
          },
          badge: pending,
        ),
        _item(
          Icons.history_rounded,
          Icons.history_rounded,
          'Riwayat',
          DockTab.history,
          () {
            ref.read(ordersProvider.notifier).refresh();
            _push(context, AppRoutes.orders, DockTab.history);
          },
        ),
        _item(
          Icons.person_outline_rounded,
          Icons.person_rounded,
          'Profil',
          DockTab.profile,
          () => _push(context, AppRoutes.profile, DockTab.profile),
        ),
      ],
      UserRole.merchant => [
        _item(
          Icons.dashboard_outlined,
          Icons.dashboard_rounded,
          'Dashboard',
          DockTab.home,
          () => _popTo(context),
        ),
        _item(
          Icons.receipt_long_outlined,
          Icons.receipt_long_rounded,
          'Pesanan',
          DockTab.orders,
          () {
            ref.read(ordersProvider.notifier).refresh();
            _push(context, AppRoutes.orderStatus, DockTab.orders);
          },
          badge: pending,
        ),
        _item(
          Icons.person_outline_rounded,
          Icons.person_rounded,
          'Profil',
          DockTab.profile,
          () => _push(context, AppRoutes.profile, DockTab.profile),
        ),
      ],
      UserRole.admin => [
        _item(
          Icons.dashboard_outlined,
          Icons.dashboard_rounded,
          'Dashboard',
          DockTab.home,
          () => _popTo(context),
        ),
        _item(
          Icons.people_outline_rounded,
          Icons.people_rounded,
          'Pengguna',
          DockTab.users,
          () => _push(context, AppRoutes.adminUsers, DockTab.users),
        ),
        _item(
          Icons.person_outline_rounded,
          Icons.person_rounded,
          'Profil',
          DockTab.profile,
          () => _push(context, AppRoutes.profile, DockTab.profile),
        ),
      ],
    };

    return AppDock(items: items);
  }

  DockItem _item(
    IconData icon,
    IconData activeIcon,
    String label,
    DockTab tab,
    VoidCallback onTap, {
    int? badge,
  }) => DockItem(
    icon: icon,
    activeIcon: activeIcon,
    label: label,
    isActive: tab == active,
    badge: badge,
    onTap: onTap,
  );

  /// Tab "rumah": kembali ke layar yang sudah ada di stack, bukan menumpuk
  /// salinan baru setiap kali dock ditekan.
  void _popTo(BuildContext context) {
    if (active == DockTab.home) return;
    Navigator.popUntil(context, (route) => route.isFirst);
  }

  void _push(BuildContext context, String route, DockTab tab) {
    // Sudah di tab itu: jangan buang lalu muat ulang layar yang sama.
    if (tab == active) return;
    Navigator.popUntil(context, (r) => r.isFirst);
    Navigator.pushNamed(context, route);
  }
}

/// Dock navigasi bawah yang mengambang (rounded, ada jarak dari tepi).
///
/// Mengambang, bukan menempel penuh: latar aplikasi tetap terlihat di sela
/// kiri-kanan sehingga terasa seperti aplikasi modern, bukan bar bawaan.
class AppDock extends StatelessWidget {
  const AppDock({super.key, required this.items});

  final List<DockItem> items;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppColors.outline),
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryDarker.withValues(alpha: 0.10),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (final item in items) Expanded(child: _DockButton(item: item)),
          ],
        ),
      ),
    );
  }
}

class _DockButton extends StatelessWidget {
  const _DockButton({required this.item});

  final DockItem item;

  @override
  Widget build(BuildContext context) {
    final active = item.isActive;

    return Semantics(
      button: true,
      selected: active,
      label: item.label,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: item.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 40,
                    height: 28,
                    decoration: BoxDecoration(
                      color: active
                          ? AppColors.primaryLight
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      active ? item.activeIcon : item.icon,
                      size: 21,
                      color: active
                          ? AppColors.primaryDark
                          : AppColors.textSecondary,
                    ),
                  ),
                  if ((item.badge ?? 0) > 0)
                    Positioned(
                      top: -3,
                      right: 2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        constraints: const BoxConstraints(minWidth: 15),
                        decoration: BoxDecoration(
                          color: AppColors.accent,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '${item.badge}',
                          textAlign: TextAlign.center,
                          style: AppTextStyles.base.copyWith(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textOnPrimary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.caption.copyWith(
                  fontSize: 10.5,
                  fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                  color: active
                      ? AppColors.primaryDark
                      : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
