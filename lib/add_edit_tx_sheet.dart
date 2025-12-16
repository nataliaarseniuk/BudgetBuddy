import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'app_db.dart';
import 'category.dart';
import 'txn.dart';

class AddEditTxSheet extends StatefulWidget {
  final int? txId; // null => add
  const AddEditTxSheet({super.key, this.txId});

  @override
  State<AddEditTxSheet> createState() => _AddEditTxSheetState();

  // Helper
  static Future<bool?> show(BuildContext context, {int? txId}) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => AddEditTxSheet(txId: txId),
    );
  }
}

class _AddEditTxSheetState extends State<AddEditTxSheet> {
  final _formKey = GlobalKey<FormState>();
  final _amountCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  String _currency = 'CAD';
  DateTime _date = DateTime.now();
  Category? _category;
  List<Category> _categories = [];

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  /// Load categories, and if editing, also load the existing transaction.
  Future<void> _loadInitial() async {
    final db = AppDb.instance;

    // Load all categories (income + expense)
    final catRows = await db.listCategories();
    final cats = catRows.map((e) => Category.fromMap(e)).toList();

    // Load existing txn if we're in edit mode
    Txn? existing;
    if (widget.txId != null) {
      final row = await db.getTxn(widget.txId!);
      if (row != null) {
        existing = Txn.fromMap(row);
      }
    }

    if (!mounted) return;

    Category? selectedCategory;
    if (existing != null && cats.isNotEmpty) {
      selectedCategory = cats.firstWhere(
            (c) => c.id == existing!.categoryId,
        orElse: () => cats.first,
      );
    }

    setState(() {
      _categories = cats;

      if (existing != null) {
        _amountCtrl.text = existing!.amount.toStringAsFixed(2);
        _currency = existing.currency;
        _date = DateTime.fromMillisecondsSinceEpoch(existing.dateEpochMs);
        _category = selectedCategory;
        _noteCtrl.text = existing.note ?? '';
      }
    });
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_category == null) return;

    // store positive amount; income/expense comes from category type
    final rawAmt = double.parse(_amountCtrl.text.trim());
    final amt = rawAmt.abs();

    final tx = Txn(
      id: widget.txId,
      amount: amt,
      currency: _currency,
      dateEpochMs: _date.millisecondsSinceEpoch,
      categoryId: _category!.id!, // seeded cats have ids
      note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
    );

    if (widget.txId == null) {
      await AppDb.instance.insertTxn(tx.toMap());
    } else {
      await AppDb.instance.updateTxn(widget.txId!, tx.toMap());
    }

    if (!mounted) return;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 12,
        bottom: 12 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                height: 4,
                width: 44,
                decoration: BoxDecoration(
                  color: Colors.grey[400],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                widget.txId == null ? 'Add Transaction' : 'Edit Transaction',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _amountCtrl,
                keyboardType:
                const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount'),
                validator: (v) {
                  final d = double.tryParse((v ?? '').trim());
                  if (d == null || d <= 0) return 'Enter positive amount';
                  return null;
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _currency,
                      decoration: const InputDecoration(labelText: 'Currency'),
                      items: const ['CAD', 'USD', 'EUR', 'GBP', 'AUD']
                          .map(
                            (c) =>
                            DropdownMenuItem(value: c, child: Text(c)),
                      )
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _currency = v ?? _currency),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: InkWell(
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2100),
                          initialDate: _date,
                        );
                        if (picked != null) {
                          setState(() => _date = picked);
                        }
                      },
                      child: InputDecorator(
                        decoration:
                        const InputDecoration(labelText: 'Date'),
                        child: Text(DateFormat.yMMMd().format(_date)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<Category>(
                value: _category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: _categories
                    .map(
                      (cat) => DropdownMenuItem(
                    value: cat,
                    child: Row(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: cat.color,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text('${cat.name} (${cat.type})'),
                      ],
                    ),
                  ),
                )
                    .toList(),
                onChanged: (v) => setState(() => _category = v),
                validator: (v) => v == null ? 'Pick a category' : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _noteCtrl,
                decoration:
                const InputDecoration(labelText: 'Note (optional)'),
                maxLength: 100,
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _save,
                child: Text(widget.txId == null ? 'Add' : 'Save'),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}
