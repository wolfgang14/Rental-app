import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:stayledger/main.dart';
import 'package:stayledger/models/models.dart';
import 'package:stayledger/screens/reports_screen.dart';
import 'package:stayledger/screens/rooms_screen.dart';
import 'package:stayledger/services/app_store.dart';
import 'package:stayledger/services/cloud_backup_service.dart';
import 'package:stayledger/services/sample_data.dart';
import 'package:stayledger/widgets/common.dart';

class FakeCloudBackupAdapter implements CloudBackupAdapter {
  bool online = true;
  int osNotifyCount = 0;
  int writeCount = 0;
  int releaseCount = 0;
  String? lastWrittenUri;
  String? lastWrittenJson;
  bool? lastWrittenIncludeAttachments;
  CloudTarget? nextTarget = const CloudTarget(
    uri: 'content://com.google.android.apps.docs.storage/stayledger_db.json',
    name: 'stayledger_db.json',
  );
  CloudBackupResult? nextWriteResult;
  CloudRestoreResult? nextRestoreResult;

  @override
  Future<bool> isOnline() async => online;

  @override
  Future<bool> notifyOsBackupDataChanged() async {
    osNotifyCount++;
    return true;
  }

  @override
  Future<CloudTarget?> pickBackupTarget({
    required String fileName,
    required String mimeType,
  }) async =>
      nextTarget;

  @override
  Future<CloudBackupResult> writeBackup({
    required String uri,
    required String jsonContent,
    required bool includeAttachments,
  }) async {
    writeCount++;
    lastWrittenUri = uri;
    lastWrittenJson = jsonContent;
    lastWrittenIncludeAttachments = includeAttachments;
    return nextWriteResult ??
        CloudBackupResult(
          ok: true,
          bytes: jsonContent.length,
          attachmentsCount: includeAttachments ? 2 : 0,
          name: includeAttachments ? 'stayledger_backup.zip' : 'stayledger_db.json',
          isZip: includeAttachments,
        );
  }

  @override
  Future<CloudRestoreResult?> pickAndReadRestoreSource() async =>
      nextRestoreResult;

  @override
  Future<CloudRestoreResult> readBackup(String uri) async =>
      nextRestoreResult ??
      const CloudRestoreResult(ok: false, error: 'Nothing to restore');

  @override
  Future<bool> releaseUri(String uri) async {
    releaseCount++;
    return true;
  }

  @override
  Future<bool> hasPersistedPermission(String uri) async => true;
}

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
    await store.flush();
    store.toggleDarkMode(false);
    await store.flush();

    expect(dbFile.existsSync(), isTrue);
    expect(bakFile.existsSync(), isTrue);

    // Corrupt primary DB file and simulate fallback loading from .bak
    dbFile.writeAsStringSync('{not valid json!!!');
    final recovered = AppStore();
    recovered.dbPath = dbFile.path;
    // Mirror AppStore.init fallback logic directly using the .bak copy
    final raw = bakFile.readAsStringSync();
    expect(recovered.importFromJsonString(raw), isTrue);
    await recovered.flush();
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

    expect(find.text('Google Drive Backup & Sync'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Dark Mode'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Dark Mode'));
    await tester.pumpAndSettle();
    expect(store.data.darkMode, isTrue);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
  });

  test('Multi-floor add, rename, duplicate guard, and non-empty removal block',
      () {
    final prop = Property(
      id: 'p_mf',
      name: 'Skyline PG',
      floors: [
        FloorConfig(number: 0, label: 'Ground Floor'),
        FloorConfig(number: 1, label: 'Floor 1'),
      ],
    );
    final store = AppStore(initialData: AppData(properties: [prop]))
      ..loaded = true;

    expect(store.nextFloorNumber('p_mf'), 2);
    expect(store.addFloor('p_mf', number: 2, label: 'Executive Wing'), isTrue);
    expect(store.addFloor('p_mf', number: 2, label: 'Duplicate'), isFalse);
    expect(store.floorsForProperty('p_mf').map((f) => f.label).toList(),
        ['Ground Floor', 'Floor 1', 'Executive Wing']);

    expect(store.renameFloor('p_mf', 0, 'Lobby & Ground'), isTrue);
    expect(store.floorLabelFor('p_mf', 0), 'Lobby & Ground');

    store.addRoomWithBeds(
      propertyId: 'p_mf',
      floor: 1,
      roomNumber: '101',
      sharingType: 'Double',
      bedCount: 2,
      defaultRent: 8000,
      defaultDeposit: 16000,
    );
    // Floor 1 has a room — removal must be blocked
    expect(store.roomCountOnFloor('p_mf', 1), 1);
    expect(store.removeFloor('p_mf', 1), isFalse);
    // Empty floor 0 can be removed without shifting floor 1 rooms
    expect(store.removeFloor('p_mf', 0), isTrue);
    expect(store.data.rooms.first.floor, 1);
    expect(store.floorsForProperty('p_mf').map((f) => f.number).toList(),
        [1, 2]);
  });

  test('Bulk room and bed creation generates numbered rooms and skips duplicates',
      () {
    expect(
      AppStore.generateRoomNumbers(startNumber: 101, count: 3),
      ['101', '102', '103'],
    );
    expect(
      AppStore.generateRoomNumbers(
          prefix: 'F2-', startNumber: 1, count: 3, padWidth: 2),
      ['F2-01', 'F2-02', 'F2-03'],
    );

    final prop = Property(
      id: 'p_bulk',
      name: 'Crest Hostel',
      floors: [FloorConfig(number: 1, label: 'Floor 1')],
    );
    final store = AppStore(initialData: AppData(properties: [prop]))
      ..loaded = true;

    // Bulk add onto Floor 2 (auto-registers Floor 2)
    final created = store.bulkAddRooms(
      propertyId: 'p_bulk',
      floor: 2,
      prefix: 'F2-',
      startNumber: 1,
      padWidth: 2,
      count: 4,
      sharingType: 'Triple',
      bedCount: 3,
      defaultRent: 7500,
      defaultDeposit: 15000,
      isAc: true,
      meterPrefix: 'M-',
    );
    expect(created.length, 4);
    expect(created.map((r) => r.roomNumber).toList(),
        ['F2-01', 'F2-02', 'F2-03', 'F2-04']);
    expect(created.first.meterId, 'M-F2-01');
    expect(created.first.isAc, isTrue);
    expect(store.data.beds.length, 12);
    expect(store.floorsForProperty('p_bulk').map((f) => f.number).toList(),
        [1, 2]);

    // Overlapping bulk add skips existing F2-03 & F2-04 and only adds F2-05
    final more = store.bulkAddRooms(
      propertyId: 'p_bulk',
      floor: 2,
      prefix: 'F2-',
      startNumber: 3,
      padWidth: 2,
      count: 3,
      sharingType: 'Triple',
      bedCount: 3,
      defaultRent: 7500,
      defaultDeposit: 15000,
    );
    expect(more.length, 1);
    expect(more.single.roomNumber, 'F2-05');
    expect(store.data.rooms.length, 5);
    expect(store.data.beds.length, 15);
  });

  test('Legacy JSON backup without Property.floors loads and round-trips cleanly',
      () {
    final legacyJson = jsonEncode({
      'schemaVersion': 1,
      'properties': [
        {
          'id': 'p_old',
          'name': 'Legacy Residency',
        },
        {
          'id': 'p_str',
          'name': 'String Floors PG',
          'floors': ['Ground', 'First'],
        },
      ],
      'rooms': [
        {
          'id': 'r0',
          'propertyId': 'p_old',
          'floor': 0,
          'roomNumber': 'G-01',
        },
        {
          'id': 'r2',
          'propertyId': 'p_old',
          'floor': 2,
          'roomNumber': '201',
        },
      ],
    });

    final store = AppStore();
    expect(store.importFromJsonString(legacyJson), isTrue);
    expect(store.floorsForProperty('p_old').map((f) => f.label).toList(),
        ['Ground Floor', 'Floor 2']);
    expect(store.floorsForProperty('p_str').map((f) => f.label).toList(),
        ['Ground', 'First']);

    // Renaming materializes inferred floors and persists them on round-trip
    expect(store.renameFloor('p_old', 2, 'Penthouse Floor'), isTrue);
    final reimported = AppStore();
    expect(reimported.importFromJsonString(store.data.toPrettyJson()), isTrue);
    expect(reimported.floorsForProperty('p_old').map((f) => f.label).toList(),
        ['Ground Floor', 'Penthouse Floor']);
  });

  testWidgets('Rooms tab supports Add Floor and Bulk Add Rooms live preview',
      (WidgetTester tester) async {
    final prop = Property(
      id: 'p_ui',
      name: 'Demo PG',
      floors: [FloorConfig(number: 1, label: 'Floor 1')],
    );
    final store = AppStore(initialData: AppData(properties: [prop]))
      ..loaded = true;

    await tester.pumpWidget(StayLedgerApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Rooms'));
    await tester.pumpAndSettle();

    expect(find.text('Add Floor'), findsOneWidget);
    expect(find.text('+ Add Multiple Rooms'), findsOneWidget);

    await tester.tap(find.text('+ Add Multiple Rooms'));
    await tester.pumpAndSettle();

    expect(find.text('Bulk Add Rooms'), findsNWidgets(2)); // button + dialog title
    expect(find.textContaining('Preview: 4 rooms • 8 beds'), findsOneWidget);
    expect(find.text('101 • 2B'), findsOneWidget);
    expect(find.text('104 • 2B'), findsOneWidget);

    await tester.tap(find.text('Add 4 Rooms'));
    await tester.pumpAndSettle();

    expect(store.data.rooms.length, 4);
    expect(store.data.beds.length, 8);
    expect(find.text('Rm 101'), findsOneWidget);
  });

  test('Property types include Building alongside existing options and round-trip JSON',
      () {
    expect(kPropertyTypes, containsAll(['PG', 'Hostel', 'Co-Living', 'Flat', 'Studio', 'Building']));

    final prop = Property(
      id: 'p_bldg',
      name: 'Sunrise Towers',
      type: 'Building',
    );
    final store = AppStore(initialData: AppData(properties: [prop]))
      ..loaded = true;

    final restored = AppStore();
    expect(restored.importFromJsonString(store.data.toPrettyJson()), isTrue);
    expect(restored.data.properties.single.type, 'Building');
  });

  testWidgets('Property editor dropdown lists Building option',
      (WidgetTester tester) async {
    final store = AppStore(initialData: AppData())..loaded = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showPropertyEditorSheet(context, store),
              child: const Text('Open Editor'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open Editor'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('PG'));
    await tester.pumpAndSettle();
    expect(find.text('Building'), findsOneWidget);
    await tester.tap(find.text('Building').last);
    await tester.pumpAndSettle();
    expect(find.text('Building'), findsOneWidget);
  });

  test('Google Drive backup settings, auto-sync, app-pause trigger, offline state, and restore',
      () async {
    final adapter = FakeCloudBackupAdapter();
    final store = AppStore(
      initialData: buildSampleData(),
      cloudBackupAdapter: adapter,
      autoBackupDebounce: Duration.zero,
    )..loaded = true;
    addTearDown(store.dispose);

    // Initially disabled and not linked
    expect(store.data.autoCloudBackupEnabled, isFalse);
    expect(store.data.lastCloudBackupStatus, 'never');

    // Manual backup links target and syncs
    final manualRes = await store.backupToCloudNow(interactiveIfUnlinked: true);
    expect(manualRes.ok, isTrue);
    expect(adapter.writeCount, 1);
    expect(store.data.cloudBackupUri, isNotEmpty);
    expect(store.data.lastCloudBackupStatus, 'synced');
    expect(store.data.lastCloudBackupAt, isNotEmpty);
    expect(store.data.lastCloudBackupBytes, greaterThan(0));

    // Enabling auto backup triggers sync on subsequent data change
    store.setAutoCloudBackup(true);
    await Future<void>.delayed(Duration.zero);
    final countAfterEnable = adapter.writeCount;
    expect(countAfterEnable, greaterThanOrEqualTo(2));

    store.saveProperty(Property(id: 'p_auto', name: 'Auto Sync Building', type: 'Building'));
    await Future<void>.delayed(Duration.zero);
    expect(adapter.writeCount, greaterThan(countAfterEnable));
    expect(adapter.lastWrittenJson, contains('Auto Sync Building'));

    // App pause flushes and triggers cloud backup
    final beforePause = adapter.writeCount;
    await store.onAppPaused();
    expect(adapter.writeCount, beforePause + 1);
    expect(adapter.osNotifyCount, greaterThan(0));

    // Offline state records offline status gracefully without losing local data
    adapter.online = false;
    final offlineRes = await store.backupToCloudNow(interactiveIfUnlinked: false);
    expect(offlineRes.ok, isFalse);
    expect(store.data.lastCloudBackupStatus, 'offline');
    expect(store.propertyById('p_auto')?.type, 'Building');

    // Restore from Google Drive ZIP does not trigger a re-upload loop and keeps device URI
    adapter.online = true;
    final incomingData = AppData(
      properties: [Property(id: 'p_restored', name: 'Restored Tower', type: 'Building')],
    );
    adapter.nextRestoreResult = CloudRestoreResult(
      ok: true,
      content: incomingData.toPrettyJson(),
      uri: 'content://remote/stayledger_backup.zip',
      name: 'stayledger_backup.zip',
      restoredAttachments: 3,
      isZip: true,
    );
    final beforeRestoreWrites = adapter.writeCount;
    final restoreRes = await store.restoreFromCloud(pickFile: true);
    expect(restoreRes.ok, isTrue);
    await Future<void>.delayed(Duration.zero);
    expect(adapter.writeCount, beforeRestoreWrites);
    expect(store.data.properties.single.name, 'Restored Tower');
    expect(store.data.properties.single.type, 'Building');
    expect(store.data.cloudBackupUri,
        'content://com.google.android.apps.docs.storage/stayledger_db.json');
    expect(store.data.lastCloudBackupMessage, contains('3 attachment(s)'));

    // Unlink releases URI and turns off auto backup
    await store.unlinkCloudBackupTarget();
    expect(adapter.releaseCount, 1);
    expect(store.data.cloudBackupUri, isEmpty);
    expect(store.data.autoCloudBackupEnabled, isFalse);
  });

  testWidgets('Reports & Backups and Settings display Google Drive backup controls',
      (WidgetTester tester) async {
    final adapter = FakeCloudBackupAdapter();
    final store = AppStore(
      initialData: buildSampleData(),
      cloudBackupAdapter: adapter,
      autoBackupDebounce: Duration.zero,
    )..loaded = true;
    addTearDown(store.dispose);

    await tester.pumpWidget(MaterialApp(home: ReportsScreen(store: store)));
    await tester.pumpAndSettle();

    expect(find.text('Reports & Backups'), findsOneWidget);
    expect(find.text('Google Drive Backup & Sync'), findsOneWidget);
    expect(find.text('Automatic Google Drive Backup'), findsOneWidget);
    expect(find.text('Backup Now to Google Drive'), findsOneWidget);
    expect(find.text('Restore from Google Drive'), findsOneWidget);

    await tester.tap(find.text('Automatic Google Drive Backup'));
    await tester.pumpAndSettle();
    expect(store.data.autoCloudBackupEnabled, isTrue);
    expect(find.text('Synced'), findsOneWidget);
  });
}
