import 'package:material_ui/material_ui.dart';

import '../services/analytics_data.dart';
import '../services/app_store.dart';
import '../services/dues_outlook.dart';
import '../widgets/common.dart';

class DashboardScreen extends StatelessWidget {
  final AppStore store;
  final void Function(int tabIndex) onNavigateTab;
  final VoidCallback onOpenReports;
  final VoidCallback onOpenProfit;
  final VoidCallback onOpenExpenses;
  final VoidCallback onOpenDueSoon;
  final VoidCallback onQuickAddTenant;
  final VoidCallback onQuickCollect;
  final VoidCallback onQuickExpense;
  final VoidCallback onQuickElectricity;

  const DashboardScreen({
    super.key,
    required this.store,
    required this.onNavigateTab,
    required this.onOpenReports,
    required this.onOpenProfit,
    required this.onOpenExpenses,
    required this.onOpenDueSoon,
    required this.onQuickAddTenant,
    required this.onQuickCollect,
    required this.onQuickExpense,
    required this.onQuickElectricity,
  });

  @override
  Widget build(BuildContext context) {
    final mk = currentMonthKey();
    final expected = store.expectedForMonth(mk);
    final collected = store.collectedForMonth(mk);
    final expenses = store.expensesForMonth(mk);
    final totals = CollectionTotals.compute(
      store,
      propertyId: store.selectedPropertyId,
    );
    final profit = totals.monthCollected - totals.monthExpenses;
    final pending = dueLaterThisMonth(store,
            propertyId: store.selectedPropertyId)
        .where((d) => !d.isElectricity)
        .fold(0.0, (a, b) => a + b.balance);
    final overdue = store.totalOverdueDues;

    final upcomingAlerts = store.upcomingDueAlerts(withinDays: 7);
    final soonAlerts = upcomingAlerts.where((a) => !a.isOverdue).toList();

    final alerts = <_AlertItem>[
      if (overdue > 0)
        _AlertItem(
          Icons.warning_amber_rounded,
          AppTheme.danger,
          'Overdue Dues',
          '${fmtMoney(overdue)} past due date',
          () => onNavigateTab(3),
        ),
      if (soonAlerts.isNotEmpty)
        _AlertItem(
          Icons.event_note_outlined,
          AppTheme.primary,
          'Upcoming Dues',
          '${soonAlerts.length} tenant(s) due within 7 days (next: ${shortDate(soonAlerts.first.dueDate)})',
          () => onNavigateTab(3),
        ),
      if (store.noticeRooms > 0)
        _AlertItem(
          Icons.logout_rounded,
          AppTheme.warning,
          'Under Notice',
          '${store.noticeRooms} room(s) freeing up soon',
          () => onNavigateTab(1),
        ),
    ];

    final muted = Theme.of(context).colorScheme.onSurfaceVariant;

    return ListView(
      padding: EdgeInsets.fromLTRB(
          16, 4, 16, MediaQuery.paddingOf(context).bottom + 24),
      children: [
        _heroCard(mk, collected, expected, pending, overdue),
        const SizedBox(height: 12),

        // Occupancy Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Occupancy Overview',
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: muted),
                          ),
                          Text(
                            '${store.occupancyRate.toStringAsFixed(0)}% Occupied',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => onNavigateTab(1),
                      child: const Text('Floor Plan'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    height: 10,
                    child: Row(
                      children: [
                        if (store.totalRooms == 0)
                          Expanded(
                              child: Container(
                                  color: AppTheme.slate.withValues(alpha: 0.2)))
                        else ...[
                          if (store.occupiedRooms > 0)
                            Expanded(
                                flex: store.occupiedRooms,
                                child: Container(color: AppTheme.primary)),
                          if (store.noticeRooms > 0)
                            Expanded(
                                flex: store.noticeRooms,
                                child: Container(color: AppTheme.warning)),
                          if (store.reservedRooms > 0)
                            Expanded(
                                flex: store.reservedRooms,
                                child: Container(color: AppTheme.reserved)),
                          if (store.vacantRooms > 0)
                            Expanded(
                                flex: store.vacantRooms,
                                child: Container(color: AppTheme.success)),
                          if (store.blockedRooms > 0)
                            Expanded(
                                flex: store.blockedRooms,
                                child: Container(color: AppTheme.slate)),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    _dotStat(AppTheme.primary, '${store.occupiedRooms} Occupied'),
                    _dotStat(AppTheme.success, '${store.vacantRooms} Vacant'),
                    if (store.noticeRooms > 0)
                      _dotStat(AppTheme.warning, '${store.noticeRooms} Notice'),
                    if (store.reservedRooms > 0)
                      _dotStat(
                          AppTheme.reserved, '${store.reservedRooms} Booked'),
                    if (store.blockedRooms > 0)
                      _dotStat(AppTheme.slate, '${store.blockedRooms} Blocked'),
                  ],
                ),
              ],
            ),
          ),
        ),

        const SectionHeader(title: 'Quick Actions'),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _quickAction(Icons.person_add_alt_1, 'Add Tenant', AppTheme.primary,
                onQuickAddTenant),
            _quickAction(Icons.currency_rupee, 'Collect Rent',
                AppTheme.success, onQuickCollect),
            _quickAction(Icons.electric_bolt, 'Meter Reading',
                AppTheme.warning, onQuickElectricity),
            _quickAction(Icons.receipt_long_outlined, 'Add Expense',
                AppTheme.danger, onQuickExpense),
          ],
        ),

        SectionHeader(
          title: 'This Month',
          actionLabel: 'Reports',
          onAction: onOpenReports,
        ),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: KpiCard(
                  label: 'Expenses',
                  value: fmtMoney(expenses),
                  icon: Icons.receipt_long_outlined,
                  color: AppTheme.warning,
                  onTap: onOpenExpenses,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: KpiCard(
                  label: 'Net Profit',
                  value: fmtMoney(profit),
                  icon: Icons.trending_up_rounded,
                  color: profit >= 0 ? AppTheme.success : AppTheme.danger,
                  onTap: onOpenProfit,
                ),
              ),
            ],
          ),
        ),

        if (alerts.isNotEmpty) ...[
          const SectionHeader(title: 'Needs Attention'),
          Card(
            child: Column(
              children: [
                for (var i = 0; i < alerts.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    leading: CircleAvatar(
                      radius: 19,
                      backgroundColor: alerts[i].color.withValues(alpha: 0.12),
                      child:
                          Icon(alerts[i].icon, size: 19, color: alerts[i].color),
                    ),
                    title: Text(alerts[i].title,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700)),
                    subtitle: Text(alerts[i].subtitle,
                        style: const TextStyle(fontSize: 12)),
                    trailing: const Icon(Icons.chevron_right, size: 18),
                    onTap: alerts[i].onTap,
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _heroCard(String mk, double collected, double expected, double pending,
      double overdue) {
    const soft = Color(0xCCFFFFFF);
    final progress =
        expected <= 0 ? 0.0 : (collected / expected).clamp(0.0, 1.0).toDouble();
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => onNavigateTab(3),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Collected in ${monthLabel(mk)}',
                    style: const TextStyle(
                        color: soft,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
                Text(fmtMoney(collected),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1)),
                Text('of ${fmtMoney(expected)} billed',
                    style: const TextStyle(color: soft, fontSize: 12)),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 8,
                    color: Colors.white,
                    backgroundColor: const Color(0x33FFFFFF),
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 20,
                  runSpacing: 4,
                  children: [
                    InkWell(
                      onTap: onOpenDueSoon,
                      child: Text('Due this month ${fmtMoney(pending)} ›',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700)),
                    ),
                    Text('Overdue ${fmtMoney(overdue)}',
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w700)),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dotStat(Color color, String label) {
    return Builder(
      builder: (context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(label,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }

  Widget _quickAction(
      IconData icon, String label, Color color, VoidCallback onTap) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          child: Column(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                style:
                    const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AlertItem {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _AlertItem(this.icon, this.color, this.title, this.subtitle, this.onTap);
}
