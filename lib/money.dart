import 'package:intl/intl.dart';

String fmtMoney(num v, {String currency = 'CAD'}) {
  final f = NumberFormat.currency(locale: 'en_CA', symbol: '$currency ');
  return f.format(v);
}