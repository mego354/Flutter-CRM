import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

enum AppSection {
  dashboard,
  inventory,
  sales,
  contacts,
  purchases,
  reports,
}

class QuickAddAction {
  final String label;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final VoidCallback onTap;

  const QuickAddAction({
    required this.label,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.onTap,
  });
}

/// Shared WEA ERP Mobile Shell:
/// - Sticky 64dp AppBar (menu + title on RTL start, refresh + EGP pill on RTL end)
/// - 288dp RTL Drawer with #27BEBE -> #2DD4BF brand badge & active #F0FDFD highlight
/// - Fixed 64dp 5-tab BottomNav: [الرئيسية, المخزون, المبيعات, العملاء, القائمة]
/// - 56x56dp #27BEBE FAB (bottom-left in RTL) opening rounded-t-3xl Quick-Add Sheet
class AppShell extends StatelessWidget {
  final String title;
  final AppSection currentSection;
  final Widget body;
  final ValueChanged<AppSection> onSelectSection;
  final VoidCallback onRefresh;
  final List<QuickAddAction> quickAddActions;

  const AppShell({
    super.key,
    required this.title,
    required this.currentSection,
    required this.body,
    required this.onSelectSection,
    required this.onRefresh,
    required this.quickAddActions,
  });

  int get _bottomNavIndex {
    switch (currentSection) {
      case AppSection.dashboard:
        return 0;
      case AppSection.inventory:
        return 1;
      case AppSection.sales:
        return 2;
      case AppSection.contacts:
        return 3;
      case AppSection.purchases:
      case AppSection.reports:
        return 4;
    }
  }

  void _showQuickAddSheet(BuildContext context) {
    showModalBottomSheet<void>(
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
              const Text(
                'إضافة سريعة',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.slate900,
                ),
              ),
              const SizedBox(height: 12),
              for (final action in quickAddActions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      action.onTap();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 11),
                      decoration: BoxDecoration(
                        color: AppColors.slate50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.slate200),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: action.iconBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(action.icon,
                                size: 20, color: action.iconColor),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              action.label,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.slate800,
                              ),
                            ),
                          ),
                          const Icon(Icons.chevron_left,
                              color: AppColors.slate400, size: 20),
                        ],
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('إلغاء'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scaffoldKey = GlobalKey<ScaffoldState>();

    return Scaffold(
      key: scaffoldKey,
      backgroundColor: AppColors.scaffoldBg,
      appBar: AppBar(
        toolbarHeight: 64,
        leading: IconButton(
          tooltip: 'القائمة',
          icon: const Icon(Icons.menu, color: AppColors.slate700),
          onPressed: () => scaffoldKey.currentState?.openDrawer(),
        ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'تحديث',
            icon: const Icon(Icons.refresh, color: AppColors.slate600),
            onPressed: onRefresh,
          ),
          Container(
            margin: const EdgeInsetsDirectional.only(end: 12),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.brand50,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: AppColors.brand200),
            ),
            child: const Text(
              'EGP',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: AppColors.brand700,
              ),
            ),
          ),
        ],
      ),
      drawer: Drawer(
        width: 288,
        backgroundColor: AppColors.surface,
        child: SafeArea(
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: const BoxDecoration(
                  border: Border(
                    bottom: BorderSide(color: AppColors.slate200),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [AppColors.brand500, AppColors.brand400],
                          begin: Alignment.topRight,
                          end: Alignment.bottomLeft,
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.medication_liquid,
                          color: Colors.white, size: 24),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'WEA Pharma ERP',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                              color: AppColors.slate900,
                            ),
                          ),
                          Text(
                            'النسخة المبسطة (أوفلاين)',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.slate500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(12),
                  children: [
                    _DrawerNavItem(
                      label: 'الرئيسية',
                      icon: Icons.home_outlined,
                      activeIcon: Icons.home,
                      active: currentSection == AppSection.dashboard,
                      onTap: () {
                        Navigator.of(context).pop();
                        onSelectSection(AppSection.dashboard);
                      },
                    ),
                    _DrawerNavItem(
                      label: 'المخزون والمنتجات والأذون',
                      icon: Icons.inventory_2_outlined,
                      activeIcon: Icons.inventory_2,
                      active: currentSection == AppSection.inventory,
                      onTap: () {
                        Navigator.of(context).pop();
                        onSelectSection(AppSection.inventory);
                      },
                    ),
                    _DrawerNavItem(
                      label: 'المبيعات والمرتجعات والتحصيل',
                      icon: Icons.receipt_long_outlined,
                      activeIcon: Icons.receipt_long,
                      active: currentSection == AppSection.sales,
                      onTap: () {
                        Navigator.of(context).pop();
                        onSelectSection(AppSection.sales);
                      },
                    ),
                    _DrawerNavItem(
                      label: 'المشتريات والمرتجعات والسداد',
                      icon: Icons.shopping_cart_outlined,
                      activeIcon: Icons.shopping_cart,
                      active: currentSection == AppSection.purchases,
                      onTap: () {
                        Navigator.of(context).pop();
                        onSelectSection(AppSection.purchases);
                      },
                    ),
                    _DrawerNavItem(
                      label: 'جهات الاتصال (العملاء والموردون)',
                      icon: Icons.contacts_outlined,
                      activeIcon: Icons.contacts,
                      active: currentSection == AppSection.contacts,
                      onTap: () {
                        Navigator.of(context).pop();
                        onSelectSection(AppSection.contacts);
                      },
                    ),
                    _DrawerNavItem(
                      label: 'التقارير والملخصات',
                      icon: Icons.bar_chart_outlined,
                      activeIcon: Icons.bar_chart,
                      active: currentSection == AppSection.reports,
                      onTap: () {
                        Navigator.of(context).pop();
                        onSelectSection(AppSection.reports);
                      },
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(
                  color: AppColors.slate50,
                  border: Border(
                    top: BorderSide(color: AppColors.slate200),
                  ),
                ),
                child: const Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: AppColors.brand100,
                      child: Icon(Icons.person,
                          size: 18, color: AppColors.brand700),
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'المستخدم الرئيسي',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: AppColors.slate800,
                            ),
                          ),
                          Text(
                            'تخزين محلي SQLite • EGP',
                            style: TextStyle(
                              fontSize: 10,
                              color: AppColors.slate500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: body,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: SizedBox(
        width: 56,
        height: 56,
        child: FloatingActionButton(
          onPressed: () => _showQuickAddSheet(context),
          tooltip: 'إضافة سريعة',
          backgroundColor: AppColors.brand500,
          foregroundColor: Colors.white,
          elevation: 6,
          shape: const CircleBorder(),
          child: const Icon(Icons.add, size: 28),
        ),
      ),
      bottomNavigationBar: Container(
        height: 64,
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(
            top: BorderSide(color: AppColors.slate200, width: 1),
          ),
        ),
        child: Row(
          children: [
            _BottomNavTab(
              label: 'الرئيسية',
              icon: Icons.home_outlined,
              activeIcon: Icons.home,
              active: _bottomNavIndex == 0,
              onTap: () => onSelectSection(AppSection.dashboard),
            ),
            _BottomNavTab(
              label: 'المخزون',
              icon: Icons.inventory_2_outlined,
              activeIcon: Icons.inventory_2,
              active: _bottomNavIndex == 1,
              onTap: () => onSelectSection(AppSection.inventory),
            ),
            _BottomNavTab(
              label: 'المبيعات',
              icon: Icons.receipt_long_outlined,
              activeIcon: Icons.receipt_long,
              active: _bottomNavIndex == 2,
              onTap: () => onSelectSection(AppSection.sales),
            ),
            _BottomNavTab(
              label: 'العملاء',
              icon: Icons.contacts_outlined,
              activeIcon: Icons.contacts,
              active: _bottomNavIndex == 3,
              onTap: () => onSelectSection(AppSection.contacts),
            ),
            _BottomNavTab(
              label: 'القائمة',
              icon: Icons.menu,
              activeIcon: Icons.menu,
              active: _bottomNavIndex == 4,
              onTap: () => scaffoldKey.currentState?.openDrawer(),
            ),
          ],
        ),
      ),
    );
  }
}

class _DrawerNavItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool active;
  final VoidCallback onTap;

  const _DrawerNavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: active ? AppColors.brand50 : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: active
                  ? Border.all(color: AppColors.brand200, width: 1)
                  : null,
            ),
            child: Row(
              children: [
                Icon(
                  active ? activeIcon : icon,
                  size: 20,
                  color: active ? AppColors.brand600 : AppColors.slate500,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      color: active ? AppColors.brand700 : AppColors.slate700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomNavTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool active;
  final VoidCallback onTap;

  const _BottomNavTab({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.brand600 : AppColors.slate500;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(active ? activeIcon : icon, size: 22, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
