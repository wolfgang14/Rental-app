import 'package:material_ui/material_ui.dart';

import '../services/analytics_data.dart';
import '../services/app_store.dart';
import '../widgets/analytics_charts.dart';
import '../widgets/common.dart';

/// Dedicated top-level Analytics tab featuring pure-Flutter CustomPainter
/// charts, timeframe/property filters, NOI summary, overdue aging, and
/// property-wise / expense-category drill-downs.
class AnalyticsScreen extends StatefulWidget {
  final AppStore store;
  final VoidCallback? onOpenOverdueDues;

  const AnalyticsScreen({
    super.key,
    required this.store,
    this.onOpenOverdueDues,
  });

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  AnalyticsTimeframe _timeframe = AnalyticsTimeframe.last6Months;
  int? _selectedBarIndex;
  bool _showBeds = false;
  int? _year;

  void _openFilterSheet(BuildContext context, AppStore store) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: StatefulBuilder(
            builder: (ctx, setSheetState) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Filter Analytics',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Timeframe',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final tf in AnalyticsTimeframe.values)
                      ChoiceChip(
                        label: Text(tf.label,
                            style: const TextStyle(fontSize: 12)),
                        selected: _timeframe == tf,
                        onSelected: (_) {
                          setState(() {
                            _timeframe = tf;
                            _selectedBarIndex = null;
                          });
                          setSheetState(() {});
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                const Text(
                  'Property',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('All Properties',
                          style: TextStyle(fontSize: 12)),
                      selected: store.selectedPropertyId == null,
                      onSelected: (_) {
                        store.selectProperty(null);
                        setState(() => _selectedBarIndex = null);
                        setSheetState(() {});
                      },
                    ),
                    for (final p in store.data.properties)
                      ChoiceChip(
                        label: Text(p.name,
                            style: const TextStyle(fontSize: 12)),
                        selected: store.selectedPropertyId == p.id,
                        onSelected: (_) {
                          store.selectProperty(p.id);
                          setState(() => _selectedBarIndex = null);
                          setSheetState(() {});
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Apply Filters'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final snap = AnalyticsSnapshot.compute(
      store,
      timeframe: _timeframe,
      propertyId: store.selectedPropertyId,
    );

    final totals = CollectionTotals.compute(
      store,
      propertyId: store.selectedPropertyId,
    );
    // Early in January the current year is nearly empty, so open on the last
    // year that has data. The user can still pick any year.
    final defaultYear = totals.years.firstWhere(
      (y) =>
          (y.year != DateTime.now().year || DateTime.now().month > 1) &&
          (y.collected > 0 || y.expenses > 0),
      orElse: () => totals.years.first,
    );
    final year = totals.years.firstWhere(
      (y) => y.year == _year,
      orElse: () => defaultYear,
    );

    final bottomPad = MediaQuery.paddingOf(context).bottom + 24;
    final hasBeds = snap.totalBeds > 0;
    final useBeds = _showBeds && hasBeds;
    final occRate = useBeds ? snap.bedOccupancyRate : snap.roomOccupancyRate;
    final occCount = useBeds ? snap.occupiedBeds : snap.occupiedRooms;
    final notCount = useBeds ? snap.noticeBeds : snap.noticeRooms;
    final vacCount = useBeds ? snap.vacantBeds : snap.vacantRooms;
    final resCount = useBeds ? snap.reservedBeds : snap.reservedRooms;
    final blkCount = useBeds ? snap.blockedBeds : snap.blockedRooms;
    final totalUnits = useBeds ? snap.totalBeds : snap.totalRooms;
    final unitWord = useBeds ? 'beds' : 'rooms';

    final selectedPropName = store.selectedPropertyId == null
        ? 'All Properties'
        : store.propertyName(store.selectedPropertyId!);

    return SafeArea(
      top: false,
      child: ListView(
        padding: EdgeInsets.fromLTRB(14, 10, 14, bottomPad),
        children: [
          // Property quick-filter chips (when multiple properties exist)
          if (store.data.properties.length > 1)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(top: 6, bottom: 8),
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: const Text('All Properties',
                          style: TextStyle(fontSize: 11.5)),
                      visualDensity: VisualDensity.compact,
                      selected: store.selectedPropertyId == null,
                      onSelected: (_) => setState(() {
                        store.selectProperty(null);
                        _selectedBarIndex = null;
                      }),
                    ),
                  ),
                  for (final p in store.data.properties)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(p.name,
                            style: const TextStyle(fontSize: 11.5)),
                        visualDensity: VisualDensity.compact,
                        selected: store.selectedPropertyId == p.id,
                        onSelected: (_) => setState(() {
                          store.selectProperty(p.id);
                          _selectedBarIndex = null;
                        }),
                      ),
                    ),
                ],
              ),
            )
          else
            const SizedBox(height: 8),

          ..._totalsSection(totals, year),

          const SectionHeader(title: 'Period Analysis'),
          // Timeframe & Filter bar
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final tf in AnalyticsTimeframe.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(
                              tf.label,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                            visualDensity: VisualDensity.compact,
                            selected: _timeframe == tf,
                            onSelected: (_) => setState(() {
                              _timeframe = tf;
                              _selectedBarIndex = null;
                            }),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton.filledTonal(
                tooltip: 'Filter Analytics',
                icon: const Icon(Icons.tune_rounded, size: 20),
                onPressed: () => _openFilterSheet(context, store),
              ),
            ],
          ),

          // 1. Net Operating Income (NOI) Summary Card
          const SectionHeader(title: 'Net Operating Income (NOI) Summary'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          '$selectedPropName • ${_timeframe.label}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.slate,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: (snap.netCashFlow >= 0
                                  ? kEmeraldColor
                                  : kCoralColor)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${snap.collectionEfficiencyPct.toStringAsFixed(0)}% efficiency',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: snap.netCashFlow >= 0
                                ? kEmeraldColor
                                : kCoralColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _noiRow('Gross Billed Rent', fmtMoney(snap.grossBilled)),
                  _noiRow(
                    'Actual Collected',
                    fmtMoney(snap.actualCollected),
                    valueColor: kEmeraldColor,
                  ),
                  _noiRow(
                    'Total Expenses',
                    fmtMoney(snap.totalExpenses),
                    subLabel: snap.electricityExpenses > 0
                        ? 'Incl. ${fmtMoney(snap.electricityExpenses)} electricity'
                        : null,
                    valueColor: kCoralColor,
                  ),
                  const Divider(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Net Cash Flow',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${snap.netCashFlow >= 0 ? '+' : ''}${fmtMoney(snap.netCashFlow)}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: snap.netCashFlow >= 0
                              ? kEmeraldColor
                              : kCoralColor,
                        ),
                      ),
                    ],
                  ),
                  if (snap.electricityBilled > 0 ||
                      snap.electricityCollected > 0 ||
                      snap.electricityPending > 0) ...[
                    const Divider(height: 18),
                    _noiRow(
                      'Electricity & Water (Separate)',
                      '${fmtMoney(snap.electricityCollected)} / ${fmtMoney(snap.electricityBilled)}',
                      subLabel:
                          'Pending: ${fmtMoney(snap.electricityPending)} • Excluded from Rent %',
                      valueColor: AppTheme.warning,
                    ),
                  ],
                ],
              ),
            ),
          ),

          // 2. Monthly Income vs. Expenses Bar Chart (CustomPainter)
          SectionHeader(
            title: 'Income vs. Expenses (${_timeframe.label})',
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _dotStat(kEmeraldColor, 'Rent Collected'),
                      const SizedBox(width: 14),
                      _dotStat(kCoralColor, 'Expenses'),
                      const Spacer(),
                      Text(
                        'Net ${snap.netCashFlow >= 0 ? '+' : ''}${fmtMoney(snap.netCashFlow)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: snap.netCashFlow >= 0
                              ? kEmeraldColor
                              : kCoralColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  IncomeExpenseBarChart(
                    points: snap.monthlyTrend,
                    selectedIndex: _selectedBarIndex,
                    onSelectIndex: (idx) =>
                        setState(() => _selectedBarIndex = idx),
                  ),
                ],
              ),
            ),
          ),

          // 3. Collection & Dues Donut Chart (CustomPainter)
          const SectionHeader(title: 'Collection & Dues Breakdown'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: CollectionDonutChart(
                collected: snap.donutCollected,
                pending: snap.donutPending,
                overdue: snap.donutOverdue,
                collectionRatePct: snap.collectionEfficiencyPct,
              ),
            ),
          ),

          // 4. Occupancy Metrics (Segmented Utilization Bar)
          const SectionHeader(title: 'Occupancy Metrics'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '${occRate.toStringAsFixed(0)}%',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${occCount + notCount} / $totalUnits $unitWord occupied',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.slate,
                          ),
                        ),
                      ),
                      if (hasBeds)
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(
                              value: false,
                              label: Text('Rooms',
                                  style: TextStyle(fontSize: 11)),
                            ),
                            ButtonSegment(
                              value: true,
                              label: Text('Beds',
                                  style: TextStyle(fontSize: 11)),
                            ),
                          ],
                          selected: {_showBeds},
                          onSelectionChanged: (s) =>
                              setState(() => _showBeds = s.first),
                          style: ButtonStyle(
                            visualDensity: VisualDensity.compact,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SegmentedUtilizationBar(
                    total: totalUnits,
                    height: 14,
                    segments: [
                      UtilizationSegment(
                        count: occCount,
                        color: AppTheme.primary,
                        label: 'Occupied',
                      ),
                      UtilizationSegment(
                        count: notCount,
                        color: kAmberColor,
                        label: 'Notice',
                      ),
                      UtilizationSegment(
                        count: resCount,
                        color: AppTheme.reserved,
                        label: 'Booked',
                      ),
                      UtilizationSegment(
                        count: vacCount,
                        color: kEmeraldColor,
                        label: 'Vacant',
                      ),
                      UtilizationSegment(
                        count: blkCount,
                        color: AppTheme.slate,
                        label: 'Blocked',
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 14,
                    runSpacing: 6,
                    children: [
                      _dotStat(AppTheme.primary, '$occCount Occupied'),
                      _dotStat(kEmeraldColor, '$vacCount Vacant'),
                      _dotStat(kAmberColor, '$notCount Under Notice'),
                      if (resCount > 0)
                        _dotStat(AppTheme.reserved, '$resCount Booked'),
                      if (blkCount > 0)
                        _dotStat(AppTheme.slate, '$blkCount Blocked'),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // 5. Overdue Aging Breakdown (1–7, 8–30, 30+ days) + Jump to Money (Overdue)
          SectionHeader(
            title:
                'Overdue Aging (${snap.totalOverdueTenants} tenant${snap.totalOverdueTenants == 1 ? '' : 's'})',
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: snap.totalOverdueAmount <= 0.01
                  ? const Row(
                      children: [
                        Icon(Icons.check_circle_outline,
                            color: kEmeraldColor, size: 20),
                        SizedBox(width: 8),
                        Text(
                          'No overdue dues right now.',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _overdueBucketRow(
                          snap.overdue1to7,
                          snap.totalOverdueAmount,
                          kAmberColor,
                        ),
                        _overdueBucketRow(
                          snap.overdue8to30,
                          snap.totalOverdueAmount,
                          const Color(0xFFEA580C),
                        ),
                        _overdueBucketRow(
                          snap.overdue30Plus,
                          snap.totalOverdueAmount,
                          kCoralColor,
                        ),
                        const Divider(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Total stuck: ${fmtMoney(snap.totalOverdueAmount)}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: kCoralColor,
                              ),
                            ),
                            if (widget.onOpenOverdueDues != null)
                              FilledButton.tonalIcon(
                                onPressed: widget.onOpenOverdueDues,
                                icon: const Icon(Icons.arrow_forward_rounded,
                                    size: 16),
                                label: const Text(
                                  'View Overdue',
                                  style: TextStyle(fontSize: 12),
                                ),
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),

          // 6. Property-Wise Ranking (only when viewing All Properties)
          if (store.selectedPropertyId == null &&
              snap.propertyRankings.length > 1) ...[
            const SectionHeader(title: 'Property-Wise Performance'),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: [
                    for (var i = 0; i < snap.propertyRankings.length; i++) ...[
                      if (i > 0) const Divider(height: 14),
                      _propertyRankRow(i + 1, snap.propertyRankings[i]),
                    ],
                  ],
                ),
              ),
            ),
          ],

          // 7. Expense Breakdown by Category (₹ & % share)
          const SectionHeader(title: 'Expenses by Category'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: snap.expenseBreakdown.isEmpty
                  ? const Text('No expense records in this timeframe.')
                  : Column(
                      children: [
                        for (final e in snap.expenseBreakdown)
                          _shareRow(e, kCoralColor),
                      ],
                    ),
            ),
          ),

          // 8. Collections by Payment Mode
          const SectionHeader(title: 'Collections by Payment Mode'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: snap.collectionByMode.isEmpty
                  ? const Text('No payment records in this timeframe.')
                  : Column(
                      children: [
                        for (final e in snap.collectionByMode)
                          _shareRow(e, kEmeraldColor),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _totalsSection(CollectionTotals totals, YearTotal year) {
    const soft = Color(0xCCFFFFFF);
    final maxYear = totals.years.fold<double>(
      1.0,
      (m, y) => [m, y.collected, y.expenses].reduce((a, b) => a > b ? a : b),
    );
    return [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF4F46E5), Color(0xFF7C3AED)],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Total Collection (All Time)',
                style: TextStyle(
                    color: soft, fontSize: 13, fontWeight: FontWeight.w600)),
            Text(fmtMoney(totals.allCollected),
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1)),
            Text(
              'Rent & charges ${fmtMoney(totals.allRent)}  •  Electricity ${fmtMoney(totals.allElectricity)}',
              style: const TextStyle(color: soft, fontSize: 12),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 24,
              runSpacing: 6,
              children: [
                Text('Expenses ${fmtMoney(totals.allExpenses)}',
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700)),
                Text('Net ${fmtMoney(totals.allNet)}',
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700)),
              ],
            ),
          ],
        ),
      ),
      const SectionHeader(title: 'To Date'),
      _tilePair(
        KpiCard(
          label: 'Collected this month',
          value: fmtMoney(totals.monthCollected),
          icon: Icons.calendar_today_outlined,
          color: kEmeraldColor,
        ),
        KpiCard(
          label: 'Expenses this month',
          value: fmtMoney(totals.monthExpenses),
          icon: Icons.receipt_long_outlined,
          color: kCoralColor,
        ),
      ),
      const SizedBox(height: 12),
      _tilePair(
        KpiCard(
          label: 'Collected this year',
          value: fmtMoney(totals.yearCollected),
          icon: Icons.savings_outlined,
          color: kEmeraldColor,
        ),
        KpiCard(
          label: 'Expenses this year',
          value: fmtMoney(totals.yearExpenses),
          icon: Icons.shopping_bag_outlined,
          color: kCoralColor,
        ),
      ),
      const SectionHeader(title: 'Yearly Collection & Expenses'),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final y in totals.years) ...[
                Row(
                  children: [
                    Text('${y.year}',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    const Spacer(),
                    Text('Net ${fmtMoney(y.net)}',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: y.net >= 0 ? kEmeraldColor : kCoralColor)),
                  ],
                ),
                const SizedBox(height: 6),
                _yearBar('In', y.collected, maxYear, kEmeraldColor),
                _yearBar('Out', y.expenses, maxYear, kCoralColor),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ),
      const SectionHeader(title: 'Growth Through the Year'),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final y in totals.years)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text('${y.year}'),
                  selected: y.year == year.year,
                  onSelected: (_) => setState(() => _year = y.year),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 14,
                children: [
                  _dotStat(kEmeraldColor, 'Collected to date'),
                  _dotStat(kCoralColor, 'Expenses to date'),
                ],
              ),
              const SizedBox(height: 10),
              CumulativeLineChart(months: year.months),
              const Divider(height: 24),
              _monthRow('Month', 'Collected', 'Expenses', 'Net', header: true),
              for (final m in year.months.reversed)
                _monthRow(
                  monthLabel(m.monthKey).split(' ').first,
                  fmtMoney(m.collected),
                  fmtMoney(m.expenses),
                  fmtMoney(m.net),
                ),
              const Divider(height: 16),
              _monthRow('Total', fmtMoney(year.collected),
                  fmtMoney(year.expenses), fmtMoney(year.net),
                  header: true),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _tilePair(Widget left, Widget right) => IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: left),
            const SizedBox(width: 12),
            Expanded(child: right),
          ],
        ),
      );

  Widget _yearBar(String label, double value, double max, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: Text(label,
                style: const TextStyle(fontSize: 11, color: AppTheme.slate)),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (value / max).clamp(0.0, 1.0),
                minHeight: 10,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 92,
            child: Text(fmtMoney(value),
                textAlign: TextAlign.end,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _monthRow(String month, String collected, String expenses, String net,
      {bool header = false}) {
    final style = TextStyle(
      fontSize: 11.5,
      fontWeight: header ? FontWeight.w800 : FontWeight.w500,
    );
    Widget cell(String text, int flex) => Expanded(
          flex: flex,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(text, style: style),
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text(month, style: style)),
          cell(collected, 3),
          cell(expenses, 3),
          cell(net, 3),
        ],
      ),
    );
  }

  Widget _noiRow(
    String label,
    String value, {
    String? subLabel,
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                if (subLabel != null)
                  Text(
                    subLabel,
                    style:
                        const TextStyle(fontSize: 10.5, color: AppTheme.slate),
                  ),
              ],
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _overdueBucketRow(
    OverdueBucket bucket,
    double totalOverdue,
    Color color,
  ) {
    final pct = totalOverdue <= 0 ? 0.0 : (bucket.amount / totalOverdue);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 82,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bucket.label,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700),
                ),
                Text(
                  '${bucket.tenantCount} tenant${bucket.tenantCount == 1 ? '' : 's'}',
                  style:
                      const TextStyle(fontSize: 10.5, color: AppTheme.slate),
                ),
              ],
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: pct.clamp(0.0, 1.0),
                minHeight: 8,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 78,
            child: Text(
              fmtMoney(bucket.amount),
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _propertyRankRow(int rank, PropertyRankItem item) {
    return Row(
      children: [
        CircleAvatar(
          radius: 13,
          backgroundColor: AppTheme.primary.withValues(alpha: 0.12),
          child: Text(
            '#$rank',
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: AppTheme.primary,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.property.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700),
              ),
              Text(
                '${item.collectionRate.toStringAsFixed(0)}% collected • In ${fmtMoney(item.collected)} • Out ${fmtMoney(item.expenses)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10.5, color: AppTheme.slate),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '${item.netProfit >= 0 ? '+' : ''}${fmtMoney(item.netProfit)}',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            color: item.netProfit >= 0 ? kEmeraldColor : kCoralColor,
          ),
        ),
      ],
    );
  }

  Widget _shareRow(CategoryShare item, Color color) {
    final pct = (item.sharePct / 100).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 102,
            child: Text(
              item.category,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: pct,
                minHeight: 8,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 92,
            child: Text(
              '${fmtMoney(item.amount)} (${item.sharePct.toStringAsFixed(0)}%)',
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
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
}
