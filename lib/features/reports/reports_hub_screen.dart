import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import 'report_detail_screen.dart';

class ReportsHubScreen extends StatelessWidget {
  const ReportsHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const reports = [
      (
        type: ReportType.sales,
        title: 'ملخص المبيعات',
        desc: 'إجمالي المبيعات، المرتجعات، صافي المبيعات، التحصيلات وأكثر الأصناف مبيعاً',
        icon: Icons.trending_up,
        bg: AppColors.brand50,
        fg: AppColors.brand600,
      ),
      (
        type: ReportType.purchases,
        title: 'ملخص المشتريات',
        desc: 'إجمالي المشتريات، المرتجعات، المسدد، المتبقي وأكبر الموردين',
        icon: Icons.shopping_cart_outlined,
        bg: AppColors.infoBg,
        fg: AppColors.infoText,
      ),
      (
        type: ReportType.inventory,
        title: 'ملخص وتقييم المخزون',
        desc: 'الأصناف، الوحدات المتاحة، النواقص، قيمة المخزون بالتكلفة وسعر البيع',
        icon: Icons.inventory_2_outlined,
        bg: AppColors.purpleBg,
        fg: AppColors.purpleText,
      ),
      (
        type: ReportType.balances,
        title: 'أرصدة العملاء والموردين',
        desc: 'مديونيات العملاء مع تنبيه تجاوز الحد الائتماني، ومستحقات الموردين',
        icon: Icons.account_balance_wallet_outlined,
        bg: AppColors.warningBg,
        fg: AppColors.warningText,
      ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
      children: [
        const Text(
          'التقارير الأساسية',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w900,
            color: AppColors.slate900,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'تقارير مالية ومخزنية فورية محسوبة مباشرة من قاعدة البيانات المحلية',
          style: TextStyle(fontSize: 12, color: AppColors.slate500),
        ),
        const SizedBox(height: 14),
        for (final r in reports)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ReportDetailScreen(reportType: r.type),
                  ),
                ),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.slate200),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: r.bg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(r.icon, color: r.fg, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.title,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppColors.slate900,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              r.desc,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColors.slate500,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_left, color: AppColors.slate400),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
