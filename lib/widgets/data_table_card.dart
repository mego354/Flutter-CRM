import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class RowActionItem {
  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool isDanger;

  const RowActionItem({
    required this.label,
    required this.icon,
    required this.onTap,
    this.isDanger = false,
  });
}

Future<void> showRowActionSheet(
  BuildContext context, {
  required String title,
  required List<RowActionItem> actions,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 6,
              decoration: BoxDecoration(
                color: AppColors.slate200,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: AppColors.slate900,
              ),
            ),
            const SizedBox(height: 10),
            const Divider(),
            for (final action in actions)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: Icon(
                  action.icon,
                  color: action.isDanger
                      ? AppColors.deleteRed
                      : AppColors.slate700,
                  size: 20,
                ),
                title: Text(
                  action.label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: action.isDanger
                        ? AppColors.deleteRed
                        : AppColors.slate800,
                  ),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  action.onTap();
                },
              ),
          ],
        ),
      ),
    ),
  );
}

/// 16dp rounded white container matching Django WEA's horizontal-scroll ERP tables.
class DataTableCard extends StatelessWidget {
  final List<String> columns;
  final List<DataRow> rows;
  final double minWidth;

  const DataTableCard({
    super.key,
    required this.columns,
    required this.rows,
    this.minWidth = 720,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.slate200, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: minWidth),
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(AppColors.slate50),
            headingRowHeight: 42,
            dataRowMinHeight: 48,
            dataRowMaxHeight: 62,
            horizontalMargin: 12,
            columnSpacing: 16,
            dividerThickness: 1,
            headingTextStyle: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: AppColors.slate500,
            ),
            dataTextStyle: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppColors.slate800,
            ),
            columns: [
              for (final col in columns) DataColumn(label: Text(col)),
            ],
            rows: rows,
          ),
        ),
      ),
    );
  }
}
