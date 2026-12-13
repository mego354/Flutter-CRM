class DailyVisit {
  final int? id;
  final int? remoteId;
  final int? customerId;
  final int? customerRemoteId;
  final String customerName;
  final String customerPhone;
  final String customerAddress;
  final double? customerLat;
  final double? customerLng;
  final String scheduledDate;
  final String status; // pending, checked_in, completed, missed
  final double? checkInLat;
  final double? checkInLng;
  final String? checkInTime;
  final String? completedAt;
  final String notes;
  final String? clientUuid;
  final bool isSynced;

  const DailyVisit({
    this.id,
    this.remoteId,
    this.customerId,
    this.customerRemoteId,
    required this.customerName,
    this.customerPhone = '',
    this.customerAddress = '',
    this.customerLat,
    this.customerLng,
    required this.scheduledDate,
    this.status = 'pending',
    this.checkInLat,
    this.checkInLng,
    this.checkInTime,
    this.completedAt,
    this.notes = '',
    this.clientUuid,
    this.isSynced = false,
  });

  factory DailyVisit.fromMap(Map<String, Object?> map) {
    return DailyVisit(
      id: (map['id'] as num?)?.toInt(),
      remoteId: (map['remote_id'] as num?)?.toInt(),
      customerId: (map['customer_id'] as num?)?.toInt(),
      customerRemoteId: (map['customer_remote_id'] as num?)?.toInt(),
      customerName: (map['customer_name'] ?? '').toString(),
      customerPhone: (map['customer_phone'] ?? '').toString(),
      customerAddress: (map['customer_address'] ?? '').toString(),
      customerLat: (map['customer_lat'] as num?)?.toDouble(),
      customerLng: (map['customer_lng'] as num?)?.toDouble(),
      scheduledDate: (map['scheduled_date'] ?? '').toString(),
      status: (map['status'] ?? 'pending').toString(),
      checkInLat: (map['check_in_lat'] as num?)?.toDouble(),
      checkInLng: (map['check_in_lng'] as num?)?.toDouble(),
      checkInTime: map['check_in_time']?.toString(),
      completedAt: map['completed_at']?.toString(),
      notes: (map['notes'] ?? '').toString(),
      clientUuid: map['client_uuid']?.toString(),
      isSynced: ((map['is_synced'] as num?)?.toInt() ?? 0) == 1,
    );
  }
}
