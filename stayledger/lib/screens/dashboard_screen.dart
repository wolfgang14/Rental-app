import 'package:material_ui/material_ui.dart';

import '../services/app_store.dart';
import '../widgets/common.dart';

class DashboardScreen extends StatelessWidget {
  final AppStore store;
  final void Function(int tabIndex) onNavigateTab;
  final VoidCallback onOpenLeads;
  final VoidCallback onOpenComplaints;
  final VoidCallback onOpenOperations;
  final VoidCallback onOpenReports;
  final VoidCallback onOpenPrivacy;
  final VoidCallback onQuickAddTenant;
  final VoidCallback onQuickCollect;
  final VoidCallback onQuickExpense;
  final VoidCallback onQuickElectricity;

  const DashboardScreen({
    super.key,
    required this.store,
    required this.onNavigateTab,
    required this.onOpenLeads,
    required this.onOpenComplaints,
    required this.onOpenOperations,
    required this.onOpenReports,
    required this.onOpenPrivacy,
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
    final profit = collected - expenses;
    final pending = store.totalPendingDues;
    final overdue = store.totalOverdueDues;

    final prevDt = DateTime(DateTime.now().year, DateTime.now().month - 1, 1);
    final prevMk =
        '${prevDt.year.toString().padLeft(4, '0')}-${prevDt.month.toString().padLeft(2, '0')}';
    final prevCol = store.collectedForMonth(prevMk);
    final prevExp = store.expensesForMonth(prevMk);
    final chartMax = [collected, expenses, prevCol, prevExp, 1000.0]
        .reduce((a, b) => a > b ? a : b);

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
      if (store.kycPendingCount > 0)
        _AlertItem(
          Icons.badge_outlined,
          AppTheme.warning,
          'KYC Pending',
          '${store.kycPendingCount} tenant(s) awaiting verification',
          () => onNavigateTab(2),
        ),
      if (store.noticeRooms > 0)
        _AlertItem(
          Icons.logout_rounded,
          AppTheme.warning,
          'Under Notice',
          '${store.noticeRooms} room(s) freeing up soon',
          () => onNavigateTab(1),
        ),
      if (store.openComplaintsCount > 0)
        _AlertItem(
          Icons.build_circle_outlined,
          AppTheme.primary,
          'Open Complaints',
          '${store.openComplaintsCount} maintenance ticket(s)',
          onOpenComplaints,
        ),
      if (store.pendingFollowUpsCount > 0)
        _AlertItem(
          Icons.person_search_outlined,
          AppTheme.secondary,
          'Lead Follow-Ups',
          '${store.pendingFollowUpsCount} enquiry follow-up(s) due',
          onOpenLeads,
        ),
      if (store.pendingLateApprovalsCount > 0)
        _AlertItem(
          Icons.schedule_outlined,
          AppTheme.reserved,
          'Late Entry Requests',
          '${store.pendingLateApprovalsCount} gate request(s) pending',
          onOpenOperations,
        ),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
      children: [
        // Offline & Free Banner
        InkWell(
          onTap: onOpenPrivacy,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: AppTheme.secondary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                  color: AppTheme.secondary.withValues(alpha: 0.3)),
            ),
            child: const Row(
              children: [
                Icon(Icons.verified_user_outlined,
                    size: 18, color: AppTheme.secondary),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Local-First • Free & MIT Open Source • Optional Drive Backup',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.secondary,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right, size: 18, color: AppTheme.secondary),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Occupancy Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Occupancy Overview',
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.slate),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${store.occupancyRate.toStringAsFixed(0)}% Occupied',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => onNavigateTab(1),
                      icon: const Icon(Icons.grid_view_rounded, size: 16),
                      label: const Text('Floor Plan'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    height: 10,
                    child: Row(
                      children: [
                        if (store.totalRooms == 0)
                          Expanded(child: Container(color: const Color(0xFFE2E8F0)))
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
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    _dotStat(AppTheme.primary, '${store.occupiedRooms} Occupied'),
                    _dotStat(AppTheme.success, '${store.vacantRooms} Vacant'),
                    _dotStat(AppTheme.warning, '${store.noticeRooms} Notice'),
                    _dotStat(AppTheme.reserved, '${store.reservedRooms} Booked'),
                    _dotStat(AppTheme.slate, '${store.blockedRooms} Blocked'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Financial KPI Grid
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.48,
          children: [
            KpiCard(
              label: 'Collected (${monthLabel(mk).split(' ').first})',
              value: fmtMoney(collected),
              sub: 'of ${fmtMoney(expected)} billed',
              icon: Icons.payments_outlined,
              color: AppTheme.success,
              onTap: () => onNavigateTab(3),
            ),
            KpiCard(
              label: 'Pending Dues',
              value: fmtMoney(pending),
              sub: '${fmtMoney(overdue)} overdue',
              icon: Icons.pending_actions_outlined,
              color: overdue > 0 ? AppTheme.danger : AppTheme.warning,
              onTap: () => onNavigateTab(3),
            ),
            KpiCard(
              label: 'Expenses',
              value: fmtMoney(expenses),
              sub: monthLabel(mk),
              icon: Icons.receipt_long_outlined,
              color: AppTheme.warning,
              onTap: () => onNavigateTab(3),
            ),
            KpiCard(
              label: 'Net Profit',
              value: fmtMoney(profit),
              sub: profit >= 0 ? 'Cash surplus' : 'Cash deficit',
              icon: Icons.trending_up_rounded,
              color: profit >= 0 ? AppTheme.primary : AppTheme.danger,
              onTap: onOpenReports,
            ),
          ],
        ),

        const SectionHeader(title: 'Quick Actions'),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _quickChip(Icons.person_add_alt_1, 'Add Tenant', AppTheme.primary,
                  onQuickAddTenant),
              _quickChip(Icons.currency_rupee, 'Collect Rent', AppTheme.success,
                  onQuickCollect),
              _quickChip(Icons.electric_bolt, 'Meter Reading',
                  AppTheme.warning, onQuickElectricity),
              _quickChip(Icons.remove_circle_outline, 'Add Expense',
                  AppTheme.danger, onQuickExpense),
              _quickChip(Icons.build_outlined, 'Complaint', AppTheme.secondary,
                  onOpenComplaints),
              _quickChip(Icons.person_search_outlined, 'Leads',
                  AppTheme.reserved, onOpenLeads),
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
                    dense: true,
                    leading: CircleAvatar(
                      radius: 17,
                      backgroundColor: alerts[i].color.withValues(alpha: 0.12),
                      child:
                          Icon(alerts[i].icon, size: 18, color: alerts[i].color),
                    ),
                    title: Text(alerts[i].title,
                        style: const TextStyle(
                            fontSize: 13.5, fontWeight: FontWeight.w700)),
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

        SectionHeader(
          title: 'Cash Flow Comparison',
          actionLabel: 'Reports',
          onAction: onOpenReports,
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [
                    _dotStat(AppTheme.success, 'Collections'),
                    const SizedBox(width: 14),
                    _dotStat(AppTheme.danger, 'Expenses'),
                  ],
                ),
                const SizedBox(height: 8),
                SimpleBarPair(
                  label: monthLabel(prevMk),
                  first: prevCol,
                  second: prevExp,
                  maxVal: chartMax,
                ),
                SimpleBarPair(
                  label: monthLabel(mk),
                  first: collected,
                  second: expenses,
                  maxVal: chartMax,
                ),
              ],
            ),
          ),
        ),
      ],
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
          const SizedBox(width: 5),
          Text(label,
              style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }

  Widget _quickChip(
      IconData icon, String label, Color color, VoidCallback onTap) {
    return Builder(
      builder: (context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ActionChip(
          avatar: Icon(icon, size: 17, color: color),
          label: Text(label,
              style:
                  const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          backgroundColor: Theme.of(context).colorScheme.surface,
          side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
          onPressed: onTap,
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
