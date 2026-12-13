import '../../db/app_database.dart';
import '../../utils/formatters.dart';
import 'contact_models.dart';

class ContactService {
  final AppDatabase _dbProvider;

  ContactService([AppDatabase? dbProvider])
      : _dbProvider = dbProvider ?? AppDatabase.instance;

  Future<List<Contact>> listContacts({
    String? search,
    String? statusFilter, // 'customer' | 'lead' | 'inactive'
    String? roleFilter, // 'customer' | 'supplier'
  }) async {
    final db = await _dbProvider.database;
    final where = <String>[];
    final args = <Object?>[];

    if (statusFilter != null && statusFilter.isNotEmpty) {
      where.add('status = ?');
      args.add(statusFilter);
    }
    if (roleFilter == 'customer') {
      where.add('is_customer = 1');
    } else if (roleFilter == 'supplier') {
      where.add('is_supplier = 1');
    }

    final rows = await db.query(
      'contacts',
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'id DESC',
    );
    var list = rows.map(Contact.fromMap).toList();

    if (search != null && search.trim().isNotEmpty) {
      final normQ = normalizeArabic(search);
      list = list.where((c) {
        final hay = normalizeArabic(
          '${c.name} ${c.serialNum} ${c.mobile} ${c.phone} ${c.address}',
        );
        return hay.contains(normQ);
      }).toList();
    }
    return list;
  }

  /// Strictly enforces: only is_customer=1 AND status='customer' for new Sales Orders.
  Future<List<Contact>> listSalesEligibleCustomers() async {
    final db = await _dbProvider.database;
    final rows = await db.query(
      'contacts',
      where: "is_customer = 1 AND status = 'customer'",
      orderBy: 'name ASC',
    );
    return rows.map(Contact.fromMap).toList();
  }

  /// Active suppliers for Purchases (blocks inactive).
  Future<List<Contact>> listPurchaseEligibleSuppliers() async {
    final db = await _dbProvider.database;
    final rows = await db.query(
      'contacts',
      where: "is_supplier = 1 AND status != 'inactive'",
      orderBy: 'name ASC',
    );
    return rows.map(Contact.fromMap).toList();
  }

  Future<Contact?> getContact(int id) async {
    final db = await _dbProvider.database;
    final rows = await db.query('contacts', where: 'id = ?', whereArgs: [id]);
    if (rows.isEmpty) return null;
    return Contact.fromMap(rows.first);
  }

  Future<int> createContact({
    required String name,
    String contactType = 'organization',
    bool isCustomer = true,
    bool isSupplier = false,
    String status = 'customer',
    String phone = '',
    String mobile = '',
    String email = '',
    String address = '',
    double creditLimit = 0.0,
    String notes = '',
  }) async {
    if (name.trim().isEmpty) {
      throw Exception('اسم جهة الاتصال مطلوب.');
    }
    if (!isCustomer && !isSupplier) {
      throw Exception('يجب اختيار تصنيف واحد على الأقل (عميل أو مورد).');
    }
    final db = await _dbProvider.database;
    return db.transaction((txn) async {
      final maxRes = await txn
          .rawQuery('SELECT COALESCE(MAX(serial_num), 1000) AS m FROM contacts');
      final nextSerial = ((maxRes.first['m'] as num?)?.toInt() ?? 1000) + 1;
      final contact = Contact(
        serialNum: nextSerial,
        name: name.trim(),
        contactType: contactType,
        isCustomer: isCustomer,
        isSupplier: isSupplier,
        status: status,
        phone: phone,
        mobile: mobile,
        email: email,
        address: address,
        creditLimit: roundMoney(creditLimit),
        notes: notes,
        createdAt: DateTime.now().toIso8601String(),
      );
      return txn.insert('contacts', contact.toInsertMap());
    });
  }

  Future<void> updateContact({
    required int id,
    required String name,
    required String contactType,
    required bool isCustomer,
    required bool isSupplier,
    required String status,
    required String phone,
    required String mobile,
    required String email,
    required String address,
    required double creditLimit,
    required String notes,
  }) async {
    if (name.trim().isEmpty) {
      throw Exception('اسم جهة الاتصال مطلوب.');
    }
    if (!isCustomer && !isSupplier) {
      throw Exception('يجب اختيار تصنيف واحد على الأقل (عميل أو مورد).');
    }
    final db = await _dbProvider.database;
    await db.update(
      'contacts',
      {
        'name': name.trim(),
        'contact_type': contactType,
        'is_customer': isCustomer ? 1 : 0,
        'is_supplier': isSupplier ? 1 : 0,
        'status': status,
        'phone': phone.trim(),
        'mobile': mobile.trim(),
        'email': email.trim(),
        'address': address.trim(),
        'credit_limit': roundMoney(creditLimit),
        'notes': notes.trim(),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteContact(int id) async {
    final db = await _dbProvider.database;
    await db.transaction((txn) async {
      final salesCount = (await txn.rawQuery(
                  'SELECT COUNT(*) AS c FROM sales_orders WHERE customer_id = ?',
                  [id]))
              .first['c'] as int? ??
          0;
      final purchaseCount = (await txn.rawQuery(
                  'SELECT COUNT(*) AS c FROM purchase_orders WHERE supplier_id = ?',
                  [id]))
              .first['c'] as int? ??
          0;
      final payCount = (await txn.rawQuery(
                  'SELECT COUNT(*) AS c FROM sales_payments WHERE customer_id = ?',
                  [id]))
              .first['c'] as int? ??
          0;
      final pPayCount = (await txn.rawQuery(
                  'SELECT COUNT(*) AS c FROM purchase_payments WHERE supplier_id = ?',
                  [id]))
              .first['c'] as int? ??
          0;
      if (salesCount + purchaseCount + payCount + pPayCount > 0) {
        throw Exception(
            'لا يمكن حذف جهة الاتصال لوجود فواتير أو مدفوعات مرتبطة بها.');
      }
      await txn.delete('contacts', where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<List<ContactLedgerEvent>> getContactHistory(int contactId) async {
    final db = await _dbProvider.database;
    final events = <ContactLedgerEvent>[];

    final sales = await db.query(
      'sales_orders',
      where: 'customer_id = ?',
      whereArgs: [contactId],
      orderBy: 'order_date DESC, id DESC',
      limit: 30,
    );
    for (final s in sales) {
      events.add(ContactLedgerEvent(
        kind: 'sale',
        title: 'فاتورة مبيعات ${s['order_number']}',
        date: s['order_date'] as String,
        amount: (s['grand_total'] as num).toDouble(),
        subtitle: (s['status'] == 'cancelled') ? 'ملغاة' : 'مكتملة',
      ));
    }

    final salePayments = await db.query(
      'sales_payments',
      where: 'customer_id = ?',
      whereArgs: [contactId],
      orderBy: 'payment_date DESC, id DESC',
      limit: 30,
    );
    for (final p in salePayments) {
      events.add(ContactLedgerEvent(
        kind: 'sale_payment',
        title: 'تحصيل من عميل',
        date: p['payment_date'] as String,
        amount: -(p['amount'] as num).toDouble(),
        subtitle: (p['notes'] as String?)?.isNotEmpty == true
            ? p['notes'] as String
            : 'طريقة الدفع: ${p['payment_method']}',
      ));
    }

    final purchases = await db.query(
      'purchase_orders',
      where: 'supplier_id = ?',
      whereArgs: [contactId],
      orderBy: 'order_date DESC, id DESC',
      limit: 30,
    );
    for (final po in purchases) {
      events.add(ContactLedgerEvent(
        kind: 'purchase',
        title: 'فاتورة مشتريات ${po['order_number']}',
        date: po['order_date'] as String,
        amount: (po['grand_total'] as num).toDouble(),
        subtitle: (po['status'] == 'cancelled') ? 'ملغاة' : 'مكتملة',
      ));
    }

    final purchasePayments = await db.query(
      'purchase_payments',
      where: 'supplier_id = ?',
      whereArgs: [contactId],
      orderBy: 'payment_date DESC, id DESC',
      limit: 30,
    );
    for (final pp in purchasePayments) {
      events.add(ContactLedgerEvent(
        kind: 'purchase_payment',
        title: 'سداد لمورد',
        date: pp['payment_date'] as String,
        amount: -(pp['amount'] as num).toDouble(),
        subtitle: (pp['notes'] as String?)?.isNotEmpty == true
            ? pp['notes'] as String
            : 'طريقة الدفع: ${pp['payment_method']}',
      ));
    }

    events.sort((a, b) => b.date.compareTo(a.date));
    return events;
  }
}
