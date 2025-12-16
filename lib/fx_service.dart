import 'dart:convert';
import 'package:http/http.dart' as http;
import 'app_db.dart';

// API
class FxService {
  final AppDb db;
  final http.Client client;
  FxService({required this.db, http.Client? client}) : client = client ?? http.Client();

  Future<double> rate(String from, String to) async {
    if (from == to) return 1.0;
    final recent = await db.getRecentRate(from, to, const Duration(hours: 24));
    if (recent != null) return (recent['rate'] as num).toDouble();

    final uri = Uri.parse('https://api.frankfurter.app/latest?from=$from&to=$to');
    final res = await client.get(uri);
    if (res.statusCode == 200) {
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      final r = (j['rates'] as Map<String, dynamic>)[to] as num;
      final rate = r.toDouble();
      await db.upsertRate(from, to, rate);
      return rate;
    }
    final any = await db.getAnyRate(from, to);
    if (any != null) return (any['rate'] as num).toDouble();
    throw Exception('FX rate unavailable');
  }

  Future<double> convert(double amount, String from, String to) async {
    return amount * await rate(from, to);
  }
}
