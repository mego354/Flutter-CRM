import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class KpiCardData {
  final String label;
  final String value;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String? subtitle;
  final Color? valueColor;
  final VoidCallback? onTap;

  const KpiCardData({
    required this.label,
    required this.value,
    required this.icon,
    this.iconBg = AppColors.brand50,
    this.iconColor = AppColors.brand600,
    this.subtitle,
    this.valueColor,
    this.onTap,
  });
}

class KpiGrid extends StatelessWidget {
  final List<KpiCardData> items;

  const KpiGrid({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth >= 700 ? 4 : 2;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: crossAxisCount == 2 ? 1.55 : 1.75,
          ),
          itemBuilder: (context, index) => KpiCard(data: items[index]),
        );
      },
    );
  }
}

class KpiCard extends StatelessWidget {
  final KpiCardData data;

  const KpiCard({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: data.onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.slate200, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: data.iconBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(data.icon, size: 18, color: data.iconColor),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      data.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.slate500,
                        height: 1.25,
                      ),
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      data.value,
                      maxLines: 1,
                      style: AppTheme.monoStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: data.valueColor ?? AppColors.slate900,
                      ),
                    ),
                  ),
                  if (data.subtitle != null && data.subtitle!.isNotEmpty)
                    Text(
                      data.subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppColors.slate400,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
