import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stayledger/main.dart';
import 'package:stayledger/models/models.dart';
import 'package:stayledger/services/app_store.dart';
import 'package:stayledger/services/sample_data.dart';
import 'package:stayledger/widgets/common.dart';

void main() {
  test('fmtMoney formats Indian rupee amounts cleanly', () {
    expect(fmtMoney(0), '₹0');
    expect(fmtMoney(950), '₹950');
    expect(fmtMoney(9500), '₹9,500');
    expect(fmtMoney(125000), '₹1,25,000');
    expect(fmtMoney(-500), '-₹500');
  });

  test('AppStore rent cycle, payment, receipt, and JSON round-trip', () {
    final store = AppStore(initialData: buildSampleData())..loaded = true;

    // Generate next month rent cycle (idempotent)
    const futureMk = '2027-02';
    final created = store.generateMonthlyRentCycle(futureMk);
    expect(created, greaterThan(0));
    expect(store.generateMonthlyRentCycle(futureMk), 0);

    // Record partial payment and check balance reduction
    final due = store.data.dues
        .firstWhere((d) => d.monthKey == futureMk && d.category == 'Rent');
    final beforeBal = due.balance;
    final rec = store.recordPayment(
      tenantId: due.tenantId,
      dueId: due.id,
      category: 'Rent',
      amount: 1000,
      mode: 'Cash',
      collectedBy: 'Test Owner',
    );
    expect(due.balance, beforeBal - 1000);
    expect(store.buildReceiptText(rec), contains(rec.receiptNo));

    // Electricity split billing across room occupants
    final billed = store.addElectricityReading(
      propertyId: 'prop_maple',
      roomId: 'rm_101',
      monthKey: futureMk,
      opening: 1000,
      closing: 1100,
      rate: 10,
      autoBillOccupants: true,
    );
    expect(billed, 2); // Ananya + Meera in room 101

    // CSV exports are non-empty and properly escaped
    final csv = store.buildCsvReport('dues_all');
    expect(csv, contains('Tenant,Property,Room'));
    expect(csv.split('\n').length, greaterThan(5));

    // Full backup / restore JSON round-trip
    final jsonStr = store.data.toPrettyJson();
    final restored = AppStore();
    expect(restored.importFromJsonString(jsonStr), isTrue);
    expect(restored.data.properties.length, store.data.properties.length);
    expect(restored.data.tenants.length, store.data.tenants.length);
    expect(restored.data.payments.length, store.data.payments.length);
  });

  test('Move-out settlement releases bed and records deductions', () {
    final store = AppStore(initialData: buildSampleData())..loaded = true;
    final t = store.tenantById('ten_3')!;
    final bedId = t.bedId;
    store.completeMoveOut(
      tenantId: t.id,
      unpaidRent: 1000,
      unpaidUtility: 500,
      damageCharge: 200,
      noticeShortfall: 0,
      otherDeduction: 0,
    );
    expect(store.bedById(bedId)!.status, 'vacant');
    expect(t.status, 'old');
    final settlement =
        store.data.settlements.lastWhere((s) => s.tenantId == t.id);
    expect(settlement.totalDeductions, 1700);
    expect(settlement.refundAmount, t.securityDeposit - 1700);
  });

  test('Late fee engine applies capped per-day fines after grace period', () {
    final prop = Property(
      id: 'p1',
      name: 'Test Building',
      graceDays: 2,
      lateFeeType: 'per_day_capped',
      lateFeeAmount: 50,
      lateFeeCap: 300,
    );
    final oldDueDate = DateTime.now()
        .subtract(const Duration(days: 20))
        .toIso8601String()
        .substring(0, 10);
    final store = AppStore(
      initialData: AppData(
        properties: [prop],
        dues: [
          DueItem(
            id: 'd1',
            propertyId: 'p1',
            tenantId: 't1',
            monthKey: '2026-12',
            category: 'Rent',
            title: 'Rent',
            amount: 5000,
            dueDate: oldDueDate,
          ),
        ],
      ),
    )..loaded = true;
    expect(store.applyLateFees(), 1);
    expect(store.data.dues.first.lateFeeApplied, 300);
  });

  testWidgets('StayLedgerApp renders Dashboard, Rooms, and navigates tabs',
      (WidgetTester tester) async {
    final store = AppStore(initialData: buildSampleData())..loaded = true;
    await tester.pumpWidget(StayLedgerApp(store: store));
    await tester.pumpAndSettle();

    expect(find.text('StayLedger'), findsOneWidget);
    expect(find.text('Occupancy Overview'), findsOneWidget);

    await tester.tap(find.text('Rooms'));
    await tester.pumpAndSettle();
    expect(find.text('Floor Plan'), findsOneWidget);
    expect(find.text('Record Rent'), findsWidgets);
    expect(find.text('Manage'), findsWidgets);

    await tester.tap(find.text('Money'));
    await tester.pumpAndSettle();
    expect(find.text('Dues'), findsOneWidget);
    expect(find.text('Overdue'), findsOneWidget);

    await tester.tap(find.byTooltip('Analytics'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Occupancy Metrics'),
      300,
      scrollable: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    );
    expect(find.text('Occupancy Metrics'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings & More'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Leads & Enquiries'), findsNothing);
  });

  test('Move-in date anchors tenant rent cycle day and receipt omits PG/Bed labels', () {
    final prop = Property(id: 'pb', name: 'Oak Building', type: 'Building');
    final room = Room(
      id: 'rb1',
      propertyId: prop.id,
      floor: 0,
      roomNumber: 'G-01',
      defaultRent: 8000,
      defaultDeposit: 16000,
    );
    final store = AppStore(initialData: AppData(properties: [prop], rooms: [room]))
      ..loaded = true;
    final t = Tenant(
      id: 't1',
      propertyId: prop.id,
      roomId: room.id,
      fullName: 'Riya Sen',
      phone: '9988776655',
      joinDate: '2026-12-10',
      monthlyRent: 8500,
      securityDeposit: 17000,
    );
    store.addTenant(t, generateFirstMonthRent: true);
    expect(t.effectiveDueDay, 10);
    expect(t.firstDueDate, '2027-01-10');

    final pay = store.recordPayment(
      tenantId: t.id,
      category: 'Rent',
      amount: 8500,
      mode: 'UPI (Manual)',
    );
    final receipt = store.buildReceiptText(pay);
    expect(receipt, contains('Room       : Rm G-01'));
    expect(receipt, isNot(contains('Room / Bed')));
    final agreement = store.buildAgreementText(t);
    expect(agreement, contains('10th of every month'));
    expect(agreement, isNot(contains('Room / Bed')));
  });

  test('v1.2.2 rentStartDate fallback, electricity modes, and custom paidDate', () {
    // JSON fallback when rentStartDate is omitted
    final legacyTenant = Tenant.fromJson({
      'id': 't_leg',
      'propertyId': 'p1',
      'roomId': 'r1',
      'fullName': 'Legacy User',
      'joinDate': '2026-10-15',
      'monthlyRent': 7000,
      'securityDeposit': 14000,
    });
    expect(legacyTenant.rentStartDate, '2026-10-15');
    expect(legacyTenant.effectiveRentStartDate, '2026-10-15');

    // Distinct rentStartDate anchors first due date
    final prop = Property(id: 'p_v', name: 'Villa', type: 'Building');
    final room = Room(id: 'r_v1', propertyId: prop.id, floor: 0, roomNumber: '101');
    final store = AppStore(initialData: AppData(properties: [prop], rooms: [room]))
      ..loaded = true;
    final t = Tenant(
      id: 't_v',
      propertyId: prop.id,
      roomId: room.id,
      fullName: 'Vikram Das',
      phone: '9000000001',
      joinDate: '2026-12-25',
      rentStartDate: '2027-01-01',
      rentCycleDay: 5,
      monthlyRent: 10000,
      securityDeposit: 20000,
    );
    store.addTenant(t, generateFirstMonthRent: true);
    expect(t.firstDueDate, '2027-01-05');

    // Flat electricity logged as landlord expense
    store.addElectricityReading(
      propertyId: prop.id,
      roomId: room.id,
      monthKey: '2027-01',
      opening: 0,
      closing: 0,
      rate: 0,
      flatAmount: 1500,
      logAsPropertyExpense: true,
      readingDate: '2027-01-10',
    );
    expect(store.data.expenses.first.category, 'Electricity');
    expect(store.data.expenses.first.amount, 1500);

    // Custom payment date saved and shown on receipt
    final pay = store.recordPayment(
      tenantId: t.id,
      category: 'Rent',
      amount: 10000,
      mode: 'Cash',
      paidDate: '2027-01-03',
    );
    expect(pay.paidDate, '2027-01-03');
    expect(store.buildReceiptText(pay), contains('3 Jan 2027'));
  });
}
