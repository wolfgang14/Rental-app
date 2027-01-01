import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stayledger/models/models.dart';
import 'package:stayledger/screens/analytics_screen.dart';
import 'package:stayledger/screens/net_profit_screen.dart';
import 'package:stayledger/services/analytics_data.dart';
import 'package:stayledger/services/app_store.dart';
import 'package:stayledger/widgets/analytics_charts.dart';

AppStore _buildAnalyticsStore() {
  final p1 = Property(id: 'p1', name: 'Alpha Residency', type: 'Building');
  final p2 = Property(id: 'p2', name: 'Beta Heights', type: 'Building');

  final r1 = Room(id: 'r1', propertyId: 'p1', floor: 0, roomNumber: '101');
  final r2 = Room(id: 'r2', propertyId: 'p1', floor: 0, roomNumber: '102');
  final r3 = Room(id: 'r3', propertyId: 'p2', floor: 0, roomNumber: '201');

  final t1 = Tenant(
    id: 't1',
    propertyId: 'p1',
    roomId: 'r1',
    fullName: 'Asha Rao',
    phone: '9000000001',
    joinDate: '2026-01-01',
    monthlyRent: 10000,
    securityDeposit: 20000,
    status: 'active',
  );
  final t2 = Tenant(
    id: 't2',
    propertyId: 'p1',
    roomId: 'r2',
    fullName: 'Rohan Mehta',
    phone: '9000000002',
    joinDate: '2026-02-01',
    monthlyRent: 8000,
    securityDeposit: 16000,
    status: 'notice',
  );
  final t3 = Tenant(
    id: 't3',
    propertyId: 'p2',
    roomId: 'r3',
    fullName: 'Kabir Shah',
    phone: '9000000003',
    joinDate: '2026-03-01',
    monthlyRent: 12000,
    securityDeposit: 24000,
    status: 'active',
  );

  // Reference "now" = 2026-12-31
  final dues = [
    // Dec 2026 dues
    DueItem(
      id: 'd1',
      propertyId: 'p1',
      tenantId: 't1',
      monthKey: '2026-12',
      category: 'Rent',
      title: 'Dec Rent',
      amount: 10000,
      paidAmount: 10000,
      dueDate: '2026-12-05',
    ),
    DueItem(
      id: 'd2',
      propertyId: 'p1',
      tenantId: 't2',
      monthKey: '2026-12',
      category: 'Rent',
      title: 'Dec Rent',
      amount: 8000,
      paidAmount: 3000,
      dueDate: '2026-12-27', // 4 days overdue (1–7 bucket)
    ),
    DueItem(
      id: 'd3',
      propertyId: 'p2',
      tenantId: 't3',
      monthKey: '2026-12',
      category: 'Rent',
      title: 'Dec Rent',
      amount: 12000,
      paidAmount: 0,
      dueDate: '2026-12-15', // 16 days overdue (8–30 bucket)
    ),
    // Older overdue due (30+ days bucket, same tenant t3)
    DueItem(
      id: 'd4',
      propertyId: 'p2',
      tenantId: 't3',
      monthKey: '2026-11',
      category: 'Rent',
      title: 'Nov Rent',
      amount: 12000,
      paidAmount: 0,
      dueDate: '2026-11-10', // 51 days overdue (30+ bucket)
    ),
    // Pending future due in Dec
    DueItem(
      id: 'd5',
      propertyId: 'p1',
      tenantId: 't1',
      monthKey: '2026-12',
      category: 'Electricity',
      title: 'Dec Electricity',
      amount: 1000,
      paidAmount: 0,
      dueDate: '2027-01-05', // not overdue yet -> pending
    ),
  ];

  final payments = [
    PaymentRecord(
      id: 'pay1',
      propertyId: 'p1',
      tenantId: 't1',
      amount: 10000,
      mode: 'UPI',
      category: 'Rent',
      paidDate: '2026-12-04',
      receiptNo: 'SL-1',
    ),
    PaymentRecord(
      id: 'pay2',
      propertyId: 'p1',
      tenantId: 't2',
      amount: 3000,
      mode: 'Cash',
      category: 'Rent',
      paidDate: '2026-12-08',
      receiptNo: 'SL-2',
    ),
    PaymentRecord(
      id: 'pay3',
      propertyId: 'p2',
      tenantId: 't3',
      amount: 12000,
      mode: 'UPI',
      category: 'Rent',
      paidDate: '2026-10-05',
      receiptNo: 'SL-3',
    ),
  ];

  final expenses = [
    ExpenseRecord(
      id: 'e1',
      propertyId: 'p1',
      category: 'Electricity',
      title: 'Common meter',
      amount: 2000,
      date: '2026-12-10',
    ),
    ExpenseRecord(
      id: 'e2',
      propertyId: 'p1',
      category: 'Maintenance',
      title: 'Plumbing',
      amount: 1000,
      date: '2026-12-12',
    ),
    ExpenseRecord(
      id: 'e3',
      propertyId: 'p2',
      category: 'Repairs',
      title: 'Roof repair',
      amount: 5000,
      date: '2026-10-15',
    ),
  ];

  return AppStore(
    initialData: AppData(
      properties: [p1, p2],
      rooms: [r1, r2, r3],
      tenants: [t1, t2, t3],
      dues: dues,
      payments: payments,
      expenses: expenses,
    ),
  )..loaded = true;
}

void main() {
  final fixedNow = DateTime(2026, 12, 31);

  test('AnalyticsSnapshot aggregates NOI, donut slices, aging buckets, and shares', () {
    final store = _buildAnalyticsStore();
    final snap = AnalyticsSnapshot.compute(
      store,
      timeframe: AnalyticsTimeframe.thisMonth,
      now: fixedNow,
    );

    // December 2026 only (pure rent: excludes Electricity due d5)
    expect(snap.monthKeys, ['2026-12']);
    expect(snap.grossBilled, 30000); // 10k + 8k + 12k
    expect(snap.actualCollected, 13000); // 10k + 3k
    expect(snap.totalExpenses, 3000); // 2k + 1k
    expect(snap.electricityExpenses, 2000);
    expect(snap.netCashFlow, 10000);

    // Donut slices for Dec 2026 (pure rent; d2 is 'partial' -> Pending)
    expect(snap.donutCollected, 13000); // d1(10k) + d2(3k)
    expect(snap.donutPending, 5000); // d2(5k partial)
    expect(snap.donutOverdue, 12000); // d3(12k overdue)

    // Overdue aging across ALL currently overdue dues
    expect(snap.overdue1to7.tenantCount, 0);
    expect(snap.overdue1to7.amount, 0);
    expect(snap.overdue8to30.tenantCount, 1);
    expect(snap.overdue8to30.amount, 12000);
    expect(snap.overdue30Plus.tenantCount, 1);
    expect(snap.overdue30Plus.amount, 12000);
    expect(snap.totalOverdueTenants, 1); // distinct t3
    expect(snap.totalOverdueAmount, 24000);

    // Property-wise ranking: p1 has higher collection rate & net profit than p2
    expect(snap.propertyRankings.length, 2);
    expect(snap.propertyRankings.first.property.id, 'p1');
    expect(snap.propertyRankings.first.netProfit, 10000);

    // Expense category shares sorted descending
    expect(snap.expenseBreakdown.first.category, 'Electricity');
    expect(snap.expenseBreakdown.first.sharePct, closeTo(66.67, 0.1));
    expect(snap.expenseBreakdown.last.category, 'Maintenance');
    expect(snap.expenseBreakdown.last.sharePct, closeTo(33.33, 0.1));
  });

  test('AnalyticsSnapshot filters cleanly by property and timeframe', () {
    final store = _buildAnalyticsStore();

    // Last 3 Months (Oct, Nov, Dec) across all properties
    final q = AnalyticsSnapshot.compute(
      store,
      timeframe: AnalyticsTimeframe.last3Months,
      now: fixedNow,
    );
    expect(q.monthKeys, ['2026-10', '2026-11', '2026-12']);
    expect(q.actualCollected, 25000); // 10k + 3k + 12k
    expect(q.totalExpenses, 8000); // 2k + 1k + 5k
    expect(q.netCashFlow, 17000);

    // Scoped to Property p2 only
    final p2Only = AnalyticsSnapshot.compute(
      store,
      timeframe: AnalyticsTimeframe.last3Months,
      propertyId: 'p2',
      now: fixedNow,
    );
    expect(p2Only.actualCollected, 12000);
    expect(p2Only.totalExpenses, 5000);
    expect(p2Only.netCashFlow, 7000);
    expect(p2Only.totalRooms, 1);
    expect(p2Only.occupiedRooms, 1);

    // This Year returns Jan..Dec 2026
    final yr = AnalyticsSnapshot.compute(
      store,
      timeframe: AnalyticsTimeframe.thisYear,
      now: fixedNow,
    );
    expect(yr.monthKeys.length, 12);
    expect(yr.monthKeys.first, '2026-01');
    expect(yr.monthKeys.last, '2026-12');
  });

  test('CollectionTotals reports all-time, to-date and yearly figures', () {
    final store = _buildAnalyticsStore();
    final totals = CollectionTotals.compute(store, now: fixedNow);
    expect(totals.allCollected, 25000);
    expect(totals.allExpenses, 8000);
    expect(totals.monthCollected, 13000);
    expect(totals.monthExpenses, 3000);
    expect(totals.yearCollected, 25000);
    expect(totals.years.single.months.length, 12);

    // A new year starts at zero but keeps the earlier year.
    final next = CollectionTotals.compute(store, now: DateTime(2027, 1, 1));
    expect(next.yearCollected, 0);
    expect(next.allCollected, 25000);
    expect(next.years.map((y) => y.year), [2027, 2026]);

    // Entries dated after "today" are left out.
    final early = CollectionTotals.compute(store, now: DateTime(2026, 12, 5));
    expect(early.monthCollected, 10000);
    expect(early.monthExpenses, 0);
  });

  testWidgets('NetProfitScreen shows chart and analysis for all time',
      (WidgetTester tester) async {
    final store = _buildAnalyticsStore();
    await tester.pumpWidget(MaterialApp(home: NetProfitScreen(store: store)));
    await tester.tap(find.text('All Time'));
    await tester.pumpAndSettle();
    expect(find.byType(NetProfitBarChart), findsOneWidget);
    expect(find.text('Analysis'), findsOneWidget);
  });

  testWidgets('AnalyticsScreen renders CustomPainter charts, timeframe switch, and Overdue jump',
      (WidgetTester tester) async {
    final store = _buildAnalyticsStore();
    var jumpedToOverdue = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AnalyticsScreen(
            store: store,
            onOpenOverdueDues: () => jumpedToOverdue = true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final verticalScroll = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );

    expect(find.text('Total Collection (All Time)'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Last 3 Months'),
      200,
      scrollable: verticalScroll,
    );
    await tester.tap(find.text('Last 3 Months'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Income vs. Expenses (Last 3 Months)'),
      200,
      scrollable: verticalScroll,
    );
    expect(find.byType(IncomeExpenseBarChart), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byType(CollectionDonutChart),
      250,
      scrollable: verticalScroll,
    );
    expect(find.byType(CollectionDonutChart), findsOneWidget);

    // Scroll to Overdue Aging and tap View Overdue jump button
    await tester.scrollUntilVisible(
      find.text('View Overdue'),
      300,
      scrollable: verticalScroll,
    );
    await tester.ensureVisible(find.text('View Overdue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View Overdue'));
    await tester.pumpAndSettle();
    expect(jumpedToOverdue, isTrue);

    // Scroll to Property-Wise Performance
    await tester.scrollUntilVisible(
      find.text('Property-Wise Performance'),
      250,
      scrollable: verticalScroll,
    );
    expect(find.text('Alpha Residency'), findsWidgets);
  });
}
