import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'db/seed_data.dart';
import 'features/auth/login_screen.dart';
import 'features/contacts/contact_form_screen.dart';
import 'features/contacts/contacts_list_screen.dart';
import 'features/dashboard/dashboard_screen.dart';
import 'features/inventory/inventory_screen.dart';
import 'features/inventory/memo_form_screen.dart';
import 'features/purchases/purchase_form_screen.dart';
import 'features/purchases/purchases_list_screen.dart';
import 'features/reports/reports_hub_screen.dart';
import 'features/sales/sales_form_screen.dart';
import 'features/sales/sales_list_screen.dart';
import 'features/visits/visits_screen.dart';
import 'services/auth_service.dart';
import 'services/sync_service.dart';
import 'theme/app_theme.dart';
import 'widgets/app_shell.dart';
import 'widgets/app_toast.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const WeaErpApp());
}

class WeaErpApp extends StatelessWidget {
  const WeaErpApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'WEA Field Sales',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: AppTheme.buildLightTheme(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const _RootGate(),
    );
  }
}

class _RootGate extends StatefulWidget {
  const _RootGate();

  @override
  State<_RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<_RootGate> {
  RepProfile? _user;
  bool _checkingSession = true;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final user = await AuthService.instance.loadSession();
    if (!mounted) return;
    setState(() {
      _user = user;
      _checkingSession = false;
    });
  }

  Future<void> _handleLogout() async {
    await AuthService.instance.logout();
    if (!mounted) return;
    setState(() => _user = null);
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingSession) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: AppColors.brand500),
        ),
      );
    }

    if (_user == null) {
      return LoginScreen(
        onAuthenticated: (profile) => setState(() => _user = profile),
      );
    }

    return _HomeHost(
      user: _user!,
      onLogout: _handleLogout,
    );
  }
}

class _HomeHost extends StatefulWidget {
  final RepProfile user;
  final VoidCallback onLogout;

  const _HomeHost({required this.user, required this.onLogout});

  @override
  State<_HomeHost> createState() => _HomeHostState();
}

class _HomeHostState extends State<_HomeHost> {
  AppSection _section = AppSection.dashboard;
  int _refreshNonce = 0;
  bool _initializing = true;
  String? _initError;

  @override
  void initState() {
    super.initState();
    _initDatabase();
  }

  Future<void> _initDatabase() async {
    setState(() {
      _initializing = true;
      _initError = null;
    });
    try {
      await seedInitialDataIfEmpty();
      await SyncService.instance.initialize();
      if (!widget.user.isOfflineMode) {
        // Trigger background sync on launch when logged into Django backend
        SyncService.instance.syncNow(silent: true).then((_) {
          if (mounted) _triggerRefresh();
        });
      }
      if (!mounted) return;
      setState(() => _initializing = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _initializing = false;
        _initError = e.toString();
      });
    }
  }

  String get _title {
    switch (_section) {
      case AppSection.dashboard:
        return 'WEA Field Sales';
      case AppSection.visits:
        return 'الزيارات وخط السير';
      case AppSection.inventory:
        return 'المخزون والمنتجات';
      case AppSection.sales:
        return 'المبيعات';
      case AppSection.purchases:
        return 'المشتريات';
      case AppSection.contacts:
        return 'جهات الاتصال';
      case AppSection.reports:
        return 'التقارير';
    }
  }

  void _triggerRefresh() {
    setState(() => _refreshNonce++);
  }

  Future<void> _handleManualSync() async {
    final result = await SyncService.instance.syncNow();
    if (!mounted) return;
    if (result.success) {
      AppToast.success(context, result.message);
      _triggerRefresh();
    } else {
      AppToast.error(context, result.message);
    }
  }

  Future<void> _pushAndRefresh(Widget screen) async {
    final res = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => screen),
    );
    if (res == true) _triggerRefresh();
  }

  Widget _buildBody() {
    if (_initializing) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: AppColors.brand500),
            SizedBox(height: 12),
            Text(
              'جاري تهيئة قاعدة البيانات...',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.slate600,
              ),
            ),
          ],
        ),
      );
    }

    if (_initError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline,
                  size: 44, color: AppColors.deleteRed),
              const SizedBox(height: 10),
              const Text(
                'تعذر تهيئة قاعدة البيانات المحلية',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                _initError!,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: AppColors.slate600),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _initDatabase,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      );
    }

    final key = ValueKey('${_section.name}_$_refreshNonce');
    switch (_section) {
      case AppSection.dashboard:
        return DashboardScreen(
          key: key,
          onOpenInventory: () =>
              setState(() => _section = AppSection.inventory),
          onOpenSales: () => setState(() => _section = AppSection.sales),
          onOpenPurchases: () =>
              setState(() => _section = AppSection.purchases),
        );
      case AppSection.visits:
        return VisitsScreen(key: key);
      case AppSection.inventory:
        return InventoryScreen(key: key);
      case AppSection.sales:
        return SalesListScreen(key: key);
      case AppSection.purchases:
        return PurchasesListScreen(key: key);
      case AppSection.contacts:
        return ContactsListScreen(key: key);
      case AppSection.reports:
        return ReportsHubScreen(key: key);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      title: _title,
      currentSection: _section,
      currentUser: widget.user,
      body: _buildBody(),
      onSelectSection: (s) => setState(() => _section = s),
      onRefresh: _initError != null ? _initDatabase : _triggerRefresh,
      onSync: _handleManualSync,
      onLogout: widget.onLogout,
      quickAddActions: [
        QuickAddAction(
          label: 'فاتورة مبيعات جديدة',
          icon: Icons.receipt_long_outlined,
          iconBg: AppColors.brand50,
          iconColor: AppColors.brand600,
          onTap: () => _pushAndRefresh(const SalesFormScreen()),
        ),
        QuickAddAction(
          label: 'تسجيل وصول زيارة (GPS)',
          icon: Icons.pin_drop_outlined,
          iconBg: AppColors.successBg,
          iconColor: AppColors.successText,
          onTap: () => setState(() => _section = AppSection.visits),
        ),
        QuickAddAction(
          label: 'فاتورة مشتريات جديدة',
          icon: Icons.shopping_cart_outlined,
          iconBg: AppColors.infoBg,
          iconColor: AppColors.infoText,
          onTap: () => _pushAndRefresh(const PurchaseFormScreen()),
        ),
        QuickAddAction(
          label: 'إذن مخزني جديد',
          icon: Icons.swap_vert,
          iconBg: AppColors.warningBg,
          iconColor: AppColors.warningText,
          onTap: () => _pushAndRefresh(const MemoFormScreen()),
        ),
        QuickAddAction(
          label: 'جهة اتصال جديدة',
          icon: Icons.person_add_alt_1_outlined,
          iconBg: AppColors.purpleBg,
          iconColor: AppColors.purpleText,
          onTap: () => _pushAndRefresh(const ContactFormScreen()),
        ),
      ],
    );
  }
}
