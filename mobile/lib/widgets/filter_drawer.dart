import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

class FilterChipItem {
  final String label;
  final VoidCallback onRemove;

  const FilterChipItem({required this.label, required this.onRemove});
}

class ActiveFilterChipsBar extends StatelessWidget {
  final List<FilterChipItem> chips;
  final VoidCallback onResetAll;

  const ActiveFilterChipsBar({
    super.key,
    required this.chips,
    required this.onResetAll,
  });

  @override
  Widget build(BuildContext context) {
    if (chips.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final chip in chips)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.brand200),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    chip.label,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.brand700,
                    ),
                  ),
                  const SizedBox(width: 4),
                  GestureDetector(
                    onTap: chip.onRemove,
                    child: const Icon(Icons.close,
                        size: 14, color: AppColors.brand600),
                  ),
                ],
              ),
            ),
          TextButton(
            onPressed: onResetAll,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'إعادة تعيين الكل',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.dangerText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class FilterDrawerResult {
  final DateRangeValue dateRange;
  final String? selectedOption;

  const FilterDrawerResult({
    required this.dateRange,
    this.selectedOption,
  });
}

/// Slide-over filter panel matching Django's left-docked .erp-filter-drawer.
Future<FilterDrawerResult?> showFilterDrawer(
  BuildContext context, {
  required DateRangeValue initialDateRange,
  bool showDatePresets = true,
  String? optionGroupTitle,
  Map<String, String>? options,
  String? initialOption,
}) async {
  return showGeneralDialog<FilterDrawerResult>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'إغلاق الفلاتر',
    barrierColor: AppColors.slate900.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (ctx, _, _) {
      return Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Material(
          color: AppColors.surface,
          elevation: 16,
          child: SizedBox(
            width: MediaQuery.of(ctx).size.width.clamp(0, 320).toDouble(),
            height: double.infinity,
            child: _FilterDrawerContent(
              initialDateRange: initialDateRange,
              showDatePresets: showDatePresets,
              optionGroupTitle: optionGroupTitle,
              options: options,
              initialOption: initialOption,
            ),
          ),
        ),
      );
    },
  );
}

class _FilterDrawerContent extends StatefulWidget {
  final DateRangeValue initialDateRange;
  final bool showDatePresets;
  final String? optionGroupTitle;
  final Map<String, String>? options;
  final String? initialOption;

  const _FilterDrawerContent({
    required this.initialDateRange,
    required this.showDatePresets,
    this.optionGroupTitle,
    this.options,
    this.initialOption,
  });

  @override
  State<_FilterDrawerContent> createState() => _FilterDrawerContentState();
}

class _FilterDrawerContentState extends State<_FilterDrawerContent> {
  late DateRangeValue _dateRange;
  String? _selectedOption;

  @override
  void initState() {
    super.initState();
    _dateRange = widget.initialDateRange;
    _selectedOption = widget.initialOption;
  }

  Future<void> _pickDate(bool isFrom) async {
    final now = DateTime.now();
    final initial = DateTime.tryParse(
            (isFrom ? _dateRange.fromDate : _dateRange.toDate) ?? '') ??
        now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      locale: const Locale('ar'),
    );
    if (picked != null) {
      final iso = formatIsoDate(picked);
      setState(() {
        _dateRange = DateRangeValue(
          preset: DatePreset.custom,
          fromDate: isFrom ? iso : (_dateRange.fromDate ?? iso),
          toDate: isFrom ? (_dateRange.toDate ?? iso) : iso,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final presets = [
      DatePreset.today,
      DatePreset.thisWeek,
      DatePreset.thisMonth,
      DatePreset.lastMonth,
      DatePreset.allTime,
      DatePreset.custom,
    ];

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                const Icon(Icons.filter_list,
                    color: AppColors.brand600, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'تصفية النتائج',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.slate900,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: AppColors.slate500),
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (widget.showDatePresets) ...[
                  const Text(
                    'الفترة الزمنية',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.slate700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in presets)
                        ChoiceChip(
                          label: Text(p.labelAr),
                          selected: _dateRange.preset == p,
                          selectedColor: AppColors.brand50,
                          side: BorderSide(
                            color: _dateRange.preset == p
                                ? AppColors.brand500
                                : AppColors.slate200,
                          ),
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _dateRange.preset == p
                                ? AppColors.brand700
                                : AppColors.slate700,
                          ),
                          onSelected: (_) {
                            setState(() {
                              _dateRange = DateRangeValue.fromPreset(p);
                            });
                          },
                        ),
                    ],
                  ),
                  if (_dateRange.preset == DatePreset.custom) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _pickDate(true),
                            child: Text(
                              'من: ${_dateRange.fromDate ?? '-'}',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _pickDate(false),
                            child: Text(
                              'إلى: ${_dateRange.toDate ?? '-'}',
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 18),
                ],
                if (widget.options != null && widget.options!.isNotEmpty) ...[
                  Text(
                    widget.optionGroupTitle ?? 'الحالة',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppColors.slate700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final entry in widget.options!.entries)
                        ChoiceChip(
                          label: Text(entry.value),
                          selected: _selectedOption == entry.key,
                          selectedColor: AppColors.brand50,
                          side: BorderSide(
                            color: _selectedOption == entry.key
                                ? AppColors.brand500
                                : AppColors.slate200,
                          ),
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _selectedOption == entry.key
                                ? AppColors.brand700
                                : AppColors.slate700,
                          ),
                          onSelected: (_) {
                            setState(() {
                              _selectedOption = _selectedOption == entry.key
                                  ? null
                                  : entry.key;
                            });
                          },
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {
                      Navigator.of(context).pop(
                        FilterDrawerResult(
                          dateRange:
                              DateRangeValue.fromPreset(DatePreset.allTime),
                          selectedOption: null,
                        ),
                      );
                    },
                    child: const Text('إعادة تعيين'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).pop(
                        FilterDrawerResult(
                          dateRange: _dateRange,
                          selectedOption: _selectedOption,
                        ),
                      );
                    },
                    child: const Text('تطبيق'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
