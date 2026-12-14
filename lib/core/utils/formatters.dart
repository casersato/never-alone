/// Форматирование чисел, дат и русских окончаний.
library;

const _nbsp = ' ';

const List<String> _monthsNom = [
  'Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь',
  'Июль', 'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь',
];

const List<String> _monthsGen = [
  'января', 'февраля', 'марта', 'апреля', 'мая', 'июня',
  'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря',
];

/// 12500 → «12 500»
String formatNumber(num value) {
  final negative = value < 0;
  final digits = value.abs().round().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(_nbsp);
    buf.write(digits[i]);
  }
  return negative ? '−$buf' : buf.toString();
}

/// Склонение: 1 очко, 2 очка, 5 очков.
String plural(int n, String one, String few, String many) {
  final a = n.abs();
  if (a % 100 >= 11 && a % 100 <= 14) return many;
  if (a % 10 == 1) return one;
  if (a % 10 >= 2 && a % 10 <= 4) return few;
  return many;
}

String pointsWord(int n) => plural(n, 'очко', 'очка', 'очков');

/// «12 500 очков»
String formatPoints(int n) => '${formatNumber(n)} ${pointsWord(n)}';

/// «+1 500» / «−300»
String formatSigned(int n) => n > 0 ? '+${formatNumber(n)}' : formatNumber(n);

String _two(int v) => v.toString().padLeft(2, '0');

/// 14.12.2026
String formatDate(DateTime? d) => d == null ? '—' : '${_two(d.day)}.${_two(d.month)}.${d.year}';

/// 14.12
String formatDateShort(DateTime? d) => d == null ? '—' : '${_two(d.day)}.${_two(d.month)}';

/// 14.12.2026 18:05
String formatDateTime(DateTime? d) => d == null ? '—' : '${formatDate(d)} ${_two(d.hour)}:${_two(d.minute)}';

/// 14 декабря 2026
String formatDateLong(DateTime? d) => d == null ? '—' : '${d.day} ${_monthsGen[d.month - 1]} ${d.year}';

/// 2026-12-14
String toIsoDate(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

String monthTitle(DateTime d) => '${_monthsNom[d.month - 1]} ${d.year}';

String weekTitle(DateTime start) {
  final end = start.add(const Duration(days: 6));
  return '${formatDateShort(start)} – ${formatDate(end)}';
}

/// Сколько времени прошло: «5 мин назад», «вчера», «12.12.2026».
String formatAgo(DateTime? d, {DateTime? now}) {
  if (d == null) return '—';
  final n = now ?? DateTime.now();
  final diff = n.difference(d);
  if (diff.inMinutes < 1) return 'только что';
  if (diff.inMinutes < 60) return '${diff.inMinutes} мин назад';
  if (diff.inHours < 24 && n.day == d.day) return '${diff.inHours} ${plural(diff.inHours, 'час', 'часа', 'часов')} назад';
  final yesterday = DateTime(n.year, n.month, n.day).subtract(const Duration(days: 1));
  if (d.year == yesterday.year && d.month == yesterday.month && d.day == yesterday.day) {
    return 'вчера в ${_two(d.hour)}:${_two(d.minute)}';
  }
  return formatDateTime(d);
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// Понедельник недели, в которую входит дата.
DateTime weekStartOf(DateTime d) {
  final day = dateOnly(d);
  return day.subtract(Duration(days: day.weekday - DateTime.monday));
}

DateTime monthStartOf(DateTime d) => DateTime(d.year, d.month, 1);

DateTime monthEndOf(DateTime d) => DateTime(d.year, d.month + 1, 0);

DateTime addMonths(DateTime d, int months) => DateTime(d.year, d.month + months, 1);

/// «Игровой ID» — только цифры.
String normalizeGameId(String raw) {
  var s = raw.replaceAll(RegExp(r'\s'), '');
  if (RegExp(r'^\d+\.0+$').hasMatch(s)) s = s.substring(0, s.indexOf('.'));
  return s;
}

bool isValidGameId(String id) => RegExp(r'^\d{5,15}$').hasMatch(id);
