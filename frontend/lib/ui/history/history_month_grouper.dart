import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/history_model.dart';

/// Satu kelompok riwayat berdasarkan bulan dan tahun.
class HistoryMonthSection {
  final int year;
  final int month;
  final String title;
  final List<HistoryModel> items;

  const HistoryMonthSection({
    required this.year,
    required this.month,
    required this.title,
    required this.items,
  });
}

const List<String> _idMonths = [
  'Januari',
  'Februari',
  'Maret',
  'April',
  'Mei',
  'Juni',
  'Juli',
  'Agustus',
  'September',
  'Oktober',
  'November',
  'Desember',
];

const List<String> _enMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

const List<String> _idShortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

const List<String> _enShortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

const List<String> _idWeekdays = [
  'Sen',
  'Sel',
  'Rab',
  'Kam',
  'Jum',
  'Sab',
  'Min',
];

const List<String> _enWeekdays = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// Mengelompokkan daftar riwayat berdasarkan bulan sambil mempertahankan urutan.
List<HistoryMonthSection> groupHistoryByMonth(
  List<HistoryModel> items, {
  required AppStrings strings,
  DateTime? now,
}) {
  if (items.isEmpty) return const [];
  final reference = (now ?? DateTime.now()).toLocal();
  final sections = <String, List<HistoryModel>>{};
  final keys = <(int year, int month)>[];

  for (final item in items) {
    final dt = item.waktuDateTime.toLocal();
    final key = '${dt.year}-${dt.month}';
    final bucket = sections[key];
    if (bucket == null) {
      sections[key] = [item];
      keys.add((dt.year, dt.month));
    } else {
      bucket.add(item);
    }
  }

  return [
    for (final (year, month) in keys)
      HistoryMonthSection(
        year: year,
        month: month,
        title: formatMonthSectionTitle(
          year: year,
          month: month,
          strings: strings,
          now: reference,
        ),
        items: List.unmodifiable(sections['$year-$month']!),
      ),
  ];
}

/// Menghasilkan label header bulan seperti "Bulan ini" atau "November 2026".
String formatMonthSectionTitle({
  required int year,
  required int month,
  required AppStrings strings,
  DateTime? now,
}) {
  final reference = (now ?? DateTime.now()).toLocal();
  if (year == reference.year && month == reference.month) {
    return strings.thisMonth;
  }
  final monthNames = strings.isIndonesian ? _idMonths : _enMonths;
  final name = month >= 1 && month <= 12 ? monthNames[month - 1] : '$month';
  return '$name $year';
}

/// Menghasilkan timestamp ringkas untuk baris bawah kartu foto.
String formatHistoryCardTime(
  DateTime dateTime, {
  required AppStrings strings,
  DateTime? now,
}) {
  final dt = dateTime.toLocal();
  final reference = (now ?? DateTime.now()).toLocal();
  final dtDay = DateTime(dt.year, dt.month, dt.day);
  final refDay = DateTime(reference.year, reference.month, reference.day);
  final dayDiff = refDay.difference(dtDay).inDays;

  final sep = strings.isIndonesian ? '.' : ':';
  final hour = dt.hour.toString().padLeft(2, '0');
  final minute = dt.minute.toString().padLeft(2, '0');
  final timeText = '$hour$sep$minute';

  if (dayDiff == 0) {
    return strings.todayAt(timeText);
  }
  if (dayDiff == 1) {
    return strings.yesterdayAt(timeText);
  }
  if (dayDiff > 1 && dayDiff <= 6) {
    final weekdays = strings.isIndonesian ? _idWeekdays : _enWeekdays;
    return '${weekdays[dt.weekday - 1]}, $timeText';
  }

  final shortMonths = strings.isIndonesian ? _idShortMonths : _enShortMonths;
  final monthLabel = shortMonths[dt.month - 1];
  return '${dt.day} $monthLabel, $timeText';
}
