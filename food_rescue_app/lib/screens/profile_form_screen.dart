import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import '../core/ui/app_feedback.dart';
import '../core/validation/validators.dart';
import '../providers/auth_provider.dart';
import '../providers/profile_provider.dart';
import '../repositories/auth_repository.dart';
import '../widgets/app_text_field.dart';
import '../widgets/circle_icon_button.dart';
import '../widgets/primary_button.dart';
import '../widgets/responsive_body.dart';
import '../core/network/api_exception.dart';

/// Edit profil: **hanya** nama dan email.
///
/// Password tidak bisa diubah di sini (butuh alur reset sendiri) dan role
/// tidak bisa diubah sama sekali dari aplikasi — keduanya sengaja tidak
/// ditawarkan, bukan cuma disembunyikan.
class ProfileFormScreen extends ConsumerStatefulWidget {
  const ProfileFormScreen({super.key});

  @override
  ConsumerState<ProfileFormScreen> createState() => _ProfileFormScreenState();
}

class _ProfileFormScreenState extends ConsumerState<ProfileFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  late final TextEditingController _address;

  @override
  void initState() {
    super.initState();
    final user = ref.read(currentUserProvider);
    _name = TextEditingController(text: user?.name ?? '');
    _email = TextEditingController(text: user?.email ?? '');
    _phone = TextEditingController(text: user?.phone ?? '');
    _address = TextEditingController(text: user?.address ?? '');
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    final current = ref.read(currentUserProvider);
    if (current == null) return;

    await ref
        .read(profileUpdateProvider.notifier)
        .save(
          current: current,
          name: _name.text,
          email: _email.text,
          phone: _phone.text.trim(),
          address: _address.text.trim(),
        );
  }

  @override
  Widget build(BuildContext context) {
    final updateAsync = ref.watch(profileUpdateProvider);
    final isLoading = updateAsync.isLoading;

    ref.listen<AsyncValue<AuthUser?>>(profileUpdateProvider, (previous, next) {
      if (next.hasError) {
        AppFeedback.error(context, userFacingError(next.error!));
        return;
      }
      final user = next.valueOrNull;
      if (user == null) return;

      ref.read(authProvider.notifier).replaceUser(user);
      AppFeedback.success(context, 'Profil berhasil diperbarui.');
      Navigator.pop(context);
    });

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.xl,
                AppSpacing.lg,
              ),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.gradientStart, AppColors.gradientEnd],
                ),
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(24),
                ),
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
                    'Edit Profil',
                    style: AppTextStyles.headline.copyWith(
                      color: AppColors.textOnPrimary,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.xl,
                  AppSpacing.xl,
                  AppSpacing.xxl + MediaQuery.viewInsetsOf(context).bottom,
                ),
                child: ResponsiveBody(
                  maxWidth: 560,
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppTextField(
                          label: 'Nama',
                          hint: 'Nama lengkap',
                          controller: _name,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          validator: (v) =>
                              Validators.minLength(v, label: 'Nama', min: 2),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        AppTextField(
                          label: 'Email',
                          hint: 'nama@email.com',
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.done,
                          validator: Validators.email,
                        ),
                        AppTextField(
                          label: 'Nomor Telepon (opsional)',
                          hint: '081234567890',
                          controller: _phone,
                          keyboardType: TextInputType.phone,
                          textInputAction: TextInputAction.done,
                          validator: Validators.phone,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Nomor telepon dipakai merchant/pembeli untuk '
                          'menghubungi saat pengambilan. Boleh dikosongkan.',
                          style: AppTextStyles.caption,
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        AppTextField(
                          label: 'Alamat (untuk pesanan antar)',
                          hint: 'Jl. Melati 12, Depok',
                          controller: _address,
                          maxLines: 2,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.newline,
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Text(
                          'Dipakai sebagai alamat awal saat memilih '
                          '"Diantar" di checkout. Boleh diubah saat memesan.',
                          style: AppTextStyles.caption,
                        ),
                        const SizedBox(height: AppSpacing.md),
                        Text(
                          'Password dan peran akun tidak bisa diubah dari sini.',
                          style: AppTextStyles.caption,
                        ),
                        const SizedBox(height: AppSpacing.xxl),
                        PrimaryButton(
                          text: isLoading ? 'Menyimpan...' : 'Simpan Perubahan',
                          icon: Icons.save_rounded,
                          isLoading: isLoading,
                          onPressed: isLoading ? null : _save,
                        ),
                      ],
                    ),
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
