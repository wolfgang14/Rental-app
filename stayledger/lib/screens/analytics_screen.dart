import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/app_store.dart';
import '../widgets/common.dart';

/// Dedicated top-level Analytics tab showing property-filterable revenue vs.
/// expense breakdown, occupancy metrics, overdue aging, and collection trends.
class AnalyticsScreen extends StatelessWidget {
  final AppStore store;
  const AnalyticsScreen({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    final todayStr = todayIso();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final mk = currentMonthKey();

    final collectedThisMonth = store.collectedForMonth(mk);
    final expensesThisMonth = store.expensesForMonth(mk);
    final expectedThisMonth = store.expectedForMonth(mk);
    final netThisMonth = collectedThisMonth - expensesThisMonth;
    final collectionRate = expectedThisMonth <= 0
        ? 0.0
        : (collectedThisMonth / expectedThisMonth * 100).clamp(0, 100);

    // 6-month revenue vs. expense trend (oldest -> newest)
    final trendMonths = <String>[
      for (var i = 5; i >= 0; i--)
        formatMonthKey(DateTime(now.year, now.month - i, 1)),
    ];
    double trendMax = 1000.0;
    final trendData = <(String mk, double col, double exp)>[];
    for (final m in trendMonths) {
      final col = store.collectedForMonth(m);
      final exp = store.expensesForMonth(m);
      if (col > trendMax) trendMax = col;
      if (exp > trendMax) trendMax = exp;
      trendData.add((m, col, exp));
    }

    // Overdue aging buckets
    double bucket1to7 = 0;
    double bucket8to30 = 0;
    double bucket31to60 = 0;
    double bucket60Plus = 0;
    int overdueCount = 0;
    for (final d in store.visibleDues) {
      if (d.balance <= 0.01) continue;
      if (d.statusAt(todayStr) != 'overdue') continue;
      final dueDt = DateTime.tryParse(d.dueDate);
      if (dueDt == null) continue;
      final daysLate =
          today.difference(DateTime(dueDt.year, dueDt.month, dueDt.day)).inDays;
      if (daysLate <= 0) continue;
      overdueCount++;
      if (daysLate <= 7) {
        bucket1to7 += d.balance;
      } else if (daysLate <= 30) {
        bucket8to30 += d.balance;
      } else if (daysLate <= 60) {
        bucket31to60 += d.balance;
      } else {
        bucket60Plus += d.balance;
      }
    }
    final totalOverdue =
        bucket1to7 + bucket8to30 + bucket31to60 + bucket60Plus;

    // Expense breakdown by category (all visible expenses)
    final expByCat = <String, double>{};
    for (final e in store.visibleExpenses) {
      expByCat[e.category] = (expByCat[e.category] ?? 0) + e.amount;
    }
    final totalExpAll = expByCat.values.fold(0.0, (a, b) => a + b);

    // Collections by payment mode (all visible payments)
    final colByMode = <String, double>{};
    for (final p in store.visiblePayments) {
      colByMode[p.mode] = (colByMode[p.mode] ?? 0) + p.amount;
    }
    final totalColAll = colByMode.values.fold(0.0, (a, b) => a + b);

    return ListView(
      padding: EdgeInsets.fromLTRB(
          14, 10, 14, MediaQuery.paddingOf(context).bottom + 24),
      children: [
        // Property quick-filter chips
        if (store.data.properties.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: const Text('All Properties',
                        style: TextStyle(fontSize: 12)),
                    selected: store.selectedPropertyId == null,
                    onSelected: (_) => store.selectProperty(null),
                  ),
                ),
                for (final p in store.data.properties)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(p.name, style: const TextStyle(fontSize: 12)),
                      selected: store.selectedPropertyId == p.id,
                      onSelected: (_) => store.selectProperty(p.id),
                    ),
                  ),
              ],
            ),
          ),

        // KPI Summary Grid
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.48,
          children: [
            KpiCard(
              label: 'Revenue (${monthLabel(mk).split(' ').first})',
              value: fmtMoney(collectedThisMonth),
              sub: '${collectionRate.toStringAsFixed(0)}% of ${fmtMoney(expectedThisMonth)}',
              icon: Icons.trending_up_rounded,
              color: AppTheme.success,
            ),
            KpiCard(
              label: 'Expenses',
              value: fmtMoney(expensesThisMonth),
              sub: monthLabel(mk),
              icon: Icons.receipt_long_outlined,
              color: AppTheme.warning,
            ),
            KpiCard(
              label: 'Net Profit',
              value: fmtMoney(netThisMonth),
              sub: netThisMonth >= 0 ? 'Cash surplus' : 'Cash deficit',
              icon: Icons.account_balance_outlined,
              color: netThisMonth >= 0 ? AppTheme.primary : AppTheme.danger,
            ),
            KpiCard(
              label: 'Occupancy',
              value: '${store.occupancyRate.toStringAsFixed(0)}%',
              sub: '${store.occupiedRooms + store.noticeRooms}/${store.totalRooms} rooms filled',
              icon: Icons.grid_view_rounded,
              color: AppTheme.secondary,
            ),
          ],
        ),

        // Occupancy Breakdown
        const SectionHeader(title: 'Occupancy Metrics'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    height: 12,
                    child: Row(
                      children: [
                        if (store.totalRooms == 0)
                          Expanded(
                              child: Container(color: const Color(0xFFE2E8F0)))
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
                  spacing: 14,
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

        // 6-Month Collection vs Expense Trend
        const SectionHeader(title: '6-Month Revenue vs. Expenses'),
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
                for (final row in trendData)
                  SimpleBarPair(
                    label: monthLabel(row.$1),
                    first: row.$2,
                    second: row.$3,
                    maxVal: trendMax,
                  ),
              ],
            ),
          ),
        ),

        // Overdue Aging
        SectionHeader(
          title: 'Overdue Aging ($overdueCount item${overdueCount == 1 ? '' : 's'})',
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: totalOverdue <= 0.01
                ? const Row(
                    children: [
                      Icon(Icons.check_circle_outline,
                          color: AppTheme.success, size: 20),
                      SizedBox(width: 8),
                      Text('No overdue dues right now.',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                    ],
                  )
                : Column(
                    children: [
                      _ratioRow('1–7 days', bucket1to7, totalOverdue,
                          AppTheme.warning),
                      _ratioRow('8–30 days', bucket8to30, totalOverdue,
                          const Color(0xFFEA580C)),
                      _ratioRow('31–60 days', bucket31to60, totalOverdue,
                          AppTheme.danger),
                      _ratioRow('60+ days', bucket60Plus, totalOverdue,
                          const Color(0xFF991B1B)),
                    ],
                  ),
          ),
        ),

        // Collections by Mode
        const SectionHeader(title: 'Collections by Payment Mode'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: colByMode.isEmpty
                ? const Text('No payment records yet.')
                : Column(
                    children: [
                      for (final e in colByMode.entries)
                        _ratioRow(e.key, e.value, totalColAll, AppTheme.success),
                    ],
                  ),
          ),
        ),

        // Expenses by Category
        const SectionHeader(title: 'Expenses by Category'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: expByCat.isEmpty
                ? const Text('No expense records yet.')
                : Column(
                    children: [
                      for (final e in expByCat.entries)
                        _ratioRow(e.key, e.value, totalExpAll, AppTheme.danger),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  Widget _dotStat(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: AppTheme.slate,
          ),
        ),
      ],
    );
  }

  Widget _ratioRow(String label, double val, double total, Color color) {
    final pct = total <= 0 ? 0.0 : (val / total);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: pct.clamp(0, 1),
                minHeight: 8,
                color: color,
                backgroundColor: const Color(0xFFE2E8F0),
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 72,
            child: Text(
              fmtMoney(val),
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
