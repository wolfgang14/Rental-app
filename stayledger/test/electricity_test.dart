import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stayledger/models/models.dart';
import 'package:stayledger/screens/electricity_screen.dart';
import 'package:stayledger/services/analytics_data.dart';
import 'package:stayledger/services/app_store.dart';

void main() {
  AppStore buildStore() {
    final prop = Property(id: 'p1', name: 'Sunset Villa', type: 'Building', electricityRate: 10);
    final room = Room(id: 'r1', propertyId: 'p1', floor: 0, roomNumber: '101');
    final tenant = Tenant(
      id: 't1',
      propertyId: 'p1',
      roomId: 'r1',
      fullName: 'Meera Nair',
      phone: '9876543210',
      joinDate: '2026-11-01',
      monthlyRent: 10000,
      securityDeposit: 20000,
    );
    final store = AppStore(
      initialData: AppData(
        properties: [prop],
        rooms: [room],
        tenants: [tenant],
      ),
    )..loaded = true;
    store.generateMonthlyRentCycle('2026-12', includeFlatElec: true);
    return store;
  }

  test('Water is added to the bill and overpayment carries forward', () {
    final store = buildStore();
    ElectricityBill bill(String date, double current, {double water = 0}) =>
        store.addElectricityBill(
          propertyId: 'p1',
          roomId: 'r1',
          tenantId: 't1',
          previousReading: 0,
          currentReading: current,
          ratePerUnit: 1,
          waterCharge: water,
          billingDate: date,
          dueDate: date,
        );

    final first = bill('2026-11-01', 13, water: 50);
    expect(first.totalAmount, 63);
    final pay = store.recordElectricityPayment(
        billId: first.id, amount: 100, paymentDate: '2026-11-02')!;
    expect(first.balance, 0);
    expect(store.electricityCreditFor(first), 37);

    final second = bill('2026-12-01', 80);
    expect(second.balance, 43);
    expect(store.electricityCreditFor(second), 0);

    // Removing the payment takes the advance back from the later bill too.
    store.deleteElectricityPayment(pay.id);
    expect(first.balance, 63);
    expect(second.balance, 80);
  });

  test('Standalone electricity bill & payments never distort rent totals or analytics', () {
    final store = buildStore();
    final initialRentDuesCount = store.data.dues.length;
    final initialRentExpected = store.expectedForMonth('2026-12');
    expect(initialRentDuesCount, 1);
    expect(initialRentExpected, 10000);

    // Record standalone electricity bill: 100 -> 150 (50 units * ₹10 = ₹500)
    final bill = store.addElectricityBill(
      propertyId: 'p1',
      roomId: 'r1',
      tenantId: 't1',
      previousReading: 100,
      currentReading: 150,
      ratePerUnit: 10,
      billingDate: '2026-12-20',
      dueDate: '2026-12-27',
    );
    expect(bill.unitsConsumed, 50);
    expect(bill.totalAmount, 500);
    expect(bill.status, 'unpaid');
    expect(store.lastClosingReadingForRoom('r1'), 150);

    // Rent dues & expected MUST remain completely unchanged
    expect(store.data.dues.length, initialRentDuesCount);
    expect(store.expectedForMonth('2026-12'), initialRentExpected);
    expect(store.totalPendingDues, 10000);
    expect(store.totalElectricityBilled, 500);
    expect(store.totalPendingElectricityDues, 500);

    // Partial electricity payment with custom date
    final p1 = store.recordElectricityPayment(
      billId: bill.id,
      amount: 200,
      paymentDate: '2026-12-22',
      mode: 'UPI (Manual)',
      note: 'Part payment',
    );
    expect(p1, isNotNull);
    expect(bill.amountPaid, 200);
    expect(bill.balance, 300);
    expect(bill.status, 'partial');
    expect(store.data.payments.isEmpty, isTrue); // Rent payments untouched!

    // Final electricity payment settles bill
    store.recordElectricityPayment(
      billId: bill.id,
      amount: 300,
      paymentDate: '2026-12-25',
      mode: 'Cash',
    );
    expect(bill.amountPaid, 500);
    expect(bill.balance, 0);
    expect(bill.status, 'paid');
    expect(store.totalElectricityCollected, 500);
    expect(store.totalPendingElectricityDues, 0);

    // Receipt includes meter readings, units, rate, paid, balance, and date
    final receipt = store.buildElectricityReceiptText(bill);
    expect(receipt, contains('100.0 kWh'));
    expect(receipt, contains('150.0 kWh'));
    expect(receipt, contains('50.0 kWh'));
    expect(receipt, contains('PAID'));
    expect(receipt, contains('25 Dec 2026'));

    // Analytics isolates pure rent from electricity
    final snap = AnalyticsSnapshot.compute(
      store,
      timeframe: AnalyticsTimeframe.thisMonth,
      now: DateTime(2026, 12, 31),
    );
    expect(snap.grossBilled, 10000);
    expect(snap.actualCollected, 0);
    expect(snap.electricityBilled, 500);
    expect(snap.electricityCollected, 500);
    expect(snap.electricityPending, 0);
  });

  test('Legacy AppData JSON without electricityBills/electricityPayments loads safely', () {
    final legacy = AppData.fromJson({
      'schemaVersion': 1,
      'properties': [
        {'id': 'p1', 'name': 'Old Prop', 'type': 'PG'}
      ],
      'rooms': [],
      'tenants': [],
      'dues': [],
      'payments': [],
      'readings': [],
    });
    expect(legacy.electricityBills, isEmpty);
    expect(legacy.electricityPayments, isEmpty);
    expect(legacy.properties.first.type, 'Building');
  });

  testWidgets('ElectricityScreen renders summary, filters tabs, and uses SafeArea(top: false)',
      (WidgetTester tester) async {
    final store = buildStore();
    final bill = store.addElectricityBill(
      propertyId: 'p1',
      roomId: 'r1',
      tenantId: 't1',
      previousReading: 100,
      currentReading: 140,
      ratePerUnit: 10,
      billingDate: '2026-12-20',
      dueDate: '2026-12-27',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ElectricityScreen(store: store)),
      ),
    );
    await tester.pumpAndSettle();

    // Verify SafeArea(top: false)
    final safeArea = tester.widget<SafeArea>(find.byType(SafeArea).first);
    expect(safeArea.top, isFalse);

    // Summary & default Unpaid / Partial tab
    expect(find.text('Unpaid / Partial (1)'), findsOneWidget);
    expect(find.text('Paid (0)'), findsOneWidget);
    expect(find.text('All Bills (1)'), findsOneWidget);
    expect(find.textContaining('Rm 101'), findsOneWidget);

    // Mark bill paid via store & refresh UI
    store.recordElectricityPayment(
      billId: bill.id,
      amount: 400,
      paymentDate: '2026-12-28',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ElectricityScreen(store: store)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unpaid / Partial (0)'), findsOneWidget);
    expect(find.text('Paid (1)'), findsOneWidget);

    await tester.tap(find.text('Paid (1)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Paid in full'), findsOneWidget);
  });
}
