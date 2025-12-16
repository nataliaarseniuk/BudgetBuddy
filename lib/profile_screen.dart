import 'package:flutter/material.dart';
import 'app_db.dart';
import 'fx_service.dart';
import 'money.dart';
import 'date_utils.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _loading = true;

  // Profile
  String _name = '';
  String _base = 'CAD';

  // Converter
  final _amountCtrl = TextEditingController(text: '100');
  final List<String> _currencies = const ['CAD', 'USD', 'EUR', 'GBP', 'AUD', 'JPY'];
  String _toCurrency = 'USD';
  String? _convertedText;
  bool _converting = false;

  // Financial summary
  bool _sumLoading = true;
  double _plannedIncome = 0;
  double _sumIncome = 0, _sumExpense = 0, _sumNet = 0;

  static const _cardColor = Color(0xFFDFF5E1);
  static const _cardColorCurrency = Color(0xFFFFF9C4);


  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final p = await AppDb.instance.getProfile();
    _name = (p?['name'] as String?) ?? '';
    _base = (p?['base_currency'] as String?) ?? 'CAD';
    if (!_currencies.contains(_base) && _toCurrency == _base) {
      _toCurrency = 'USD';
    }
    await _loadSummary();
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadSummary() async {
    setState(() => _sumLoading = true);
    final db = AppDb.instance;
    final fx = FxService(db: db);

    final now = DateTime.now();
    final from = DateTime(now.year, now.month, 1).millisecondsSinceEpoch;
    final to   = DateTime(now.year, now.month + 1, 0, 23, 59, 59, 999).millisecondsSinceEpoch;

    //  Get all transactions for this month
    final rows = await db.listTxnsBetween(from, to);

    // Load all categories once and map by id
    final catRows = await db.listCategories();
    final catsById = {
      for (final c in catRows) c['id'] as int: c,
    };

    double incActual = 0, expActual = 0;

    // Loop txns, using in-memory categories
    for (final r in rows) {
      final amt = (r['amount'] as num).toDouble();
      final cur = r['currency'] as String;
      final catId = r['category_id'] as int;

      final cat = catsById[catId];
      if (cat == null) {
        // Category might have been deleted
        continue;
      }

      final typ = cat['type'] as String;
      final conv = await fx.convert(amt, cur, _base);
      if (typ == 'income') {
        incActual += conv;
      } else {
        expActual += conv;
      }
    }

    _sumIncome  = incActual;
    _sumExpense = expActual;
    _sumNet     = incActual - expActual;

    // 4) Planned income from DB
    final mm = monthKey(now);
    _plannedIncome = await AppDb.instance.getIncomeForMonth(mm);

    if (mounted) {
      setState(() => _sumLoading = false);
    }
  }



  Future<void> _saveProfile(String name, String base) async {
    await AppDb.instance.updateProfile(
      name: name.trim().isEmpty ? null : name.trim(),
      baseCurrency: base,
    );
    _name = name.trim();
    _base = base;
    if (_toCurrency == _base) {
      _toCurrency = _currencies.firstWhere((c) => c != _base, orElse: () => 'USD');
    }
    await _loadSummary();
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile saved')));
    }
  }

  Future<void> _openEditProfile() async {
    final nameCtrl = TextEditingController(text: _name);
    String tmpBase = _base;

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Profile'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Display name')),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: tmpBase,
              decoration: const InputDecoration(labelText: 'Base currency'),
              items: _currencies.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
              onChanged: (v) => tmpBase = v ?? tmpBase,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await _saveProfile(nameCtrl.text, tmpBase);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _convert() async {
    final raw = _amountCtrl.text.trim();
    final amt = double.tryParse(raw);
    if (amt == null || amt <= 0) {
      setState(() => _convertedText = 'Enter a positive number');
      return;
    }
    if (_toCurrency == _base) {
      setState(() => _convertedText = '$_base $amt = same currency');
      return;
    }
    setState(() {
      _converting = true;
      _convertedText = null;
    });

    try {
      final fx = FxService(db: AppDb.instance);
      final out = await fx.convert(amt, _base, _toCurrency);
      setState(() => _convertedText = '${fmtMoney(amt, currency: _base)} ≈ ${fmtMoney(out, currency: _toCurrency)}');
    } catch (e) {
      setState(() => _convertedText = 'Conversion failed: $e');
    } finally {
      if (mounted) setState(() => _converting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());

    final displayName = _name.trim().isEmpty ? 'Guest User' : _name.trim();

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: IntrinsicHeight(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Text(
                        'Profile',
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // --- User Info Card ---
                    Card(
                      color: _cardColor,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: ListTile(
                        leading: const Icon(Icons.account_circle, size: 40),
                        title: Text(displayName),
                        subtitle: Text('Base currency: $_base'),
                        trailing: IconButton(
                          tooltip: 'Edit',
                          icon: const Icon(Icons.edit),
                          onPressed: _openEditProfile,
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // --- Financial Summary (current month) ---
                    Card(
                      color: _cardColor,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: _sumLoading
                            ? const Center(child: CircularProgressIndicator())
                            : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text("This Month's Overview", style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 4),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(child: _stat('Income', fmtMoney(_plannedIncome, currency: _base), Icons.trending_up)),
                                const SizedBox(width: 8),
                                Expanded(child: _stat('Expenses', fmtMoney(_sumExpense, currency: _base), Icons.trending_down)),
                                const SizedBox(width: 8),
                              ],
                            ),
                            const SizedBox(height: 12),
                            LinearProgressIndicator(
                              value: (_sumIncome <= 0)
                                  ? 0
                                  : ((_sumIncome - _sumExpense) / _sumIncome).clamp(0.0, 1.0) as double,
                              minHeight: 8,
                              backgroundColor: Colors.white.withOpacity(0.6),
                            ),
                            const SizedBox(height: 6),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // --- Currency Exchange ---
                    Card(
                      color: _cardColorCurrency,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Quick Currency Exchange', style: Theme.of(context).textTheme.titleMedium),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _amountCtrl,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    decoration: InputDecoration(
                                      labelText: 'Amount ($_base)',
                                      prefixIcon: const Icon(Icons.calculate_outlined),
                                    ),
                                    onSubmitted: (_) => _convert(),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: DropdownButtonFormField<String>(
                                    value: _toCurrency == _base
                                        ? (_currencies.firstWhere((c) => c != _base, orElse: () => _currencies.first))
                                        : _toCurrency,
                                    items: _currencies
                                        .where((c) => c != _base)
                                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                                        .toList(),
                                    decoration: const InputDecoration(labelText: 'Convert to'),
                                    onChanged: (v) => setState(() => _toCurrency = v ?? _toCurrency),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 44,
                              child: FilledButton.icon(
                                onPressed: _converting ? null : _convert,
                                icon: const Icon(Icons.swap_horiz),
                                label: Text(_converting ? 'Converting…' : 'Convert'),
                              ),
                            ),
                            const SizedBox(height: 12),
                            if (_converting)
                              const Center(child: CircularProgressIndicator())
                            else if (_convertedText != null)
                              Text(_convertedText!, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
                          ],
                        ),
                      ),
                    ),

                    const Spacer(),

                    // --- About App ---
                    const Divider(),
                    Card(
                      color: _cardColor,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 1.5,
                      child: const ListTile(
                        leading: Icon(Icons.info_outline),
                        title: Text('Budget Buddy'),
                        subtitle: Text('COMP 3717 Term Project • FX by Frankfurter'),
                        trailing: Text('v1.0.0'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stat(String label, String value, IconData icon) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(icon, size: 18, color: Colors.teal[800]),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: Colors.teal[800], fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 4),
        Text(value, style: Theme.of(context).textTheme.titleLarge),
      ],
    );
  }
}
