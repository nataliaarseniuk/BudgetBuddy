import 'dart:async';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

class AppDb {
  AppDb._();
  static final AppDb instance = AppDb._();
  Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dir = await getApplicationDocumentsDirectory();
    final path = p.join(dir.path, 'budget_buddy.db');
    _db = await openDatabase(path, version: 3, onCreate: _onCreate, onUpgrade: _onUpgrade,);
    return _db!;
  }

  FutureOr<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE categories(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        type TEXT NOT NULL CHECK(type IN ('income','expense')),
        color_hex TEXT NOT NULL,
        icon TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE transactions(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        amount REAL NOT NULL,
        currency TEXT NOT NULL,
        date INTEGER NOT NULL,
        note TEXT,
        category_id INTEGER NOT NULL,
        FOREIGN KEY(category_id) REFERENCES categories(id)
      );
    ''');

    await db.execute('''
      CREATE TABLE fx_rates_cache(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        base TEXT NOT NULL,
        quote TEXT NOT NULL,
        rate REAL NOT NULL,
        fetched_at INTEGER NOT NULL
      );
    ''');

    await db.execute('''
      CREATE TABLE profile(
        id INTEGER PRIMARY KEY,
        base_currency TEXT NOT NULL,
        theme TEXT NOT NULL,
        name TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE budgets(
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        category_id INTEGER NOT NULL,
        month TEXT NOT NULL,
        limit_amount REAL NOT NULL,
        UNIQUE(category_id, month),
        FOREIGN KEY(category_id) REFERENCES categories(id)
      );
    ''');

    await db.execute('''
    CREATE TABLE incomes(
    month TEXT PRIMARY KEY,
    amount REAL NOT NULL DEFAULT 0
    )
    ''');

    // seed profile
    await db.insert('profile', {
      'id': 1,
      'base_currency': 'CAD',
      'theme': 'system',
      'name': null,
    });

    // seed categories
    final seeds = [
      ['Salary','income','#26A69A','work'],
      ['Freelance','income','#29B6F6','briefcase'],
      ['Groceries','expense','#4CAF50','shopping_bag'],
      ['Dining','expense','#FF7043','restaurant'],
      ['Transport','expense','#42A5F5','directions_car'],
      ['Rent','expense','#7E57C2','home'],
      ['Utilities','expense','#FFA000','bolt'],
      ['Clothing','expense','#E91E63',null],
      ['Entertainment','expense','#9C27B0',null],
      ['Other','expense','#607D8B',null],
      ['Healthcare','expense','#F44336',null],
      ['Subscriptions','expense','#009688',null],
    ];
    for (final s in seeds) {
      await db.insert('categories', {
        'name': s[0], 'type': s[1], 'color_hex': s[2], 'icon': s[3],
      });
    }

  }

  // categories (added later during development)
  FutureOr<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      final toInsert = const [
        {'name': 'Clothing', 'type': 'expense', 'color_hex': '#E91E63'},
        {'name': 'Entertainment', 'type': 'expense', 'color_hex': '#9C27B0'},
        {'name': 'Other', 'type': 'expense', 'color_hex': '#607D8B'},
        {'name': 'Healthcare',   'type': 'expense', 'color_hex': '#F44336'},
        {'name': 'Subscriptions','type': 'expense', 'color_hex': '#009688'},
      ];
      for (final c in toInsert) {
        final rows = await db.query(
          'categories',
          where: 'name = ? AND type = ?',
          whereArgs: [c['name'], c['type']],
          limit: 1,
        );
        if (rows.isEmpty) {
          await db.insert('categories', {
            'name': c['name'],
            'type': c['type'],
            'color_hex': c['color_hex'],
            'icon': null,
          });
        }
      }
    }

    //  incomes table
    if (oldVersion < 3) {
      await db.execute('''
      CREATE TABLE IF NOT EXISTS incomes (
        month TEXT PRIMARY KEY,         -- e.g. '2025-11'
        amount REAL NOT NULL DEFAULT 0
      )
    ''');
    }
  }


  // ---------- TRANSACTIONS ----------
  Future<List<Map<String, Object?>>> listTxnsBetween(int fromMs, int toMs) async {
    final db = await database;
    return db.query('transactions',
        where: 'date BETWEEN ? AND ?',
        whereArgs: [fromMs, toMs],
        orderBy: 'date DESC, id DESC');
  }

// CREATE
  Future<int> insertTxn(Map<String, Object?> txnMap) async {
    final db = await database;
    return db.insert('transactions', txnMap, conflictAlgorithm: ConflictAlgorithm.replace);
  }

// UPDATE
  Future<int> updateTxn(int id, Map<String, Object?> txnMap) async {
    final db = await database;
    return db.update(
      'transactions',
      txnMap,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // DELETE
  Future<int> deleteTxn(int id) async {
    final db = await database;
    return db.delete('transactions', where: 'id = ?', whereArgs: [id]);
  }

  // GET
  Future<Map<String, Object?>?> getTxn(int id) async {
    final db = await database;
    final rows = await db.query(
      'transactions',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first;
  }


  // ---------- CATEGORIES ----------
  Future<List<Map<String, Object?>>> listCategories([String? type]) async {
    final db = await database;
    return db.query('categories',
        where: type == null ? null : 'type = ?',
        whereArgs: type == null ? null : [type],
        orderBy: 'type DESC, name ASC');
  }

  // ---------- PROFILE ----------
  Future<Map<String,Object?>?> getProfile() async {
    final db = await database;
    final rows = await db.query('profile', where: 'id = 1');
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> updateProfile({String? baseCurrency, String? theme, String? name}) async {
    final db = await database;
    final map = <String,Object?>{};
    if (baseCurrency != null) map['base_currency'] = baseCurrency;
    if (theme != null) map['theme'] = theme;
    if (name != null) map['name'] = name;
    if (map.isNotEmpty) {
      await db.update('profile', map, where: 'id = 1');
    }
  }

  // ---------- FX CACHE ----------
  Future<Map<String,Object?>?> getRecentRate(String base, String quote, Duration maxAge) async {
    final db = await database;
    final rows = await db.query('fx_rates_cache',
        where: 'base = ? AND quote = ?',
        whereArgs: [base, quote],
        orderBy: 'fetched_at DESC',
        limit: 1);
    if (rows.isEmpty) return null;
    final r = rows.first;
    final age = DateTime.now().millisecondsSinceEpoch - (r['fetched_at'] as int);
    return age <= maxAge.inMilliseconds ? r : null;
  }

  Future<Map<String,Object?>?> getAnyRate(String base, String quote) async {
    final db = await database;
    final rows = await db.query('fx_rates_cache',
        where: 'base = ? AND quote = ?',
        whereArgs: [base, quote],
        orderBy: 'fetched_at DESC',
        limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> upsertRate(String base, String quote, double rate) async {
    final db = await database;
    await db.insert('fx_rates_cache', {
      'base': base, 'quote': quote, 'rate': rate,
      'fetched_at': DateTime.now().millisecondsSinceEpoch
    });
  }

  // ---------- BUDGETS ----------
  Future<int> upsertBudget(int categoryId, String month, double limitAmount) async {
    final db = await database;
    return db.insert('budgets', {
      'category_id': categoryId,
      'month': month,
      'limit_amount': limitAmount,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Map<String,Object?>>> budgetsForMonth(String month) async {
    final db = await database;
    return db.rawQuery('''
      SELECT b.id, b.category_id, b.month, b.limit_amount, c.name, c.color_hex
      FROM budgets b JOIN categories c ON c.id=b.category_id
      WHERE b.month = ?
      ORDER BY c.name
    ''', [month]);
  }

  Future<double> getIncomeForMonth(String monthKey) async {
    final d = await database;
    final rows = await d.query('incomes', where: 'month = ?', whereArgs: [monthKey], limit: 1);
    if (rows.isEmpty) return 0.0;
    final v = rows.first['amount'] as num;
    return v.toDouble();
  }

  Future<void> upsertIncome(String monthKey, double amount) async {
    final d = await database;
    await d.insert(
      'incomes',
      {'month': monthKey, 'amount': amount},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}


