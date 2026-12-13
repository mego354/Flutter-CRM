class Contact {
  final int? id;
  final int serialNum;
  final String name;
  final String contactType; // 'organization' | 'person'
  final bool isCustomer;
  final bool isSupplier;
  final String status; // 'customer' | 'lead' | 'inactive'
  final String phone;
  final String mobile;
  final String email;
  final String address;
  final double creditLimit;
  final double receivableBalance;
  final double payableBalance;
  final String notes;
  final String createdAt;

  const Contact({
    this.id,
    required this.serialNum,
    required this.name,
    this.contactType = 'organization',
    this.isCustomer = true,
    this.isSupplier = false,
    this.status = 'customer',
    this.phone = '',
    this.mobile = '',
    this.email = '',
    this.address = '',
    this.creditLimit = 0.0,
    this.receivableBalance = 0.0,
    this.payableBalance = 0.0,
    this.notes = '',
    required this.createdAt,
  });

  bool get isOverCreditLimit =>
      creditLimit > 0 && receivableBalance > creditLimit;

  bool get isEligibleForSales => isCustomer && status == 'customer';

  bool get isEligibleForPurchases => isSupplier && status != 'inactive';

  String get statusLabelAr {
    switch (status) {
      case 'customer':
        return 'عميل فعلي';
      case 'lead':
        return 'عميل محتمل';
      case 'inactive':
        return 'غير نشط';
      default:
        return status;
    }
  }

  String get relationLabelAr {
    if (isCustomer && isSupplier) return 'عميل ومورد';
    if (isSupplier) return 'مورد';
    return 'عميل';
  }

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return 'ع';
    if (parts.length == 1) return parts.first.substring(0, 1);
    return '${parts.first.substring(0, 1)}${parts[1].substring(0, 1)}';
  }

  factory Contact.fromMap(Map<String, Object?> map) {
    return Contact(
      id: map['id'] as int?,
      serialNum: (map['serial_num'] as num).toInt(),
      name: map['name'] as String,
      contactType: (map['contact_type'] as String?) ?? 'organization',
      isCustomer: ((map['is_customer'] as num?) ?? 1) == 1,
      isSupplier: ((map['is_supplier'] as num?) ?? 0) == 1,
      status: (map['status'] as String?) ?? 'customer',
      phone: (map['phone'] as String?) ?? '',
      mobile: (map['mobile'] as String?) ?? '',
      email: (map['email'] as String?) ?? '',
      address: (map['address'] as String?) ?? '',
      creditLimit: ((map['credit_limit'] as num?) ?? 0).toDouble(),
      receivableBalance: ((map['receivable_balance'] as num?) ?? 0).toDouble(),
      payableBalance: ((map['payable_balance'] as num?) ?? 0).toDouble(),
      notes: (map['notes'] as String?) ?? '',
      createdAt: (map['created_at'] as String?) ?? '',
    );
  }

  Map<String, Object?> toInsertMap() {
    return {
      'serial_num': serialNum,
      'name': name.trim(),
      'contact_type': contactType,
      'is_customer': isCustomer ? 1 : 0,
      'is_supplier': isSupplier ? 1 : 0,
      'status': status,
      'phone': phone.trim(),
      'mobile': mobile.trim(),
      'email': email.trim(),
      'address': address.trim(),
      'credit_limit': creditLimit,
      'receivable_balance': receivableBalance,
      'payable_balance': payableBalance,
      'notes': notes.trim(),
      'created_at': createdAt,
    };
  }
}

class ContactLedgerEvent {
  final String kind; // 'sale' | 'sale_payment' | 'sale_return' | 'purchase' | 'purchase_payment' | 'purchase_return'
  final String title;
  final String date;
  final double amount;
  final String subtitle;

  const ContactLedgerEvent({
    required this.kind,
    required this.title,
    required this.date,
    required this.amount,
    required this.subtitle,
  });
}
