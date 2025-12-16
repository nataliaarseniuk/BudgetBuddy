import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'app_db.dart';
import 'add_edit_tx_sheet.dart';
import 'color_hex.dart';
import 'money.dart';
import 'date_utils.dart';


class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  static Future<bool?> showAddSheet(BuildContext context) {
    return AddEditTxSheet.show(context);
  }

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  DateTime _month = DateTime.now();
  bool _loading = true;
  List<_TxRow> _rows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final db = AppDb.instance;

    // Date range for the selected month
    final from =
        DateTime(_month.year, _month.month, 1).millisecondsSinceEpoch;
    final to = DateTime(_month.year, _month.month + 1, 0, 23, 59, 59, 999)
        .millisecondsSinceEpoch;

    // Transactions for current month
    final raw = await db.listTxnsBetween(from, to);

    // Load all categories once and build a map: id -> row
    final catRows = await db.listCategories(); // income + expense
    final catsById = {
      for (final c in catRows) c['id'] as int: c,
    };

    //  Build view rows
    final List<_TxRow> rows = [];
    for (final r in raw) {
      final catId = r['category_id'] as int;
      final cat = catsById[catId];
      if (cat == null) {
        continue;
      }

      rows.add(
        _TxRow(
          id: r['id'] as int,
          amount: (r['amount'] as num).toDouble(),
          currency: r['currency'] as String,
          dateMs: r['date'] as int,
          categoryName: cat['name'] as String,
          categoryType: cat['type'] as String,
          colorHex: cat['color_hex'] as String,
          note: r['note'] as String?,
        ),
      );
    }

    if (!mounted) return;
    setState(() {
      _rows = rows;
      _loading = false;
    });
  }


  Future<void> _addTxn() async {
    final changed = await AddEditTxSheet.show(context);
    if (changed == true) _load();
  }

  Future<void> _editTxn(_TxRow row) async {
    final changed = await AddEditTxSheet.show(context, txId: row.id);
    if (changed == true) _load();
  }

  Future<void> _deleteTxn(_TxRow row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete transaction'),
        content:
        const Text('Are you sure you want to delete this transaction?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await AppDb.instance.deleteTxn(row.id);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Stack(
        children: [
          Column(
            children: [
              // Month selector
              Padding(
                padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () {
                        setState(() => _month =
                            DateTime(_month.year, _month.month - 1, 1));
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
                        setState(() => _month =
                            DateTime(_month.year, _month.month + 1, 1));
                        _load();
                      },
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _rows.isEmpty
                    ? const Center(
                  child: Text(
                    'No transactions for this month yet.\nTap + to add one.',
                    textAlign: TextAlign.center,
                  ),
                )
                    : ListView.builder(
                  itemCount: _rows.length,
                  itemBuilder: (context, index) {
                    final row = _rows[index];
                    final date = DateTime.fromMillisecondsSinceEpoch(
                        row.dateMs);
                    final dateStr =
                    DateFormat.yMMMd().format(date);
                    final isIncome =
                        row.categoryType == 'income';
                    final amountStr = fmtMoney(
                      row.amount,
                      currency: row.currency,
                    );

                    return Card(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _editTxn(row),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          child: Row(
                            crossAxisAlignment:
                            CrossAxisAlignment.center,
                            children: [
                              CircleAvatar(
                                radius: 14,
                                backgroundColor:
                                colorFromHex(row.colorHex),
                              ),
                              const SizedBox(width: 12),

                              // category + date + note
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                  CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      row.categoryName,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyLarge
                                          ?.copyWith(
                                          fontWeight:
                                          FontWeight.w600),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      dateStr,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                    if (row.note != null &&
                                        row.note!.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        row.note!,
                                        maxLines: 1,
                                        overflow:
                                        TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ],
                                  ],
                                ),
                              ),

                              const SizedBox(width: 8),

                              // amount + edit + delete
                              Column(
                                crossAxisAlignment:
                                CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    amountStr,
                                    style: TextStyle(
                                      color: isIncome
                                          ? Colors.green[700]
                                          : Colors.red[700],
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints:
                                        const BoxConstraints(),
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 20,
                                        ),
                                        onPressed: () =>
                                            _editTxn(row),
                                      ),
                                      const SizedBox(width: 4),
                                      IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints:
                                        const BoxConstraints(),
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 20,
                                        ),
                                        onPressed: () =>
                                            _deleteTxn(row),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),

          // + button
          Positioned(
            bottom: 16,
            right: 16,
            child: SizedBox(
              width: 80,
              height: 80,
              child: FloatingActionButton(
                backgroundColor: const Color(0xFFC8EACE),
                foregroundColor: const Color(0xFF2E7D36),
                onPressed: _addTxn,
                child: const Icon(Icons.add, size: 40),
              ),
            ),
          )

        ],
      ),
    );
  }
}

class _TxRow {
  final int id;
  final double amount;
  final String currency;
  final int dateMs;
  final String categoryName;
  final String categoryType;
  final String colorHex;
  final String? note;

  _TxRow({
    required this.id,
    required this.amount,
    required this.currency,
    required this.dateMs,
    required this.categoryName,
    required this.categoryType,
    required this.colorHex,
    required this.note,
  });
}
