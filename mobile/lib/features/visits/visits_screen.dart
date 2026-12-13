import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_toast.dart';
import '../../widgets/kpi_card.dart';
import '../../widgets/status_badge.dart';
import 'visits_models.dart';
import 'visits_service.dart';

class VisitsScreen extends StatefulWidget {
  const VisitsScreen({super.key});

  @override
  State<VisitsScreen> createState() => _VisitsScreenState();
}

class _VisitsScreenState extends State<VisitsScreen> {
  final VisitsService _service = VisitsService();
  List<DailyVisit> _visits = [];
  String? _statusFilter;
  bool _loading = true;
  bool _pinging = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final rows = await _service.listVisits(statusFilter: _statusFilter);
    if (!mounted) return;
    setState(() {
      _visits = rows;
      _loading = false;
    });
  }

  Future<void> _handleCheckIn(DailyVisit visit) async {
    try {
      final coords = await _service.checkInVisit(visit);
      if (!mounted) return;
      final simTag = coords.isSimulated ? ' (إحداثيات تجريبية)' : '';
      AppToast.success(
        context,
        'تم تسجيل الوصول GPS: ${coords.latitude.toStringAsFixed(4)}, ${coords.longitude.toStringAsFixed(4)}$simTag',
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, e.toString());
    }
  }

  Future<void> _handleComplete(DailyVisit visit) async {
    final notesCtrl = TextEditingController(text: visit.notes);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('إنهاء الزيارة', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        content: TextField(
          controller: notesCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'ملاحظات الزيارة',
            hintText: 'اكتب ملخص الزيارة أو الطلبية...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('تأكيد الإنهاء'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await _service.completeVisit(visit, notes: notesCtrl.text.trim());
      if (mounted) {
        AppToast.success(context, 'تم إنهاء الزيارة بنجاح');
        await _load();
      }
    }
    notesCtrl.dispose();
  }

  Future<void> _handleLocationPing() async {
    setState(() => _pinging = true);
    try {
      final coords = await _service.sendLocationPing();
      if (!mounted) return;
      AppToast.success(
        context,
        'تم إرسال موقعك الحالي (${coords.latitude.toStringAsFixed(4)}, ${coords.longitude.toStringAsFixed(4)})',
      );
    } catch (e) {
      if (!mounted) return;
      AppToast.error(context, 'تعذر إرسال الموقع: $e');
    } finally {
      if (mounted) setState(() => _pinging = false);
    }
  }

  Widget _statusBadge(String status) {
    switch (status) {
      case 'completed':
        return const StatusBadge(label: 'مكتملة', tone: BadgeTone.success);
      case 'checked_in':
        return const StatusBadge(label: 'تم الوصول', tone: BadgeTone.info);
      case 'missed':
        return const StatusBadge(label: 'فائتة', tone: BadgeTone.danger);
      default:
        return const StatusBadge(label: 'قيد الانتظار', tone: BadgeTone.warning);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _visits.length;
    final done = _visits.where((v) => v.status == 'completed').length;
    final checkedIn = _visits.where((v) => v.status == 'checked_in').length;
    final pending = _visits.where((v) => v.status == 'pending').length;

    return RefreshIndicator(
      color: AppColors.brand500,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          // Header Action Card (Live GPS Ping)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.brand50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.my_location, color: AppColors.brand600),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'خط السير اليومي (GPS)',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'سجّل وصولك عند كل عميل لتحديث خريطة الإدارة',
                          style: TextStyle(fontSize: 11, color: AppColors.slate500),
                        ),
                      ],
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: _pinging ? null : _handleLocationPing,
                    icon: _pinging
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.gps_fixed, size: 16),
                    label: const Text('إرسال موقعي'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // KPI Grid
          KpiGrid(
            items: [
              KpiCardData(
                label: 'إجمالي الزيارات',
                value: '$total',
                icon: Icons.route_outlined,
                iconBg: AppColors.brand50,
                iconColor: AppColors.brand600,
              ),
              KpiCardData(
                label: 'مكتملة / تم الوصول',
                value: '${done + checkedIn}',
                icon: Icons.check_circle_outline,
                iconBg: AppColors.successBg,
                iconColor: AppColors.successText,
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Status filter chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterChip(
                  label: 'الكل ($total)',
                  selected: _statusFilter == null,
                  onTap: () {
                    setState(() => _statusFilter = null);
                    _load();
                  },
                ),
                const SizedBox(width: 8),
                _FilterChip(
                  label: 'قيد الانتظار ($pending)',
                  selected: _statusFilter == 'pending',
                  onTap: () {
                    setState(() => _statusFilter = 'pending');
                    _load();
                  },
                ),
                const SizedBox(width: 8),
                _FilterChip(
                  label: 'تم الوصول ($checkedIn)',
                  selected: _statusFilter == 'checked_in',
                  onTap: () {
                    setState(() => _statusFilter = 'checked_in');
                    _load();
                  },
                ),
                const SizedBox(width: 8),
                _FilterChip(
                  label: 'مكتملة ($done)',
                  selected: _statusFilter == 'completed',
                  onTap: () {
                    setState(() => _statusFilter = 'completed');
                    _load();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator(color: AppColors.brand500)),
            )
          else if (_visits.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    'لا توجد زيارات مطابقة للتصفية الحالية',
                    style: TextStyle(color: AppColors.slate500, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            )
          else
            for (final v in _visits)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                v.customerName,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.slate900,
                                ),
                              ),
                            ),
                            _statusBadge(v.status),
                          ],
                        ),
                        const SizedBox(height: 6),
                        if (v.customerAddress.isNotEmpty)
                          Row(
                            children: [
                              const Icon(Icons.location_on_outlined,
                                  size: 15, color: AppColors.slate500),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  v.customerAddress,
                                  style: const TextStyle(
                                      fontSize: 12, color: AppColors.slate600),
                                ),
                              ),
                            ],
                          ),
                        if (v.customerPhone.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(Icons.phone_outlined,
                                  size: 15, color: AppColors.slate500),
                              const SizedBox(width: 4),
                              Text(
                                v.customerPhone,
                                style: AppTheme.monoStyle(
                                    fontSize: 12, color: AppColors.slate700),
                              ),
                            ],
                          ),
                        ],
                        if (v.checkInLat != null && v.checkInLng != null) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.successBg,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'GPS Check-in: ${v.checkInLat!.toStringAsFixed(5)}, ${v.checkInLng!.toStringAsFixed(5)}',
                              style: AppTheme.monoStyle(
                                  fontSize: 11, color: AppColors.successText),
                            ),
                          ),
                        ],
                        if (v.notes.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            v.notes,
                            style: const TextStyle(
                                fontSize: 12, color: AppColors.slate500),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            if (v.status == 'pending')
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () => _handleCheckIn(v),
                                  icon: const Icon(Icons.pin_drop_outlined, size: 18),
                                  label: const Text('تسجيل وصول GPS'),
                                ),
                              ),
                            if (v.status == 'checked_in')
                              Expanded(
                                child: ElevatedButton.icon(
                                  onPressed: () => _handleComplete(v),
                                  icon: const Icon(Icons.task_alt, size: 18),
                                  label: const Text('إنهاء الزيارة'),
                                ),
                              ),
                            if (v.status == 'completed')
                              Row(
                                children: [
                                  Icon(
                                    v.isSynced ? Icons.cloud_done_outlined : Icons.cloud_upload_outlined,
                                    size: 16,
                                    color: v.isSynced ? AppColors.successText : AppColors.warningText,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    v.isSynced ? 'تمت المزامنة مع الخادم' : 'محفوظ محلياً (بانتظار المزامنة)',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: v.isSynced ? AppColors.successText : AppColors.warningText,
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: selected ? AppColors.brand700 : AppColors.slate600,
        ),
      ),
      selected: selected,
      selectedColor: AppColors.brand50,
      backgroundColor: AppColors.surface,
      side: BorderSide(color: selected ? AppColors.brand300 : AppColors.slate200),
      onSelected: (_) => onTap(),
    );
  }
}
