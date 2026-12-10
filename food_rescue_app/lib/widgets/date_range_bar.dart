import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_spacing.dart';
import '../core/theme/app_text_styles.dart';
import '../providers/date_range_provider.dart';

/// Baris filter periode untuk dashboard admin & toko.
///
/// Satu widget untuk dua peran: pilih cepat (Hari ini / 7 hari / Bulan ini /
/// Bulan lalu) atau rentang bebas lewat pemilih tanggal. Nilai disimpan di
/// provider pemanggil supaya request statistik ikut tersegarkan.
class DateRangeBar extends StatelessWidget {
  const DateRangeBar({
    super.key,
    required this.selection,
    required this.onChanged,
  });

  final DateRangeSelection selection;
  final ValueChanged<DateRangeSelection> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.calendar_month_rounded,
                size: 16,
                color: AppColors.primaryDark,
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  'Periode: ${selection.description}',
                  style: AppTextStyles.caption.copyWith(fontSize: 11.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final period in DatePeriod.values)
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.xs),
                    child: ChoiceChip(
                      label: Text(period.label),
                      selected: selection.period == period,
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      labelStyle: AppTextStyles.caption.copyWith(
                        fontSize: 11.5,
                        fontWeight: selection.period == period
                            ? FontWeight.w800
                            : FontWeight.w500,
                      ),
                      onSelected: (_) => _pick(context, period),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pick(BuildContext context, DatePeriod period) async {
    if (period != DatePeriod.custom) {
      onChanged(DateRangeSelection.of(period));
      return;
    }

    final now = DateTime.now();
    final from = selection.from ?? DateTime(now.year, now.month, 1);
    final to = selection.to ?? now;

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: DateTimeRange(start: from, end: to),
      helpText: 'Pilih rentang tanggal',
      saveText: 'Pakai',
    );
    if (picked == null) return;

    onChanged(
      DateRangeSelection(
        DatePeriod.custom,
        from: DateTime(
          picked.start.year,
          picked.start.month,
          picked.start.day,
        ),
        to: DateTime(
          picked.end.year,
          picked.end.month,
          picked.end.day,
          23,
          59,
          59,
          999,
        ),
      ),
    );
  }
}
