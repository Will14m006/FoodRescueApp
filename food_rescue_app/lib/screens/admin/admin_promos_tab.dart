import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/ui/app_feedback.dart';
import '../../providers/promo_provider.dart';
import '../../widgets/empty_state_view.dart';
import '../../core/network/api_exception.dart';

/// Tab "Voucher": admin membuat aturan voucher, menyalakan/mematikannya.
///
/// Semua aturan disimpan sebagai kolom dan dinilai server saat checkout;
/// layar ini hanya mengisi formulir, tidak pernah menghitung diskon.
class AdminPromosTab extends ConsumerWidget {
  const AdminPromosTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final promosAsync = ref.watch(adminPromosProvider);

    return promosAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => EmptyStateView(
        emoji: '❌',
        title: 'Gagal Memuat Voucher',
        message: userFacingError(error),
        actionLabel: 'Coba Lagi',
        onAction: () => ref.invalidate(adminPromosProvider),
      ),
      data: (promos) => ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.md,
          AppSpacing.xxl,
        ),
        children: [
          OutlinedButton.icon(
            onPressed: () => _showPromoForm(context, ref),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Buat voucher baru'),
          ),
          const SizedBox(height: AppSpacing.md),
          if (promos.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: AppSpacing.xxl),
              child: EmptyStateView(
                emoji: '🏷️',
                title: 'Belum Ada Voucher',
                message: 'Voucher yang kamu buat akan muncul di sini dan otomatis '
                    'ditawarkan ke pembeli yang memenuhi syarat.',
              ),
            ),
          for (final promo in promos) ...[
            _PromoCard(promo: promo),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ),
    );
  }
}

class _PromoCard extends ConsumerWidget {
  const _PromoCard({required this.promo});

  final PromoModel promo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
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
              Expanded(
                child: Text(
                  promo.title,
                  style: AppTextStyles.bodyStrong.copyWith(fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Switch.adaptive(
                value: promo.isActive,
                onChanged: (value) async {
                  try {
                    await setPromoActive(ref, promoId: promo.id, isActive: value);
                  } on Exception catch (e) {
                    if (context.mounted) AppFeedback.error(context, userFacingError(e));
                  }
                },
              ),
            ],
          ),
          Text(promo.summary, style: AppTextStyles.caption),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              _Rule(label: promo.schedule),
              if (promo.firstOrderOnly) const _Rule(label: 'Pesanan pertama'),
              if (promo.newAccountDays > 0)
                _Rule(label: 'Akun ≤ ${promo.newAccountDays} hari'),
              if (promo.maxUsesPerUser > 0)
                _Rule(label: 'Maks ${promo.maxUsesPerUser}×/akun'),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => _showPromoForm(context, ref, promo: promo),
              child: const Text('Ubah'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        label,
        style: AppTextStyles.base.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: AppColors.primaryDark,
        ),
      ),
    );
  }
}

void _showPromoForm(
  BuildContext context,
  WidgetRef ref, {
  PromoModel? promo,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _PromoFormSheet(promo: promo),
  );
}

class _PromoFormSheet extends ConsumerStatefulWidget {
  const _PromoFormSheet({this.promo});

  final PromoModel? promo;

  @override
  ConsumerState<_PromoFormSheet> createState() => _PromoFormSheetState();
}

class _PromoFormSheetState extends ConsumerState<_PromoFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _value;
  late final TextEditingController _maxDiscount;
  late final TextEditingController _minSpend;
  late final TextEditingController _newAccountDays;
  late final TextEditingController _maxUses;

  String _type = 'percent';
  String _appliesTo = 'none';
  bool _firstOrderOnly = false;
  bool _isActive = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final promo = widget.promo;
    _title = TextEditingController(text: promo?.title ?? '');
    _description = TextEditingController(text: promo?.description ?? '');
    _value = TextEditingController(text: '${promo?.value ?? 20}');
    _maxDiscount = TextEditingController(text: '${promo?.maxDiscount ?? 0}');
    _minSpend = TextEditingController(text: '${promo?.minSpend ?? 0}');
    _newAccountDays =
        TextEditingController(text: '${promo?.newAccountDays ?? 0}');
    _maxUses = TextEditingController(text: '${promo?.maxUsesPerUser ?? 0}');
    _type = promo?.type ?? 'percent';
    _appliesTo = promo?.appliesTo ?? 'none';
    _firstOrderOnly = promo?.firstOrderOnly ?? false;
    _isActive = promo?.isActive ?? true;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _value.dispose();
    _maxDiscount.dispose();
    _minSpend.dispose();
    _newAccountDays.dispose();
    _maxUses.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final input = PromoInput(
        title: _title.text.trim(),
        description: _description.text.trim(),
        type: _type,
        value: int.tryParse(_value.text.trim()) ?? 0,
        maxDiscount: int.tryParse(_maxDiscount.text.trim()) ?? 0,
        minSpend: int.tryParse(_minSpend.text.trim()) ?? 0,
        appliesTo: _appliesTo,
        isActive: _isActive,
        firstOrderOnly: _firstOrderOnly,
        newAccountDays: int.tryParse(_newAccountDays.text.trim()) ?? 0,
        maxUsesPerUser: int.tryParse(_maxUses.text.trim()) ?? 0,
      );
      await savePromo(ref, input: input, promoId: widget.promo?.id);
      if (!mounted) return;
      Navigator.pop(context);
      AppFeedback.success(context, 'Voucher disimpan.');
    } on Exception catch (e) {
      if (mounted) setState(() => _error = userFacingError(e));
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
              Text(
                widget.promo == null ? 'Buat Voucher' : 'Ubah Voucher',
                style: AppTextStyles.headline,
              ),
              const SizedBox(height: AppSpacing.md),
              _field(_title, 'Nama voucher', required: true),
              _field(_description, 'Deskripsi singkat (syarat & ketentuan)'),
              DropdownButtonFormField<String>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Jenis voucher'),
                items: const [
                  DropdownMenuItem(value: 'percent', child: Text('Persen (%)')),
                  DropdownMenuItem(value: 'nominal', child: Text('Potongan Rp')),
                  DropdownMenuItem(
                    value: 'freeDelivery',
                    child: Text('Gratis ongkir'),
                  ),
                ],
                onChanged: (value) => setState(() => _type = value ?? 'percent'),
              ),
              const SizedBox(height: AppSpacing.md),
              _field(
                _value,
                _type == 'percent'
                    ? 'Besar diskon (%)'
                    : _type == 'nominal'
                    ? 'Potongan (Rp)'
                    : 'Isi 1 (tidak dipakai)',
                keyboardType: TextInputType.number,
                required: _type != 'freeDelivery',
              ),
              _field(
                _maxDiscount,
                'Maksimal potongan (Rp, 0 = tanpa batas)',
                keyboardType: TextInputType.number,
              ),
              _field(
                _minSpend,
                'Minimal belanja (Rp, 0 = tanpa syarat)',
                keyboardType: TextInputType.number,
              ),
              DropdownButtonFormField<String>(
                initialValue: _appliesTo,
                decoration: const InputDecoration(
                  labelText: 'Berlaku untuk',
                ),
                items: const [
                  DropdownMenuItem(value: 'none', child: Text('Semua pesanan')),
                  DropdownMenuItem(value: 'delivery', child: Text('Antar saja')),
                  DropdownMenuItem(
                    value: 'pickup',
                    child: Text('Ambil di toko saja'),
                  ),
                ],
                onChanged: (value) =>
                    setState(() => _appliesTo = value ?? 'none'),
              ),
              const SizedBox(height: AppSpacing.md),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Hanya pesanan pertama'),
                subtitle: const Text('Akun yang belum pernah menyelesaikan pesanan'),
                value: _firstOrderOnly,
                onChanged: (value) => setState(() => _firstOrderOnly = value),
              ),
              _field(
                _newAccountDays,
                'Khusus akun baru (hari, 0 = semua akun)',
                keyboardType: TextInputType.number,
              ),
              _field(
                _maxUses,
                'Batas pemakaian per akun (0 = tanpa batas)',
                keyboardType: TextInputType.number,
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Aktif'),
                subtitle: const Text('Voucher nonaktif tidak ditawarkan ke pembeli'),
                value: _isActive,
                onChanged: (value) => setState(() => _isActive = value),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.sm),
                  child: Text(
                    _error!,
                    style: AppTextStyles.caption.copyWith(color: AppColors.error),
                  ),
                ),
              const SizedBox(height: AppSpacing.md),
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
                      : const Text('Simpan Voucher'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    TextInputType? keyboardType,
    bool required = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        validator: required
            ? (v) => (v ?? '').trim().isEmpty ? 'Wajib diisi.' : null
            : null,
        decoration: InputDecoration(labelText: label),
      ),
    );
  }
}
