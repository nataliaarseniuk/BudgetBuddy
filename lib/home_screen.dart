import 'package:flutter/material.dart';
import 'app_db.dart';
import 'fx_service.dart';
import 'money.dart';
import 'date_utils.dart';
import 'color_hex.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  DateTime _month = DateTime.now();
  bool _loading = true;

  String _base = 'CAD';
  String? _displayName;
  double _income = 0, _expense = 0, _net = 0;

  // budgets summary
  late List<_BudgetItem> _budgetItems;

  // planned income
  double _plannedIncome = 0;

  static const _cardColor = Color(0xFFDFF5E1);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);

    final db = AppDb.instance;

    // Load profile
    final prof = await db.getProfile();
    final base = (prof?['base_currency'] as String?) ?? 'CAD';
    final displayName = (prof?['name'] as String?);

    // KPI for current month (actuals)
    final from =
        DateTime(_month.year, _month.month, 1).millisecondsSinceEpoch;
    final to = DateTime(_month.year, _month.month + 1, 0, 23, 59, 59, 999)
        .millisecondsSinceEpoch;
    final rows = await db.listTxnsBetween(from, to);

    // Load all categories once and build a map: id -> row
    final catRows = await db.listCategories(); // income + expense
    final catsById = {
      for (final c in catRows) c['id'] as int: c,
    };

    double income = 0, expense = 0;
    final fx = FxService(db: db);

    // Track how much was spent per category this month (for budgets)
    final Map<int, double> spentByCat = {}; // category_id -> spent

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

      final conv = await fx.convert(amt, cur, base);
      if (typ == 'income') {
        income += conv;
      } else {
        expense += conv;
        spentByCat[catId] = (spentByCat[catId] ?? 0) + conv;
      }
    }

    // Budgets
    final mm = monthKey(_month);
    final budgets = await db.budgetsForMonth(mm);
    final budgetItems = budgets.map((b) {
      final limit = (b['limit_amount'] as num).toDouble();
      final catId = b['category_id'] as int;
      final used = spentByCat[catId] ?? 0.0;
      final pct = limit > 0 ? (used / limit).clamp(0.0, 1.0) : 0.0;

      return _BudgetItem(
        name: b['name'] as String,
        colorHex: b['color_hex'] as String,
        limit: limit,
        used: used,
        pct: pct,
      );
    }).toList();

    // Planned income for this month
    final plannedIncome = await db.getIncomeForMonth(mm);

    if (!mounted) return;

    setState(() {
      _base = base;
      _displayName = displayName;
      _income = income;
      _expense = expense;
      _net = income - expense;
      _budgetItems = budgetItems;
      _plannedIncome = plannedIncome;
      _loading = false;
    });
  }


  @override
  Widget build(BuildContext context) {
    final greeting = _displayName == null || _displayName!.trim().isEmpty
        ? 'Welcome to Budget Buddy!'
        : 'Welcome Back, ${_displayName!.trim()}!';

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(greeting, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),

          // Month selector
          Row(
            children: [
              IconButton(
                onPressed: () {
                  setState(() =>
                  _month = DateTime(_month.year, _month.month - 1, 1));
                  _load();
                },
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Center(
                  child: Text(
                    formatMonthYear(_month),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
              IconButton(
                onPressed: () {
                  setState(() =>
                  _month = DateTime(_month.year, _month.month + 1, 1));
                  _load();
                },
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const SizedBox(height: 8),

          if (_loading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            // KPIs
            Row(
              children: [
                // planned income
                Expanded(
                  child: _kpi(
                    context,
                    'Income',
                    fmtMoney(_plannedIncome, currency: _base),
                  ),
                ),
                const SizedBox(width: 12),
                // actual expenses
                Expanded(
                  child: _kpi(
                    context,
                    'Expenses',
                    fmtMoney(_expense, currency: _base),
                  ),
                ),
                const SizedBox(width: 12),
              ],
            ),

            const SizedBox(height: 16),

            // Planned Income card
            Card(
              color: _cardColor,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Text(
                        'Planned income for ${formatMonthYear(_month)}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Edit',
                        icon: const Icon(Icons.edit),
                        onPressed: () async {
                          final updated =
                          await showModalBottomSheet<bool>(
                            context: context,
                            isScrollControlled: true,
                            builder: (_) => _IncomeEditor(
                              month: _month,
                              current: _plannedIncome,
                              base: _base,
                            ),
                          );
                          if (updated == true) _load();
                        },
                      ),
                    ]),
                    const SizedBox(height: 6),
                    Text('Income: ${fmtMoney(_plannedIncome, currency: _base)}'),
                    const SizedBox(height: 8),
                    // progress: actual income vs planned income
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: _plannedIncome > 0
                            ? (_income / _plannedIncome).clamp(0.0, 1.0)
                            : 0.0,
                        minHeight: 8,
                        backgroundColor: Colors.white.withOpacity(0.6),
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Budgets
            Row(
              children: [
                Text(
                  'Budgets for ${formatMonthYear(_month)}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () async {
                    await showModalBottomSheet(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => _BudgetEditor(month: _month),
                    );
                    _load();
                  },
                  icon: const Icon(Icons.edit),
                  label: const Text('Set budgets'),
                ),
              ],
            ),
            const SizedBox(height: 6),

            if (_budgetItems.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No budgets set yet. Tap “Set budgets” to add limits per category.',
                ),
              )
            else
              ..._budgetItems.map(
                    (b) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 6,
                            backgroundColor: colorFromHex(b.colorHex),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(b.name)),
                          Text(
                            '${fmtMoney(b.used, currency: _base)} / '
                                '${fmtMoney(b.limit, currency: _base)}',
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: b.limit > 0
                              ? (b.used / b.limit).clamp(0.0, 1.0)
                              : 0.0,
                          minHeight: 6,
                          backgroundColor: Colors.grey.withOpacity(0.2),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _kpi(BuildContext c, String label, String value) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(c).textTheme.labelLarge),
          const SizedBox(height: 8),
          Text(value, style: Theme.of(c).textTheme.titleLarge),
        ],
      ),
    ),
  );
}

/// Bottom sheet to edit planned monthly income
class _IncomeEditor extends StatefulWidget {
  final DateTime month;
  final double current;
  final String base;
  const _IncomeEditor({
    required this.month,
    required this.current,
    required this.base,
  });

  @override
  State<_IncomeEditor> createState() => _IncomeEditorState();
}

class _IncomeEditorState extends State<_IncomeEditor> {
  late final TextEditingController _ctl;

  @override
  void initState() {
    super.initState();
    _ctl = TextEditingController(text: widget.current.toStringAsFixed(0));
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final formattedDate = formatMonthYear(widget.month);
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: 16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          Center(
            child: Text(
              'Planned income • $formattedDate',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _ctl,
            keyboardType:
            const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Amount (${widget.base})',
              prefixIcon: const Icon(Icons.savings_outlined),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () async {
              final v = double.tryParse(_ctl.text.trim()) ?? 0.0;
              await AppDb.instance
                  .upsertIncome(monthKey(widget.month), v);
              if (mounted) Navigator.pop(context, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

/// Budget editor
class _BudgetEditor extends StatefulWidget {
  final DateTime month;
  const _BudgetEditor({required this.month});

  @override
  State<_BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<_BudgetEditor> {
  final _ctls = <int, TextEditingController>{};
  bool _loading = true;
  late List<Map<String, Object?>> _cats;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _ctls.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final db = AppDb.instance;
    _cats = await db.listCategories('expense');
    final mm = monthKey(widget.month);
    final bs = await db.budgetsForMonth(mm);
    final byCat = {
      for (final b in bs)
        b['category_id'] as int: (b['limit_amount'] as num).toDouble()
    };
    for (final c in _cats) {
      final id = c['id'] as int;
      _ctls[id] =
          TextEditingController(text: (byCat[id] ?? 0).toStringAsFixed(0));
    }
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const SizedBox(
        height: 240,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final formattedDate = formatMonthYear(widget.month);
    final mm = monthKey(widget.month);
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: 16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          Center(
            child: Text(
              'Budgets for $formattedDate',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          const SizedBox(height: 12),
          ..._cats.map(
                (c) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 6,
                    backgroundColor: colorFromHex(c['color_hex'] as String),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(c['name'] as String)),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 120,
                    child: TextField(
                      controller: _ctls[c['id'] as int],
                      keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                      decoration:
                      const InputDecoration(labelText: 'Limit'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () async {
              final db = AppDb.instance;
              for (final entry in _ctls.entries) {
                final val =
                    double.tryParse(entry.value.text.trim()) ?? 0.0;
                await db.upsertBudget(entry.key, mm, val);
              }
              if (mounted) Navigator.pop(context);
            },
            child: const Text('Save budgets'),
          ),
        ],
      ),
    );
  }
}

class _BudgetItem {
  final String name;
  final String colorHex;
  final double limit;
  final double used;
  final double pct;

  _BudgetItem({
    required this.name,
    required this.colorHex,
    required this.limit,
    required this.used,
    required this.pct,
  });
}
