import 'package:intl/intl.dart';

final NumberFormat _moneyFormatter = NumberFormat('#,##0.00', 'en_US');
final NumberFormat _qtyFormatter = NumberFormat('#,##0.##', 'en_US');
final DateFormat _isoDateFormatter = DateFormat('yyyy-MM-dd', 'en_US');

String formatMoney(num value) => '${_moneyFormatter.format(value)} ج.م';

String formatNumber(num value) => _moneyFormatter.format(value);

String formatQty(num value) => _qtyFormatter.format(value);

String formatIsoDate(DateTime date) => _isoDateFormatter.format(date);

String todayIso() => formatIsoDate(DateTime.now());

/// Normalizes Arabic text for forgiving client-side search:
/// أ/إ/آ -> ا, ة -> ه, ى -> ي, strips tashkeel, trims and lowercases.
String normalizeArabic(String input) {
  return input
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670]'), '')
      .replaceAll(RegExp(r'[أإآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي');
}

/// Shared date range presets matching Django WEA ERP (Week = Saturday -> Friday).
enum DatePreset {
  today,
  thisWeek,
  thisMonth,
  lastMonth,
  allTime,
  custom,
}

extension DatePresetLabel on DatePreset {
  String get labelAr {
    switch (this) {
      case DatePreset.today:
        return 'اليوم';
      case DatePreset.thisWeek:
        return 'هذا الأسبوع';
      case DatePreset.thisMonth:
        return 'الشهر الحالي';
      case DatePreset.lastMonth:
        return 'الشهر الماضي';
      case DatePreset.allTime:
        return 'الكل';
      case DatePreset.custom:
        return 'فترة مخصصة';
    }
  }
}

class DateRangeValue {
  final DatePreset preset;
  final String? fromDate; // YYYY-MM-DD inclusive
  final String? toDate; // YYYY-MM-DD inclusive

  const DateRangeValue({
    required this.preset,
    this.fromDate,
    this.toDate,
  });

  static DateRangeValue fromPreset(DatePreset preset, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final d = DateTime(today.year, today.month, today.day);
    switch (preset) {
      case DatePreset.today:
        final s = formatIsoDate(d);
        return DateRangeValue(preset: preset, fromDate: s, toDate: s);
      case DatePreset.thisWeek:
        // Week = Saturday (weekday 6) -> Friday (weekday 5)
        final daysSinceSat = (d.weekday % 7 + 1) % 7;
        final sat = d.subtract(Duration(days: daysSinceSat));
        final fri = sat.add(const Duration(days: 6));
        return DateRangeValue(
          preset: preset,
          fromDate: formatIsoDate(sat),
          toDate: formatIsoDate(fri),
        );
      case DatePreset.thisMonth:
        final first = DateTime(d.year, d.month, 1);
        final last = DateTime(d.year, d.month + 1, 0);
        return DateRangeValue(
          preset: preset,
          fromDate: formatIsoDate(first),
          toDate: formatIsoDate(last),
        );
      case DatePreset.lastMonth:
        final first = DateTime(d.year, d.month - 1, 1);
        final last = DateTime(d.year, d.month, 0);
        return DateRangeValue(
          preset: preset,
          fromDate: formatIsoDate(first),
          toDate: formatIsoDate(last),
        );
      case DatePreset.allTime:
        return const DateRangeValue(preset: DatePreset.allTime);
      case DatePreset.custom:
        final s = formatIsoDate(d);
        return DateRangeValue(preset: preset, fromDate: s, toDate: s);
    }
  }

  String get displayLabel {
    if (preset == DatePreset.allTime) return 'كل الوقت';
    if (preset == DatePreset.custom && fromDate != null && toDate != null) {
      return '$fromDate → $toDate';
    }
    return preset.labelAr;
  }
}

double roundMoney(double value) => (value * 100).roundToDouble() / 100;
