import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'db_factory_init_io.dart'
    if (dart.library.js_interop) 'db_factory_init_web.dart';

class AppDatabase {
  AppDatabase._internal();

  static final AppDatabase instance = AppDatabase._internal();
  static bool _factoryInitialized = false;

  Database? _db;

  static void _ensureFactoryInitialized() {
    if (_factoryInitialized) return;
    initPlatformDatabaseFactory();
    _factoryInitialized = true;
  }

  /// Allows tests to inject an in-memory FFI database cleanly.
  static Future<AppDatabase> openForTesting(Database db) async {
    final testInstance = AppDatabase._internal();
    await db.execute('PRAGMA foreign_keys = ON');
    await _createSchema(db);
    testInstance._db = db;
    return testInstance;
  }

  Future<Database> get database async {
    if (_db != null && _db!.isOpen) return _db!;
    _ensureFactoryInitialized();
    final fullPath = kIsWeb
        ? 'wea_erp_v1.db'
        : p.join(await getDatabasesPath(), 'wea_erp_v1.db');
    _db = await openDatabase(
      fullPath,
      version: 2,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: (db, version) async {
        await _createSchema(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await _createFieldSalesTables(db);
        }
      },
    );
    return _db!;
  }

  Future<void> close() async {
    if (_db != null && _db!.isOpen) {
      await _db!.close();
      _db = null;
    }
  }

  static Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sku TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        category_name TEXT NOT NULL DEFAULT 'أدوية عامة',
        unit TEXT NOT NULL DEFAULT 'عبوة',
        retail_price REAL NOT NULL DEFAULT 0.0,
        cost_price REAL NOT NULL DEFAULT 0.0,
        tax_percentage REAL NOT NULL DEFAULT 0.0,
        low_stock_threshold REAL NOT NULL DEFAULT 10.0,
        is_active INTEGER NOT NULL DEFAULT 1,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE inventory_stock (
        product_id INTEGER PRIMARY KEY,
        qty_on_hand REAL NOT NULL DEFAULT 0.0,
        product_cost REAL NOT NULL DEFAULT 0.0,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE inventory_memos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        memo_number TEXT NOT NULL UNIQUE,
        memo_type TEXT NOT NULL CHECK (memo_type IN ('inward', 'outward')),
        memo_date TEXT NOT NULL,
        statement TEXT NOT NULL,
        notes TEXT NOT NULL DEFAULT '',
        status TEXT NOT NULL DEFAULT 'applied' CHECK (status IN ('applied', 'reversed')),
        linked_type TEXT NOT NULL DEFAULT 'manual',
        linked_id INTEGER,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE inventory_memo_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        memo_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        quantity REAL NOT NULL,
        unit_cost REAL NOT NULL DEFAULT 0.0,
        FOREIGN KEY (memo_id) REFERENCES inventory_memos(id) ON DELETE CASCADE,
        FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE contacts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        serial_num INTEGER NOT NULL UNIQUE,
        name TEXT NOT NULL,
        contact_type TEXT NOT NULL DEFAULT 'organization' CHECK (contact_type IN ('organization', 'person')),
        is_customer INTEGER NOT NULL DEFAULT 1,
        is_supplier INTEGER NOT NULL DEFAULT 0,
        status TEXT NOT NULL DEFAULT 'customer' CHECK (status IN ('customer', 'lead', 'inactive')),
        phone TEXT NOT NULL DEFAULT '',
        mobile TEXT NOT NULL DEFAULT '',
        email TEXT NOT NULL DEFAULT '',
        address TEXT NOT NULL DEFAULT '',
        credit_limit REAL NOT NULL DEFAULT 0.0,
        receivable_balance REAL NOT NULL DEFAULT 0.0,
        payable_balance REAL NOT NULL DEFAULT 0.0,
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE sales_orders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_number TEXT NOT NULL UNIQUE,
        customer_id INTEGER NOT NULL,
        order_date TEXT NOT NULL,
        due_date TEXT,
        status TEXT NOT NULL DEFAULT 'completed' CHECK (status IN ('completed', 'cancelled')),
        subtotal REAL NOT NULL DEFAULT 0.0,
        discount_amount REAL NOT NULL DEFAULT 0.0,
        tax_amount REAL NOT NULL DEFAULT 0.0,
        shipping_fees REAL NOT NULL DEFAULT 0.0,
        grand_total REAL NOT NULL DEFAULT 0.0,
        notes TEXT NOT NULL DEFAULT '',
        memo_id INTEGER,
        created_at TEXT NOT NULL,
        FOREIGN KEY (customer_id) REFERENCES contacts(id) ON DELETE RESTRICT,
        FOREIGN KEY (memo_id) REFERENCES inventory_memos(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE sales_order_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        quantity REAL NOT NULL,
        unit_price REAL NOT NULL,
        discount_percentage REAL NOT NULL DEFAULT 0.0,
        tax_percentage REAL NOT NULL DEFAULT 0.0,
        line_total REAL NOT NULL,
        FOREIGN KEY (order_id) REFERENCES sales_orders(id) ON DELETE CASCADE,
        FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE sales_payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        customer_id INTEGER NOT NULL,
        sales_order_id INTEGER,
        amount REAL NOT NULL,
        payment_date TEXT NOT NULL,
        payment_method TEXT NOT NULL DEFAULT 'cash' CHECK (payment_method IN ('cash', 'bank_transfer', 'cheque')),
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        FOREIGN KEY (customer_id) REFERENCES contacts(id) ON DELETE RESTRICT,
        FOREIGN KEY (sales_order_id) REFERENCES sales_orders(id) ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE sales_returns (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        return_number TEXT NOT NULL UNIQUE,
        sales_order_id INTEGER NOT NULL,
        customer_id INTEGER NOT NULL,
        return_date TEXT NOT NULL,
        grand_total REAL NOT NULL DEFAULT 0.0,
        notes TEXT NOT NULL DEFAULT '',
        memo_id INTEGER,
        created_at TEXT NOT NULL,
        FOREIGN KEY (sales_order_id) REFERENCES sales_orders(id) ON DELETE RESTRICT,
        FOREIGN KEY (customer_id) REFERENCES contacts(id) ON DELETE RESTRICT,
        FOREIGN KEY (memo_id) REFERENCES inventory_memos(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE sales_return_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        return_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        quantity REAL NOT NULL,
        unit_price REAL NOT NULL,
        condition TEXT NOT NULL DEFAULT 'resalable' CHECK (condition IN ('resalable', 'damaged')),
        line_total REAL NOT NULL,
        FOREIGN KEY (return_id) REFERENCES sales_returns(id) ON DELETE CASCADE,
        FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE purchase_orders (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_number TEXT NOT NULL UNIQUE,
        supplier_id INTEGER NOT NULL,
        order_date TEXT NOT NULL,
        due_date TEXT,
        status TEXT NOT NULL DEFAULT 'completed' CHECK (status IN ('completed', 'cancelled')),
        subtotal REAL NOT NULL DEFAULT 0.0,
        discount_amount REAL NOT NULL DEFAULT 0.0,
        tax_amount REAL NOT NULL DEFAULT 0.0,
        shipping_fees REAL NOT NULL DEFAULT 0.0,
        grand_total REAL NOT NULL DEFAULT 0.0,
        notes TEXT NOT NULL DEFAULT '',
        memo_id INTEGER,
        created_at TEXT NOT NULL,
        FOREIGN KEY (supplier_id) REFERENCES contacts(id) ON DELETE RESTRICT,
        FOREIGN KEY (memo_id) REFERENCES inventory_memos(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE purchase_order_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        order_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        quantity REAL NOT NULL,
        unit_cost REAL NOT NULL,
        discount_percentage REAL NOT NULL DEFAULT 0.0,
        tax_percentage REAL NOT NULL DEFAULT 0.0,
        line_total REAL NOT NULL,
        FOREIGN KEY (order_id) REFERENCES purchase_orders(id) ON DELETE CASCADE,
        FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE purchase_payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        supplier_id INTEGER NOT NULL,
        purchase_order_id INTEGER,
        amount REAL NOT NULL,
        payment_date TEXT NOT NULL,
        payment_method TEXT NOT NULL DEFAULT 'cash' CHECK (payment_method IN ('cash', 'bank_transfer', 'cheque')),
        notes TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL,
        FOREIGN KEY (supplier_id) REFERENCES contacts(id) ON DELETE RESTRICT,
        FOREIGN KEY (purchase_order_id) REFERENCES purchase_orders(id) ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE purchase_returns (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        return_number TEXT NOT NULL UNIQUE,
        purchase_order_id INTEGER NOT NULL,
        supplier_id INTEGER NOT NULL,
        return_date TEXT NOT NULL,
        grand_total REAL NOT NULL DEFAULT 0.0,
        notes TEXT NOT NULL DEFAULT '',
        memo_id INTEGER,
        created_at TEXT NOT NULL,
        FOREIGN KEY (purchase_order_id) REFERENCES purchase_orders(id) ON DELETE RESTRICT,
        FOREIGN KEY (supplier_id) REFERENCES contacts(id) ON DELETE RESTRICT,
        FOREIGN KEY (memo_id) REFERENCES inventory_memos(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE purchase_return_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        return_id INTEGER NOT NULL,
        product_id INTEGER NOT NULL,
        quantity REAL NOT NULL,
        unit_cost REAL NOT NULL,
        line_total REAL NOT NULL,
        FOREIGN KEY (return_id) REFERENCES purchase_returns(id) ON DELETE CASCADE,
        FOREIGN KEY (product_id) REFERENCES products(id) ON DELETE RESTRICT
      )
    ''');

    await db.execute('CREATE INDEX idx_sales_orders_date ON sales_orders(order_date)');
    await db.execute('CREATE INDEX idx_purchase_orders_date ON purchase_orders(order_date)');
    await db.execute('CREATE INDEX idx_contacts_status ON contacts(status)');

    await _createFieldSalesTables(db);
  }

  static Future<void> _createFieldSalesTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS daily_visits (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        remote_id INTEGER UNIQUE,
        customer_id INTEGER,
        customer_remote_id INTEGER,
        customer_name TEXT NOT NULL,
        customer_phone TEXT NOT NULL DEFAULT '',
        customer_address TEXT NOT NULL DEFAULT '',
        customer_lat REAL,
        customer_lng REAL,
        scheduled_date TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'checked_in', 'completed', 'missed')),
        check_in_lat REAL,
        check_in_lng REAL,
        check_in_time TEXT,
        completed_at TEXT,
        notes TEXT NOT NULL DEFAULT '',
        client_uuid TEXT,
        is_synced INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_queue (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        entity_type TEXT NOT NULL,
        entity_local_id INTEGER,
        client_uuid TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'synced', 'failed')),
        last_error TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_daily_visits_date ON daily_visits(scheduled_date)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_sync_queue_status ON sync_queue(status)',
    );
  }
}
