import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/app_store.dart';
import '../services/overdue_alerts.dart';
import '../widgets/common.dart';
import 'analytics_screen.dart';
import 'dashboard_screen.dart';
import 'electricity_screen.dart';
import 'money_screen.dart';
import 'more_screen.dart';
import 'net_profit_screen.dart';
import 'people_screen.dart';
import 'reports_screen.dart';
import 'rooms_screen.dart';
import 'tenant_detail_screen.dart';

class HomeShell extends StatefulWidget {
  final AppStore store;
  const HomeShell({super.key, required this.store});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;
  final _moneyTab = ValueNotifier<int?>(null);

  void _openMoney(int tab) {
    setState(() => _index = 3);
    _moneyTab.value = tab;
  }

  void _syncAlerts() {
    if (widget.store.loaded) OverdueAlerts.sync(widget.store);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.store.addListener(_syncAlerts);
    _syncAlerts();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.store.removeListener(_syncAlerts);
    _moneyTab.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _syncAlerts();
    if (state == AppLifecycleState.paused) {
      widget.store.onAppPaused();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final store = widget.store;

        if (!store.loaded) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        void openTenant(Tenant t) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => TenantDetailScreen(store: store, tenantId: t.id),
            ),
          );
        }

        final pages = [
          DashboardScreen(
            store: store,
            onNavigateTab: (i) => setState(() => _index = i),
            onOpenReports: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => ReportsScreen(store: store)),
            ),
            onOpenExpenses: () => _openMoney(MoneyScreen.expensesTab),
            onOpenDueSoon: () => _openMoney(MoneyScreen.dueSoonTab),
            onOpenProfit: () => Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => NetProfitScreen(store: store)),
            ),
            onQuickAddTenant: () => showTenantOnboardingSheet(context, store),
            onQuickCollect: () => showCollectPaymentSheet(context, store),
            onQuickExpense: () => showAddExpenseSheet(context, store),
            onQuickElectricity: () =>
                showRecordElectricityBillSheet(context, store),
          ),
          RoomsScreen(
            store: store,
            onAllotBed: (bedId) => showTenantOnboardingSheet(
              context,
              store,
              preselectedBedId: bedId,
            ),
            onOpenTenant: openTenant,
          ),
          PeopleScreen(
            store: store,
            onOpenTenant: openTenant,
          ),
          MoneyScreen(store: store, tabRequest: _moneyTab),
          ElectricityScreen(store: store),
        ];

        final selectedPropLabel = store.selectedPropertyId == null
            ? 'All Properties (${store.data.properties.length})'
            : store.propertyName(store.selectedPropertyId!);

        return Scaffold(
          appBar: AppBar(
            title: const Text(
              'StayLedger',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              PopupMenuButton<String?>(
                tooltip: 'Switch Property',
                onSelected: (v) =>
                    store.selectProperty(v == '__all__' ? null : v),
                itemBuilder: (_) => [
                  const PopupMenuItem(
                    value: '__all__',
                    child: Text('All Properties'),
                  ),
                  for (final p in store.data.properties)
                    PopupMenuItem(value: p.id, child: Text(p.name)),
                ],
                child: Container(
                  margin: const EdgeInsets.only(right: 4),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 112),
                        child: Text(
                          selectedPropLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primary,
                          ),
                        ),
                      ),
                      const Icon(Icons.arrow_drop_down,
                          size: 18, color: AppTheme.primary),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Analytics',
                icon: const Icon(Icons.insights_outlined),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (routeContext) => Scaffold(
                      appBar: AppBar(title: const Text('Analytics')),
                      body: AnimatedBuilder(
                        animation: store,
                        builder: (_, _) => AnalyticsScreen(
                          store: store,
                          onOpenOverdueDues: () {
                            Navigator.pop(routeContext);
                            setState(() => _index = 3);
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Settings & More',
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('More')),
                      body: MoreScreen(store: store),
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: IndexedStack(index: _index, children: pages),
          bottomNavigationBar: SafeArea(
            top: false,
            child: NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  selectedIcon: Icon(Icons.dashboard),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.grid_view_outlined),
                  selectedIcon: Icon(Icons.grid_view_rounded),
                  label: 'Rooms',
                ),
                NavigationDestination(
                  icon: Icon(Icons.people_outline),
                  selectedIcon: Icon(Icons.people),
                  label: 'People',
                ),
                NavigationDestination(
                  icon: Icon(Icons.account_balance_wallet_outlined),
                  selectedIcon: Icon(Icons.account_balance_wallet),
                  label: 'Money',
                ),
                NavigationDestination(
                  icon: Icon(Icons.electric_bolt_outlined),
                  selectedIcon: Icon(Icons.electric_bolt),
                  label: 'Electricity',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
