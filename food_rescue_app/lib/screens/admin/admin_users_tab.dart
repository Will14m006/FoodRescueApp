import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/ui/app_feedback.dart';
import '../../core/utils/formatters.dart';
import '../../core/validation/validators.dart';
import '../../models/user_role.dart';
import '../../providers/admin_provider.dart';
import '../../repositories/admin_repository.dart';

/// Tab "Pengguna": cari, pisahkan pembeli/merchant, tangguhkan akun, buat
/// merchant baru, dan lihat detail.
class AdminUsersTab extends ConsumerStatefulWidget {
  const AdminUsersTab({super.key});

  @override
  ConsumerState<AdminUsersTab> createState() => _AdminUsersTabState();
}

class _AdminUsersTabState extends ConsumerState<AdminUsersTab> {
  final _searchController = TextEditingController();

  /// Dua tab berisi peran; `null` pada tab ketiga = semua.
  static const _tabs = <UserRole?>[UserRole.buyer, UserRole.merchant, null];
  static const _tabLabels = ['Pembeli', 'Merchant', 'Semua'];

  @override
  void initState() {
    super.initState();
    _searchController.text = ref.read(adminUserSearchProvider);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final usersAsync = ref.watch(adminUsersProvider);
    final tabIndex = ref.watch(adminUserTabProvider).clamp(0, _tabs.length - 1);
    final role = _tabs[tabIndex];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            0,
          ),
          child: TextField(
            controller: _searchController,
            style: AppTextStyles.body,
            decoration: InputDecoration(
              hintText: 'Cari nama atau email...',
              isDense: true,
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              prefixIconConstraints: const BoxConstraints(minWidth: 40),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Hapus pencarian',
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        ref.read(adminUserSearchProvider.notifier).state = '';
                        setState(() {});
                      },
                    ),
            ),
            onChanged: (value) {
              ref.read(adminUserSearchProvider.notifier).state = value;
              setState(() {});
            },
          ),
        ),
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            children: [
              for (var i = 0; i < _tabs.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: AppSpacing.sm),
                  child: Center(
                    child: ChoiceChip(
                      label: Text(_tabLabels[i]),
                      selected: tabIndex == i,
                      showCheckmark: false,
                      onSelected: (_) =>
                          ref.read(adminUserTabProvider.notifier).state = i,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: usersAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stack) => Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Text(
                  userFacingError(error),
                  textAlign: TextAlign.center,
                  style: AppTextStyles.caption.copyWith(color: AppColors.error),
                ),
              ),
            ),
            data: (all) {
              // Filter peran dilakukan di klien supaya pindah tab tidak
              // memicu request baru; daftar admin memang satu kali muat.
              final users = role == null
                  ? all
                  : all.where((u) => u.role == role).toList();

              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  AppSpacing.xxl,
                ),
                itemCount: users.length + 1,
                separatorBuilder: (_, _) =>
                    const SizedBox(height: AppSpacing.sm),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _CreateMerchantCard(canCreate: tabIndex == 1);
                  }
                  return _UserTile(user: users[index - 1]);
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Ajakan membuat merchant. Hanya tampil sebagai kartu penuh pada tab
/// Merchant; di tab lain tetap bisa ditekan lewat tombol — pembuatan akun toko
/// adalah alasan utama admin membuka halaman ini.
class _CreateMerchantCard extends StatelessWidget {
  const _CreateMerchantCard({required this.canCreate});

  final bool canCreate;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.md),
      onTap: () => _showCreateMerchantSheet(context),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: BoxDecoration(
          color: canCreate ? AppColors.primaryLight : AppColors.surfaceVariant,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: Border.all(color: AppColors.outline),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.add_business_rounded,
              color: AppColors.primaryDark,
              size: 20,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Buat akun merchant',
                    style: AppTextStyles.bodyStrong.copyWith(fontSize: 13),
                  ),
                  Text(
                    'Akun + profil toko dibuat sekaligus',
                    style: AppTextStyles.caption,
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textHint,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

class _UserTile extends ConsumerWidget {
  const _UserTile({required this.user});

  final AdminUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) => _UserDetailSheet(user: user),
        ),
        child: ListTile(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
            side: const BorderSide(color: AppColors.outline),
          ),
          leading: CircleAvatar(
            backgroundColor: user.isActive
                ? AppColors.primaryLight
                : AppColors.errorLight,
            child: Text(
              user.name.isEmpty ? '?' : user.name[0].toUpperCase(),
              style: AppTextStyles.bodyStrong.copyWith(
                color: user.isActive ? AppColors.primaryDark : AppColors.error,
                fontSize: 15,
              ),
            ),
          ),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  user.name,
                  style: AppTextStyles.bodyStrong.copyWith(fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (!user.isActive) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.errorLight,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    'NONAKTIF',
                    style: AppTextStyles.base.copyWith(
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      color: AppColors.error,
                    ),
                  ),
                ),
              ],
            ],
          ),
          subtitle: Text(user.email, style: AppTextStyles.caption),
          trailing: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.primaryLight,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(
              user.role.label,
              style: AppTextStyles.caption.copyWith(
                color: AppColors.primaryDark,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Detail user. Angka pesanan & belanja dimuat terpisah supaya sheet terbuka
/// instan; data yang lambat tidak menahan seluruh dialog.
class _UserDetailSheet extends ConsumerWidget {
  const _UserDetailSheet({required this.user});

  final AdminUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(adminUserDetailProvider(user.id));

    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(user.name, style: AppTextStyles.headline),
          const SizedBox(height: 2),
          Text(user.email, style: AppTextStyles.body),
          const SizedBox(height: AppSpacing.md),
          _DetailRow(label: 'Peran', value: user.role.label),
          _DetailRow(label: 'Telepon', value: user.phone ?? 'Belum diisi'),
          _DetailRow(
            label: 'Status',
            value: user.isActive ? 'Aktif' : 'Ditangguhkan',
          ),
          if (user.createdAt != null)
            _DetailRow(
              label: 'Terdaftar',
              value: Formatters.dateTime(user.createdAt!),
            ),
          detailAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: LinearProgressIndicator(minHeight: 2),
            ),
            error: (error, stack) => const SizedBox.shrink(),
            data: (detail) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DetailRow(label: 'Total pesanan', value: '${detail.orders}'),
                _DetailRow(
                  label: 'Total belanja',
                  value: Formatters.rupiah(detail.spent),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              icon: Icon(
                user.isActive
                    ? Icons.block_rounded
                    : Icons.check_circle_outline_rounded,
                size: 18,
              ),
              label: Text(
                user.isActive ? 'Tangguhkan akun' : 'Aktifkan kembali',
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: user.isActive
                    ? AppColors.error
                    : AppColors.primary,
              ),
              onPressed: () async {
                // Aksi dijalankan SEBELUM sheet ditutup: `ref` milik
                // ConsumerWidget sudah tidak boleh dipakai setelah widget
                // dibuang, sehingga toggle diam-diam gagal kalau context
                // di-pop lebih dulu.
                final saved = await _toggleActive(context, ref);
                if (saved && context.mounted) Navigator.pop(context);
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<bool> _toggleActive(BuildContext context, WidgetRef ref) async {
    final makeActive = !user.isActive;

    if (!makeActive) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Tangguhkan Akun'),
          content: Text(
            '${user.name} tidak akan bisa login dan sesinya langsung berakhir. '
            'Pesanan lamanya tetap tersimpan.',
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
              child: const Text('Tangguhkan'),
            ),
          ],
        ),
      );
      if (confirmed != true) return false;
    }

    try {
      await setUserActive(ref, userId: user.id, isActive: makeActive);
      if (context.mounted) {
        AppFeedback.success(
          context,
          makeActive ? 'Akun diaktifkan kembali.' : 'Akun ditangguhkan.',
        );
      }
      return true;
    } catch (e) {
      // `StateError` (ref dipakai setelah widget dibuang) bukan Exception,
      // jadi pakai `catch` luas; pesan tetap disaring userFacingError.
      if (context.mounted) AppFeedback.error(context, userFacingError(e));
      return false;
    }
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: AppTextStyles.caption),
          Text(value, style: AppTextStyles.bodyStrong.copyWith(fontSize: 13)),
        ],
      ),
    );
  }
}

/// Form buat merchant. Validasi di dalam sheet supaya pesan error tampil
/// tepat di bawah field, bukan sebagai snackbar yang lepas dari konteks.
void _showCreateMerchantSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => const _CreateMerchantSheet(),
  );
}

class _CreateMerchantSheet extends ConsumerStatefulWidget {
  const _CreateMerchantSheet();

  @override
  ConsumerState<_CreateMerchantSheet> createState() =>
      _CreateMerchantSheetState();
}

class _CreateMerchantSheetState extends ConsumerState<_CreateMerchantSheet> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _storeName = TextEditingController();
  final _phone = TextEditingController();

  bool _saving = false;
  String? _formError;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _storeName.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _saving = true;
      _formError = null;
    });

    try {
      await createMerchant(
        ref,
        name: _name.text.trim(),
        email: _email.text.trim(),
        password: _password.text,
        storeName: _storeName.text.trim(),
        phone: _phone.text.trim(),
      );
      if (mounted) {
        Navigator.pop(context);
        AppFeedback.success(context, 'Akun merchant dibuat.');
      }
    } on Exception catch (e) {
      if (mounted) setState(() => _formError = userFacingError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: AppSpacing.xl,
        right: AppSpacing.xl,
        top: AppSpacing.xl,
        bottom: MediaQuery.viewInsetsOf(context).bottom + AppSpacing.xl,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Buat Akun Merchant', style: AppTextStyles.headline),
              const SizedBox(height: AppSpacing.md),
              _field(
                controller: _name,
                label: 'Nama pemilik',
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Nama wajib diisi.' : null,
              ),
              _field(
                controller: _storeName,
                label: 'Nama toko',
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Nama toko wajib diisi.' : null,
              ),
              _field(
                controller: _email,
                label: 'Email',
                keyboardType: TextInputType.emailAddress,
                validator: (v) {
                  final value = (v ?? '').trim();
                  if (value.isEmpty) return 'Email wajib diisi.';
                  if (!value.contains('@') || !value.contains('.')) {
                    return 'Format email tidak valid.';
                  }
                  return null;
                },
              ),
              _field(
                controller: _phone,
                label: 'Nomor telepon (opsional)',
                keyboardType: TextInputType.phone,
                validator: Validators.phone,
              ),
              _field(
                controller: _password,
                label: 'Password awal (min. 8 karakter)',
                obscureText: true,
                validator: (v) => (v ?? '').length < 8
                    ? 'Password minimal 8 karakter.'
                    : null,
              ),
              if (_formError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Text(
                    _formError!,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.error,
                    ),
                  ),
                ),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _submit,
                  child: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Buat Merchant'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required String? Function(String?) validator,
    TextInputType? keyboardType,
    bool obscureText = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        obscureText: obscureText,
        validator: validator,
        decoration: InputDecoration(labelText: label),
      ),
    );
  }
}
