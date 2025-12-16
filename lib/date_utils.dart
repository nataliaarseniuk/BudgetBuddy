import 'package:intl/intl.dart';

String monthKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

String formatMonthYear(DateTime date) {
  return DateFormat('MMMM yyyy').format(date);
}
