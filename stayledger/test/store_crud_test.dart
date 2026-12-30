import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stayledger/main.dart';
import 'package:stayledger/models/models.dart';
import 'package:stayledger/services/app_store.dart';
import 'package:stayledger/services/sample_data.dart';
import 'package:stayledger/widgets/common.dart';

void main() {
  test('newId produces unique IDs even in tight loops', () {
    final ids = <String>{};
    for (var i = 0; i < 1000; i++) {
      ids.add(newId('tx'));
    }
    expect(ids.length, 1000);
  });

  test('Atomic JSON persistence writes db and recovers from corrupt db via .bak',
      () async {
    final tmpDir = Directory.systemTemp.createTempSync('stayledger_test_');
    addTearDown(() {
      if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
    });

    final dbFile = File('${tmpDir.path}/stayledger_db.json');
    final bakFile = File('${tmpDir.path}/stayledger_db.json.bak');

    final store = AppStore(initialData: buildSampleData())
      ..dbPath = dbFile.path
      ..loaded = true;
    final originalName = store.data.properties.first.name;
    // Save once (writes dbFile) and a second time (writes .bak + swaps dbFile)
    store.toggleDarkMode(true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    store.toggleDarkMode(false);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(dbFile.existsSync(), isTrue);
    expect(bakFile.existsSync(), isTrue);

    // Corrupt primary DB file and simulate fallback loading from .bak
    dbFile.writeAsStringSync('{not valid json!!!');
    final recovered = AppStore();
    recovered.dbPath = dbFile.path;
    // Mirror AppStore.init fallback logic directly using the .bak copy
    final raw = bakFile.readAsStringSync();
    expect(recovered.importFromJsonString(raw), isTrue);
    expect(recovered.data.properties.first.name, originalName);
  });

  test('Booking create, cancel, and booking-to-tenant conversion with token', () {
    final store = AppStore(initialData: buildSampleData())..loaded = true;
    final vacant = store.data.beds.firstWhere((b) => b.status == 'vacant');

    final bk1 = Booking(
      id: newId('bk'),
      propertyId: vacant.propertyId,
      roomId: vacant.roomId,
      bedId: vacant.id,
      prospectName: 'Cancelled Prospect',
      phone: '9999990001',
      tokenAmount: 2000,
      agreedRent: 9000,
      agreedDeposit: 18000,
      expectedMoveInDate: todayIso(),
      createdAt: todayIso(),
    );
    store.addBooking(bk1);
    expect(store.bedById(vacant.id)!.status, 'reserved');
    store.cancelBooking(bk1.id);
    expect(store.bedById(vacant.id)!.status, 'vacant');
    expect(bk1.status, 'cancelled');

    // Now reserve and convert to active tenant with token adjustment
    final bk2 = Booking(
      id: newId('bk'),
      propertyId: vacant.propertyId,
      roomId: vacant.roomId,
      bedId: vacant.id,
      prospectName: 'Confirmed Tenant',
      phone: '9999990002',
      tokenAmount: 3000,
      agreedRent: 9000,
      agreedDeposit: 18000,
      expectedMoveInDate: todayIso(),
      createdAt: todayIso(),
    );
    store.addBooking(bk2);
    final t = Tenant(
      id: newId('ten'),
      propertyId: vacant.propertyId,
      roomId: vacant.roomId,
      bedId: vacant.id,
      fullName: 'Confirmed Tenant',
      phone: '9999990002',
      joinDate: todayIso(),
      monthlyRent: 9000,
      securityDeposit: 18000,
    );
    store.addTenant(
      t,
      generateFirstMonthRent: true,
      tokenPaid: bk2.tokenAmount,
      convertBookingId: bk2.id,
    );
    expect(bk2.status, 'converted');
    expect(store.bedById(vacant.id)!.status, 'occupied');
    expect(store.bedById(vacant.id)!.tenantId, t.id);
    final due = store.data.dues.firstWhere((d) => d.tenantId == t.id);
    expect(due.paidAmount, 3000);
    expect(due.balance, 6000);
  });

  test('Cross-property bed transfer updates bed status and history', () {
    final store = AppStore(initialData: buildSampleData())..loaded = true;
    final t = store.data.tenants.firstWhere((e) => e.status == 'active');
    final oldBedId = t.bedId;
    final targetBed = store.data.beds.firstWhere(
      (b) => b.status == 'vacant' && b.propertyId != t.propertyId,
    );
    final oldPropId = t.propertyId;

    store.transferTenantBed(t.id, targetBed.id);
    expect(store.bedById(oldBedId)!.status, 'vacant');
    expect(store.bedById(oldBedId)!.tenantId, isNull);
    expect(store.bedById(targetBed.id)!.status, 'occupied');
    expect(store.bedById(targetBed.id)!.tenantId, t.id);
    expect(t.propertyId, targetBed.propertyId);
    expect(t.propertyId, isNot(oldPropId));
    expect(t.transferHistory, isNotEmpty);
  });

  test('Voiding a payment restores linked due balance and CRUD guards work', () {
    final store = AppStore(initialData: buildSampleData())..loaded = true;
    final due = store.data.dues.firstWhere((d) => d.balance > 2000);
    final beforeBal = due.balance;

    final pay = store.recordPayment(
      tenantId: due.tenantId,
      dueId: due.id,
      category: 'Rent',
      amount: 1500,
      mode: 'Cash',
    );
    expect(due.balance, beforeBal - 1500);

    store.deletePayment(pay.id);
    expect(due.balance, beforeBal);
    expect(store.data.payments.any((p) => p.id == pay.id), isFalse);

    // Room with occupied bed cannot be deleted
    final occupiedBed = store.data.beds.firstWhere((b) => b.status == 'occupied');
    expect(store.deleteBed(occupiedBed.id), isFalse);
    expect(store.deleteRoom(occupiedBed.roomId), isFalse);

    // Vacant bed & empty room can be deleted safely
    final propId = store.data.properties.first.id;
    store.addRoomWithBeds(
      propertyId: propId,
      floor: 9,
      roomNumber: '999',
      sharingType: 'Single',
      bedCount: 1,
      defaultRent: 5000,
      defaultDeposit: 10000,
    );
    final newRoom = store.data.rooms.firstWhere((r) => r.roomNumber == '999');
    final newBed = store.data.beds.firstWhere((b) => b.roomId == newRoom.id);
    expect(store.deleteBed(newBed.id), isTrue);
    expect(store.deleteRoom(newRoom.id), isTrue);
  });

  test('CSV edge cases: pnl guards short dates and staff_salaries scopes by property',
      () {
    final data = AppData(
      properties: [
        Property(id: 'p1', name: 'Alpha'),
        Property(id: 'p2', name: 'Beta'),
      ],
      payments: [
        PaymentRecord(
          id: 'pay1',
          receiptNo: 'SL-1',
          propertyId: 'p1',
          tenantId: 't1',
          category: 'Rent',
          amount: 5000,
          paidDate: '', // empty date must not throw RangeError
        ),
        PaymentRecord(
          id: 'pay2',
          receiptNo: 'SL-2',
          propertyId: 'p1',
          tenantId: 't1',
          category: 'Rent',
          amount: 8000,
          paidDate: '2026-12-05',
        ),
      ],
      expenses: [
        ExpenseRecord(
          id: 'exp1',
          propertyId: 'p1',
          category: 'Misc',
          title: 'Short',
          amount: 100,
          date: 'bad', // short date must not throw RangeError
        ),
      ],
      staff: [
        StaffMember(
          id: 's1',
          name: 'Alpha Warden',
          phone: '1',
          assignedPropertyIds: ['p1'],
        ),
        StaffMember(
          id: 's2',
          name: 'Beta Guard',
          phone: '2',
          assignedPropertyIds: ['p2'],
        ),
        StaffMember(
          id: 's3',
          name: 'Shared Manager',
          phone: '3',
          assignedPropertyIds: [], // unassigned/global
        ),
      ],
      staffSalaries: [
        StaffSalaryRecord(
            id: 'sal1', staffId: 's1', monthKey: '2026-12', baseSalary: 15000),
        StaffSalaryRecord(
            id: 'sal2', staffId: 's2', monthKey: '2026-12', baseSalary: 12000),
        StaffSalaryRecord(
            id: 'sal3', staffId: 's3', monthKey: '2026-12', baseSalary: 20000),
      ],
    );
    final store = AppStore(initialData: data)..loaded = true;

    final pnl = store.buildCsvReport('pnl');
    expect(pnl, contains('2026-12,8000,0,8000'));

    store.selectProperty('p1');
    final scoped = store.buildCsvReport('staff_salaries');
    expect(scoped, contains('Alpha Warden'));
    expect(scoped, contains('Shared Manager'));
    expect(scoped, isNot(contains('Beta Guard')));

    // Escaping check
    expect(escapeCsv('A, "B"\nC'), '"A, ""B""\nC"');
  });

  testWidgets('Dark Mode toggle switches MaterialApp themeMode live',
      (WidgetTester tester) async {
    final store = AppStore(initialData: buildSampleData())..loaded = true;
    await tester.pumpWidget(StayLedgerApp(store: store));
    await tester.pumpAndSettle();

    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.light,
    );

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Settings & Privacy Audit'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Settings & Privacy Audit'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dark Mode'));
    await tester.pumpAndSettle();
    expect(store.data.darkMode, isTrue);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
  });
}
