import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/models.dart';
import '../widgets/common.dart';
import 'cloud_backup_service.dart';
import 'local_io.dart';
import 'sample_data.dart';

class AppStore extends ChangeNotifier {
  AppData data;
  String? selectedPropertyId; // null => All Properties
  String dbPath = '';
  int dbSizeBytes = 0;
  bool loaded = false;

  final CloudBackupAdapter cloudBackupAdapter;
  final Duration autoBackupDebounce;
  bool isCloudSyncing = false;
  bool _hasPendingCloudSync = false;
  Timer? _autoBackupTimer;

  AppStore({
    AppData? initialData,
    CloudBackupAdapter? cloudBackupAdapter,
    this.autoBackupDebounce = const Duration(seconds: 2),
  })  : data = initialData ?? AppData(),
        cloudBackupAdapter =
            cloudBackupAdapter ?? const PlatformCloudBackupAdapter();

  @override
  void dispose() {
    _autoBackupTimer?.cancel();
    super.dispose();
  }

  Future<void> init({bool seedIfEmpty = true}) async {
    final dir = await LocalIo.getFilesDir();
    if (dir != null && dir.isNotEmpty) {
      dbPath = '$dir/stayledger_db.json';
      final file = File(dbPath);
      if (await file.exists()) {
        try {
          final raw = await file.readAsString();
          final decoded = jsonDecode(raw) as Map<String, dynamic>;
          data = AppData.fromJson(decoded);
          dbSizeBytes = await file.length();
        } catch (_) {
          // Attempt fallback from local .bak copy
          final bak = File('$dbPath.bak');
          if (await bak.exists()) {
            try {
              final raw = await bak.readAsString();
              data = AppData.fromJson(jsonDecode(raw) as Map<String, dynamic>);
            } catch (_) {
              data = seedIfEmpty ? buildSampleData() : AppData();
            }
          } else {
            data = seedIfEmpty ? buildSampleData() : AppData();
          }
        }
      } else if (seedIfEmpty) {
        data = buildSampleData();
        await _persist();
      }
    } else if (seedIfEmpty && data.properties.isEmpty) {
      data = buildSampleData();
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> _persistQueue = Future<void>.value();

  Future<void> _persist() {
    if (dbPath.isEmpty) return Future<void>.value();
    final next = _persistQueue.then((_) => _writeDbAtomically());
    _persistQueue = next.catchError((_) {});
    return next;
  }

  /// Waits for any queued atomic database writes to finish.
  Future<void> flush() => _persistQueue;

  Future<void> _writeDbAtomically() async {
    try {
      final file = File(dbPath);
      await file.parent.create(recursive: true);
      if (await file.exists()) {
        await file.copy('$dbPath.bak');
      }
      final tmp = File('$dbPath.tmp');
      final encoded = data.toPrettyJson();
      await tmp.writeAsString(encoded, flush: true);
      await tmp.rename(dbPath);
      dbSizeBytes = await file.length();
    } catch (_) {
      // Keep running in-memory if filesystem unavailable (e.g. widget test)
    }
  }

  void _commit({bool triggerCloudSync = true}) {
    notifyListeners();
    _persist();
    if (triggerCloudSync) {
      unawaited(cloudBackupAdapter.notifyOsBackupDataChanged());
      if (data.autoCloudBackupEnabled) {
        _scheduleAutoCloudBackup();
      }
    }
  }

  void _scheduleAutoCloudBackup() {
    _autoBackupTimer?.cancel();
    if (autoBackupDebounce == Duration.zero) {
      unawaited(backupToCloudNow(interactiveIfUnlinked: false, isAuto: true));
      return;
    }
    _autoBackupTimer = Timer(autoBackupDebounce, () {
      if (data.autoCloudBackupEnabled) {
        unawaited(backupToCloudNow(interactiveIfUnlinked: false, isAuto: true));
      }
    });
  }

  /// Flushes local writes and triggers an automatic cloud backup when the app pauses.
  Future<void> onAppPaused() async {
    await flush();
    await cloudBackupAdapter.notifyOsBackupDataChanged();
    if (data.autoCloudBackupEnabled && data.cloudBackupUri.isNotEmpty) {
      _autoBackupTimer?.cancel();
      await backupToCloudNow(interactiveIfUnlinked: false, isAuto: true);
    }
  }

  // ---------- Filtering helpers ----------
  void selectProperty(String? propertyId) {
    selectedPropertyId = propertyId;
    notifyListeners();
  }

  void toggleDarkMode([bool? enabled]) {
    data.darkMode = enabled ?? !data.darkMode;
    _commit();
  }

  bool _matchesProp(String propId) =>
      selectedPropertyId == null || propId == selectedPropertyId;

  List<Property> get visibleProperties =>
      data.properties.where((p) => _matchesProp(p.id)).toList();
  List<Room> get visibleRooms =>
      data.rooms.where((r) => _matchesProp(r.propertyId)).toList();
  List<Bed> get visibleBeds =>
      data.beds.where((b) => _matchesProp(b.propertyId)).toList();
  List<Tenant> get visibleTenants =>
      data.tenants.where((t) => _matchesProp(t.propertyId)).toList();
  List<Booking> get visibleBookings =>
      data.bookings.where((b) => _matchesProp(b.propertyId)).toList();
  List<DueItem> get visibleDues =>
      data.dues.where((d) => _matchesProp(d.propertyId)).toList();
  List<PaymentRecord> get visiblePayments =>
      data.payments.where((p) => _matchesProp(p.propertyId)).toList();
  List<ElectricityReading> get visibleReadings =>
      data.readings.where((r) => _matchesProp(r.propertyId)).toList();
  List<ElectricityBill> get visibleElectricityBills =>
      data.electricityBills.where((b) => _matchesProp(b.propertyId)).toList();
  List<ElectricityPayment> get visibleElectricityPayments =>
      data.electricityPayments.where((p) => _matchesProp(p.propertyId)).toList();
  List<ExpenseRecord> get visibleExpenses =>
      data.expenses.where((e) => _matchesProp(e.propertyId)).toList();
  List<StaffTask> get visibleTasks =>
      data.staffTasks.where((t) => _matchesProp(t.propertyId)).toList();

  Property? propertyById(String id) =>
      data.properties.where((e) => e.id == id).firstOrNull;
  Room? roomById(String? id) =>
      id == null ? null : data.rooms.where((e) => e.id == id).firstOrNull;
  Bed? bedById(String? id) =>
      id == null ? null : data.beds.where((e) => e.id == id).firstOrNull;
  Tenant? tenantById(String? id) =>
      id == null ? null : data.tenants.where((e) => e.id == id).firstOrNull;
  StaffMember? staffById(String? id) =>
      id == null ? null : data.staff.where((e) => e.id == id).firstOrNull;

  String propertyName(String id) => propertyById(id)?.name ?? 'Property';
  String roomLabel(String? id) {
    final r = roomById(id);
    return r == null ? '—' : 'Rm ${r.roomNumber}';
  }

  String bedFullLabel(String? roomId, String? bedId) {
    final r = roomById(roomId);
    final b = bedById(bedId);
    if (r == null && b == null) return '—';
    if (r != null) {
      final roomBeds = data.beds.where((e) => e.roomId == r.id).length;
      if (roomBeds <= 1 || b == null) return r.roomNumber;
      return '${r.roomNumber}-${b.label}';
    }
    return b?.label ?? '—';
  }

  List<Tenant> tenantsInRoom(String roomId, {bool activeOnly = true}) =>
      data.tenants
          .where((t) =>
              t.roomId == roomId &&
              (!activeOnly || t.status == 'active' || t.status == 'notice'))
          .toList();

  List<Booking> bookingsInRoom(String roomId, {bool activeOnly = true}) =>
      data.bookings
          .where((b) =>
              b.roomId == roomId && (!activeOnly || b.status == 'reserved'))
          .toList();

  String roomOccupancyStatus(String roomId) {
    final tenants = tenantsInRoom(roomId);
    if (tenants.any((t) => t.status == 'active')) return 'occupied';
    if (tenants.any((t) => t.status == 'notice')) return 'notice';
    if (bookingsInRoom(roomId).isNotEmpty) return 'reserved';
    final beds = data.beds.where((b) => b.roomId == roomId).toList();
    if (beds.isNotEmpty && beds.every((b) => b.status == 'blocked')) {
      return 'blocked';
    }
    return 'vacant';
  }

  // ---------- KPI Calculations ----------
  int get totalRooms => visibleRooms.length;
  int get occupiedRooms =>
      visibleRooms.where((r) => roomOccupancyStatus(r.id) == 'occupied').length;
  int get noticeRooms =>
      visibleRooms.where((r) => roomOccupancyStatus(r.id) == 'notice').length;
  int get vacantRooms =>
      visibleRooms.where((r) => roomOccupancyStatus(r.id) == 'vacant').length;
  int get reservedRooms =>
      visibleRooms.where((r) => roomOccupancyStatus(r.id) == 'reserved').length;
  int get blockedRooms =>
      visibleRooms.where((r) => roomOccupancyStatus(r.id) == 'blocked').length;
  double get roomOccupancyRate => totalRooms == 0
      ? 0
      : ((occupiedRooms + noticeRooms) / totalRooms * 100).clamp(0, 100);

  int get totalBeds => visibleBeds.length;
  int get occupiedBeds =>
      visibleBeds.where((b) => b.status == 'occupied').length;
  int get noticeBeds => visibleBeds.where((b) => b.status == 'notice').length;
  int get vacantBeds => visibleBeds.where((b) => b.status == 'vacant').length;
  int get reservedBeds =>
      visibleBeds.where((b) => b.status == 'reserved').length;
  int get blockedBeds => visibleBeds.where((b) => b.status == 'blocked').length;

  double get occupancyRate => totalRooms == 0 ? 0 : roomOccupancyRate;

  /// Returns the tenant's next due date (YYYY-MM-DD), preferring the earliest
  /// unpaid/partial due item, or computing the next move-in anniversary due date.
  String nextDueDateForTenant(Tenant t, {String? asOfIso}) {
    final todayStr = asOfIso ?? todayIso();
    final todayDt = DateTime.tryParse(todayStr) ?? DateTime.now();
    final today = DateTime(todayDt.year, todayDt.month, todayDt.day);

    final unpaid = data.dues
        .where((d) => d.tenantId == t.id && d.balance > 0.01)
        .toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    if (unpaid.isNotEmpty) return unpaid.first.dueDate;

    final firstDueStr = t.firstDueDate;
    final firstDueDt = DateTime.tryParse(firstDueStr);
    if (firstDueDt != null && !today.isAfter(firstDueDt)) {
      return firstDueStr;
    }

    final thisMonthDue = clampedDateInMonth(
      today.year,
      today.month,
      t.effectiveDueDay,
    );
    final thisMonthKey = formatMonthKey(today);
    final thisMonthPaid = data.dues.any((d) =>
        d.tenantId == t.id &&
        d.monthKey == thisMonthKey &&
        d.category == 'Rent' &&
        d.balance <= 0.01);

    if (!thisMonthPaid && !thisMonthDue.isBefore(today)) {
      return formatIsoDate(thisMonthDue);
    }
    return formatIsoDate(
      clampedDateInMonth(today.year, today.month + 1, t.effectiveDueDay),
    );
  }

  /// Summarizes a tenant's current payment status for room cards and alerts.
  ({String status, String label, String dueDate, double amount})
      tenantPaymentSummary(Tenant t, {String? asOfIso}) {
    final todayStr = asOfIso ?? todayIso();
    final todayDt = DateTime.tryParse(todayStr) ?? DateTime.now();
    final today = DateTime(todayDt.year, todayDt.month, todayDt.day);

    final unpaid = data.dues
        .where((d) => d.tenantId == t.id && d.balance > 0.01)
        .toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));

    if (unpaid.isNotEmpty) {
      final earliest = unpaid.first;
      final totalBal = unpaid.fold(0.0, (a, b) => a + b.balance);
      final dueDt = DateTime.tryParse(earliest.dueDate);
      final st = earliest.statusAt(todayStr);
      if (st == 'overdue') {
        return (
          status: 'overdue',
          label: 'Overdue',
          dueDate: earliest.dueDate,
          amount: totalBal,
        );
      }
      if (st == 'partial') {
        return (
          status: 'partial',
          label: 'Partial',
          dueDate: earliest.dueDate,
          amount: totalBal,
        );
      }
      if (dueDt != null && dueDt.difference(today).inDays <= 7) {
        return (
          status: 'pending',
          label: 'Due Soon',
          dueDate: earliest.dueDate,
          amount: totalBal,
        );
      }
      return (
        status: 'upcoming',
        label: 'Upcoming',
        dueDate: earliest.dueDate,
        amount: totalBal,
      );
    }

    final nextDue = nextDueDateForTenant(t, asOfIso: todayStr);
    final hasAnyPaid = data.dues
        .any((d) => d.tenantId == t.id && d.category == 'Rent' && d.balance <= 0.01);
    return (
      status: hasAnyPaid ? 'paid' : 'upcoming',
      label: hasAnyPaid ? 'Paid' : 'Upcoming',
      dueDate: nextDue,
      amount: t.monthlyRent,
    );
  }

  /// Active/notice tenants with rent due within [withinDays] days (excluding already overdue).
  List<({Tenant tenant, String dueDate, double amount, int daysUntil, bool isOverdue})>
      upcomingDueAlerts({int withinDays = 7, String? asOfIso}) {
    final todayStr = asOfIso ?? todayIso();
    final todayDt = DateTime.tryParse(todayStr) ?? DateTime.now();
    final today = DateTime(todayDt.year, todayDt.month, todayDt.day);
    final alerts =
        <({Tenant tenant, String dueDate, double amount, int daysUntil, bool isOverdue})>[];

    for (final t in visibleTenants) {
      if (t.status != 'active' && t.status != 'notice') continue;
      final summary = tenantPaymentSummary(t, asOfIso: todayStr);
      if (summary.status == 'paid') continue;
      final dueDt = DateTime.tryParse(summary.dueDate);
      if (dueDt == null) continue;
      final normalizedDue = DateTime(dueDt.year, dueDt.month, dueDt.day);
      final diff = normalizedDue.difference(today).inDays;
      if (diff <= withinDays) {
        alerts.add((
          tenant: t,
          dueDate: summary.dueDate,
          amount: summary.amount,
          daysUntil: diff,
          isOverdue: diff < 0,
        ));
      }
    }
    alerts.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return alerts;
  }

  double expectedForMonth(String monthKey) => visibleDues
      .where((d) => d.monthKey == monthKey && d.category != 'Electricity')
      .fold(0.0, (a, b) => a + b.totalDue);

  double collectedForMonth(String monthKey) => visiblePayments
      .where((p) =>
          p.paidDate.startsWith(monthKey) && p.category != 'Electricity')
      .fold(0.0, (a, b) => a + b.amount);

  double get totalPendingDues => visibleDues
      .where((d) => d.category != 'Electricity')
      .fold(0.0, (a, b) => a + b.balance);

  double get totalOverdueDues {
    final today = todayIso();
    return visibleDues
        .where((d) => d.category != 'Electricity' && d.statusAt(today) == 'overdue')
        .fold(0.0, (a, b) => a + b.balance);
  }

  double get totalElectricityBilled =>
      visibleElectricityBills.fold(0.0, (a, b) => a + b.totalAmount);

  double get totalElectricityCollected =>
      visibleElectricityPayments.fold(0.0, (a, b) => a + b.amount);

  double get totalPendingElectricityDues =>
      visibleElectricityBills.fold(0.0, (a, b) => a + b.balance);

  double expensesForMonth(String monthKey) => visibleExpenses
      .where((e) => e.date.startsWith(monthKey))
      .fold(0.0, (a, b) => a + b.amount);

  double pendingForTenant(String tenantId) => data.dues
      .where((d) => d.tenantId == tenantId && d.category != 'Electricity')
      .fold(0.0, (a, b) => a + b.balance);

  // ---------- Property, Floor, Room & Bed CRUD ----------
  static List<String> generateRoomNumbers({
    String prefix = '',
    required int startNumber,
    required int count,
    int padWidth = 0,
  }) {
    final safeCount = count.clamp(0, 100);
    final cleanPrefix = prefix.trim();
    return [
      for (var i = 0; i < safeCount; i++)
        '$cleanPrefix${(startNumber + i).toString().padLeft(padWidth, '0')}',
    ];
  }

  /// Returns an ordered list of floors for [propertyId], combining configured
  /// [Property.floors] with any legacy [Room.floor] numbers for backward
  /// compatibility.
  List<FloorConfig> floorsForProperty(String propertyId) {
    final p = propertyById(propertyId);
    final byNum = <int, FloorConfig>{};
    if (p != null) {
      for (final f in p.floors) {
        byNum[f.number] = f.copy();
      }
    }
    for (final r in data.rooms) {
      if (r.propertyId == propertyId && !byNum.containsKey(r.floor)) {
        byNum[r.floor] = FloorConfig(
          number: r.floor,
          label: defaultFloorLabel(r.floor),
        );
      }
    }
    final list = byNum.values.toList()
      ..sort((a, b) => a.number.compareTo(b.number));
    return list;
  }

  String floorLabelFor(String propertyId, int floorNumber) =>
      propertyById(propertyId)?.floorLabel(floorNumber) ??
      defaultFloorLabel(floorNumber);

  int nextFloorNumber(String propertyId) {
    final existing = floorsForProperty(propertyId);
    if (existing.isEmpty) return 0;
    return existing.last.number + 1;
  }

  int roomCountOnFloor(String propertyId, int floorNumber) => data.rooms
      .where((r) => r.propertyId == propertyId && r.floor == floorNumber)
      .length;

  Set<String> existingRoomNumbers(String propertyId) => data.rooms
      .where((r) => r.propertyId == propertyId)
      .map((r) => r.roomNumber.trim().toLowerCase())
      .toSet();

  void _materializeFloors(Property p) {
    final byNum = <int, FloorConfig>{
      for (final f in p.floors) f.number: f,
    };
    for (final r in data.rooms) {
      if (r.propertyId == p.id && !byNum.containsKey(r.floor)) {
        byNum[r.floor] = FloorConfig(
          number: r.floor,
          label: defaultFloorLabel(r.floor),
        );
      }
    }
    p.floors = byNum.values.toList()
      ..sort((a, b) => a.number.compareTo(b.number));
  }

  /// Adds a floor to [propertyId]. Returns false if property is missing or
  /// the floor number already exists.
  bool addFloor(String propertyId, {int? number, String? label}) {
    final p = propertyById(propertyId);
    if (p == null) return false;
    _materializeFloors(p);
    final floorNum = number ?? (p.floors.isEmpty ? 0 : p.floors.last.number + 1);
    if (p.floors.any((f) => f.number == floorNum)) return false;
    final cleanLabel = (label ?? '').trim();
    p.floors.add(FloorConfig(
      number: floorNum,
      label: cleanLabel.isEmpty ? defaultFloorLabel(floorNum) : cleanLabel,
    ));
    p.floors.sort((a, b) => a.number.compareTo(b.number));
    _commit();
    return true;
  }

  /// Renames an existing floor label on [propertyId].
  bool renameFloor(String propertyId, int floorNumber, String newLabel) {
    final p = propertyById(propertyId);
    final cleanLabel = newLabel.trim();
    if (p == null || cleanLabel.isEmpty) return false;
    _materializeFloors(p);
    final target = p.floors.where((f) => f.number == floorNumber).firstOrNull;
    if (target == null) return false;
    target.label = cleanLabel;
    _commit();
    return true;
  }

  /// Removes a floor from [propertyId] only if no rooms exist on it.
  bool removeFloor(String propertyId, int floorNumber) {
    final p = propertyById(propertyId);
    if (p == null) return false;
    if (roomCountOnFloor(propertyId, floorNumber) > 0) return false;
    _materializeFloors(p);
    final before = p.floors.length;
    p.floors.removeWhere((f) => f.number == floorNumber);
    if (p.floors.length == before) return false;
    _commit();
    return true;
  }

  void saveProperty(Property p) {
    p.floors.sort((a, b) => a.number.compareTo(b.number));
    final idx = data.properties.indexWhere((e) => e.id == p.id);
    if (idx >= 0) {
      data.properties[idx] = p;
    } else {
      data.properties.add(p);
    }
    _commit();
  }

  void addRoomWithBeds({
    required String propertyId,
    required int floor,
    required String roomNumber,
    required String sharingType,
    required int bedCount,
    required double defaultRent,
    required double defaultDeposit,
    bool isAc = false,
    bool hasAttachedBath = true,
    String meterId = '',
    double flatElectricityPerBed = 0,
    List<String> amenities = const ['Wi-Fi', 'Wardrobe'],
  }) {
    final room = Room(
      id: newId('rm'),
      propertyId: propertyId,
      floor: floor,
      roomNumber: roomNumber,
      sharingType: sharingType,
      defaultRent: defaultRent,
      defaultDeposit: defaultDeposit,
      isAc: isAc,
      hasAttachedBath: hasAttachedBath,
      meterId: meterId,
      flatElectricityPerBed: flatElectricityPerBed,
      amenities: amenities,
    );
    data.rooms.add(room);
    for (var i = 0; i < bedCount; i++) {
      final label = String.fromCharCode(65 + i);
      data.beds.add(Bed(
        id: newId('bed'),
        propertyId: propertyId,
        roomId: room.id,
        label: label,
      ));
    }
    _commit();
  }

  /// Bulk-creates multiple rooms (and their beds) on a single floor in one
  /// atomic commit. Skips duplicate room numbers on the same property when
  /// [skipDuplicates] is true. Returns the newly created rooms.
  List<Room> bulkAddRooms({
    required String propertyId,
    required int floor,
    required int count,
    String prefix = '',
    int startNumber = 1,
    int padWidth = 0,
    required String sharingType,
    required int bedCount,
    required double defaultRent,
    required double defaultDeposit,
    bool isAc = false,
    bool hasAttachedBath = true,
    String meterPrefix = '',
    double flatElectricityPerBed = 0,
    List<String> amenities = const ['Wi-Fi', 'Wardrobe'],
    bool skipDuplicates = true,
  }) {
    final p = propertyById(propertyId);
    if (p == null) return const [];
    final safeCount = count.clamp(0, 100);
    if (safeCount == 0) return const [];
    final safeBeds = bedCount.clamp(1, 12);

    _materializeFloors(p);
    if (!p.floors.any((f) => f.number == floor)) {
      p.floors.add(FloorConfig(number: floor, label: defaultFloorLabel(floor)));
      p.floors.sort((a, b) => a.number.compareTo(b.number));
    }

    final existing = existingRoomNumbers(propertyId);
    final numbers = generateRoomNumbers(
      prefix: prefix,
      startNumber: startNumber,
      count: safeCount,
      padWidth: padWidth,
    );
    final cleanMeterPrefix = meterPrefix.trim();
    final created = <Room>[];

    for (final numStr in numbers) {
      final key = numStr.trim().toLowerCase();
      if (skipDuplicates && existing.contains(key)) continue;
      existing.add(key);

      final room = Room(
        id: newId('rm'),
        propertyId: propertyId,
        floor: floor,
        roomNumber: numStr,
        sharingType: sharingType,
        defaultRent: defaultRent,
        defaultDeposit: defaultDeposit,
        isAc: isAc,
        hasAttachedBath: hasAttachedBath,
        meterId: cleanMeterPrefix.isEmpty ? '' : '$cleanMeterPrefix$numStr',
        flatElectricityPerBed: flatElectricityPerBed,
        amenities: List<String>.from(amenities),
      );
      data.rooms.add(room);
      created.add(room);
      for (var i = 0; i < safeBeds; i++) {
        data.beds.add(Bed(
          id: newId('bed'),
          propertyId: propertyId,
          roomId: room.id,
          label: String.fromCharCode(65 + i),
        ));
      }
    }

    if (created.isNotEmpty) {
      _commit();
    }
    return created;
  }

  void toggleBlockBed(String bedId, {String reason = ''}) {
    final b = bedById(bedId);
    if (b == null) return;
    if (b.status == 'vacant') {
      b.status = 'blocked';
      b.blockReason = reason.isEmpty ? 'Maintenance' : reason;
    } else if (b.status == 'blocked') {
      b.status = 'vacant';
      b.blockReason = '';
    }
    _commit();
  }

  void toggleBlockRoom(String roomId, {String reason = ''}) {
    final beds = data.beds.where((b) => b.roomId == roomId).toList();
    if (beds.isEmpty) {
      final b = _allocateBedForRoom(roomId);
      if (b == null) return;
      b.status = 'blocked';
      b.blockReason = reason.isEmpty ? 'Maintenance' : reason;
      _commit();
      return;
    }
    final allBlocked = beds.every((b) => b.status == 'blocked');
    if (allBlocked) {
      for (final b in beds) {
        b.status = 'vacant';
        b.blockReason = '';
      }
      _commit();
    } else if (tenantsInRoom(roomId).isEmpty && bookingsInRoom(roomId).isEmpty) {
      for (final b in beds) {
        b.status = 'blocked';
        b.blockReason = reason.isEmpty ? 'Maintenance' : reason;
      }
      _commit();
    }
  }

  /// Finds a vacant internal Bed slot in [roomId], or creates one automatically
  /// so rooms can host 1 primary tenant or multiple co-tenants effortlessly.
  Bed? _allocateBedForRoom(String roomId) {
    final r = roomById(roomId);
    if (r == null) return null;
    final vacant = data.beds
        .where((b) => b.roomId == roomId && b.status == 'vacant')
        .firstOrNull;
    if (vacant != null) return vacant;
    final existing = data.beds.where((b) => b.roomId == roomId).length;
    final label = String.fromCharCode(65 + existing);
    final created = Bed(
      id: newId('bed'),
      propertyId: r.propertyId,
      roomId: roomId,
      label: label,
    );
    data.beds.add(created);
    return created;
  }

  void addBedToRoom(String roomId) {
    final r = roomById(roomId);
    if (r == null) return;
    final existing = data.beds.where((b) => b.roomId == roomId).length;
    final label = String.fromCharCode(65 + existing);
    data.beds.add(Bed(
      id: newId('bed'),
      propertyId: r.propertyId,
      roomId: roomId,
      label: label,
    ));
    _commit();
  }

  /// Removes a property and all records scoped to it.
  void deleteProperty(String propertyId) {
    data.properties.removeWhere((p) => p.id == propertyId);
    data.rooms.removeWhere((r) => r.propertyId == propertyId);
    data.beds.removeWhere((b) => b.propertyId == propertyId);
    final removedTenantIds = data.tenants
        .where((t) => t.propertyId == propertyId)
        .map((t) => t.id)
        .toSet();
    data.tenants.removeWhere((t) => t.propertyId == propertyId);
    data.bookings.removeWhere((b) => b.propertyId == propertyId);
    data.dues.removeWhere((d) => d.propertyId == propertyId);
    data.payments.removeWhere((p) => p.propertyId == propertyId);
    data.readings.removeWhere((r) => r.propertyId == propertyId);
    data.electricityBills.removeWhere((b) => b.propertyId == propertyId);
    data.electricityPayments.removeWhere((p) => p.propertyId == propertyId);
    data.expenses.removeWhere((e) => e.propertyId == propertyId);
    data.staffTasks.removeWhere((t) => t.propertyId == propertyId);
    data.settlements.removeWhere((s) => s.propertyId == propertyId);
    for (final s in data.staff) {
      s.assignedPropertyIds.remove(propertyId);
    }
    if (selectedPropertyId == propertyId) selectedPropertyId = null;
    _commit();
  }

  void updateRoom(Room room) {
    final idx = data.rooms.indexWhere((r) => r.id == room.id);
    if (idx >= 0) {
      data.rooms[idx] = room;
      _commit();
    }
  }

  /// Deletes a room if none of its beds are occupied, on notice, or reserved.
  /// Returns true if deleted.
  bool deleteRoom(String roomId) {
    final beds = data.beds.where((b) => b.roomId == roomId).toList();
    final hasActive = beds.any((b) =>
        b.status == 'occupied' ||
        b.status == 'notice' ||
        b.status == 'reserved');
    if (hasActive) return false;
    data.beds.removeWhere((b) => b.roomId == roomId);
    data.readings.removeWhere((r) => r.roomId == roomId);
    data.electricityBills.removeWhere((b) => b.roomId == roomId);
    data.electricityPayments.removeWhere((p) => p.roomId == roomId);
    data.rooms.removeWhere((r) => r.id == roomId);
    _commit();
    return true;
  }

  /// Deletes a bed if it is vacant or blocked. Returns true if deleted.
  bool deleteBed(String bedId) {
    final b = bedById(bedId);
    if (b == null) return false;
    if (b.status == 'occupied' ||
        b.status == 'notice' ||
        b.status == 'reserved') {
      return false;
    }
    data.beds.removeWhere((e) => e.id == bedId);
    _commit();
    return true;
  }

  // ---------- Tenant Onboarding / Lifecycle ----------
  void addTenant(
    Tenant tenant, {
    bool generateFirstMonthRent = true,
    double tokenPaid = 0,
    String? convertBookingId,
  }) {
    if (tenant.rentStartDate.trim().isEmpty) {
      tenant.rentStartDate = tenant.joinDate;
    }
    if (tenant.rentCycleDay < 1 || tenant.rentCycleDay > 31) {
      tenant.rentCycleDay = dayOfMonthFromIso(tenant.effectiveRentStartDate);
    }
    Bed? b = tenant.bedId.isEmpty ? null : bedById(tenant.bedId);
    if (b == null && convertBookingId != null) {
      final bk =
          data.bookings.where((e) => e.id == convertBookingId).firstOrNull;
      if (bk != null && bk.bedId.isNotEmpty) {
        b = bedById(bk.bedId);
      }
    }
    b ??= _allocateBedForRoom(tenant.roomId);
    if (b != null) {
      b.status = 'occupied';
      b.tenantId = tenant.id;
      b.bookingId = null;
      b.blockReason = '';
      tenant.bedId = b.id;
    }
    data.tenants.add(tenant);

    if (convertBookingId != null) {
      final bk =
          data.bookings.where((e) => e.id == convertBookingId).firstOrNull;
      if (bk != null) bk.status = 'converted';
    }

    if (generateFirstMonthRent) {
      final firstDueIso = tenant.firstDueDate;
      final firstMk = firstDueIso.substring(0, 7);
      final rentDue = DueItem(
        id: newId('due'),
        propertyId: tenant.propertyId,
        tenantId: tenant.id,
        monthKey: firstMk,
        category: 'Rent',
        title: 'Rent - ${monthLabel(firstMk)}',
        amount: tenant.monthlyRent,
        paidAmount: tokenPaid.clamp(0, tenant.monthlyRent),
        dueDate: firstDueIso,
        notes: tokenPaid > 0 ? 'Adjusted from booking token' : '',
      );
      data.dues.add(rentDue);
      if (tokenPaid > 0) {
        data.payments.add(PaymentRecord(
          id: newId('pay'),
          receiptNo: _nextReceiptNo(),
          propertyId: tenant.propertyId,
          tenantId: tenant.id,
          dueId: rentDue.id,
          category: 'Token/Rent',
          amount: tokenPaid,
          mode: 'Cash',
          paidDate: todayIso(),
          notes: 'Converted booking token',
        ));
      }
    }
    _commit();
  }

  void updateTenant(Tenant t) {
    final idx = data.tenants.indexWhere((e) => e.id == t.id);
    if (idx >= 0) {
      data.tenants[idx] = t;
      _commit();
    }
  }

  void transferTenantRoom(String tenantId, String newRoomId) {
    final targetBed = _allocateBedForRoom(newRoomId);
    if (targetBed == null) return;
    transferTenantBed(tenantId, targetBed.id);
  }

  void transferTenantBed(String tenantId, String newBedId) {
    final t = tenantById(tenantId);
    final newBed = bedById(newBedId);
    if (t == null || newBed == null || newBed.status != 'vacant') return;

    final oldLabel = bedFullLabel(t.roomId, t.bedId);
    final oldBed = bedById(t.bedId);
    if (oldBed != null && oldBed.tenantId == t.id) {
      oldBed.status = 'vacant';
      oldBed.tenantId = null;
    }

    newBed.status = t.status == 'notice' ? 'notice' : 'occupied';
    newBed.tenantId = t.id;
    t.propertyId = newBed.propertyId;
    t.roomId = newBed.roomId;
    t.bedId = newBed.id;
    final newLabel = bedFullLabel(t.roomId, t.bedId);
    t.transferHistory.add('${todayIso()}: $oldLabel → $newLabel');
    _commit();
  }

  void putTenantOnNotice(
    String tenantId, {
    required String expectedMoveOutDate,
    String reason = '',
  }) {
    final t = tenantById(tenantId);
    if (t == null) return;
    t.status = 'notice';
    t.noticeDate = todayIso();
    t.expectedMoveOutDate = expectedMoveOutDate;
    t.noticeReason = reason;
    if (t.keyHandoverPin.isEmpty) {
      final pin = (1000 + (DateTime.now().millisecondsSinceEpoch % 9000))
          .toString();
      t.keyHandoverPin = pin;
    }
    final b = bedById(t.bedId);
    if (b != null) b.status = 'notice';
    _commit();
  }

  void extendTenantStay(String tenantId, String newEndDate) {
    final t = tenantById(tenantId);
    if (t == null) return;
    t.status = 'active';
    t.noticeDate = null;
    t.expectedMoveOutDate = null;
    t.agreementEndDate = newEndDate;
    final b = bedById(t.bedId);
    if (b != null) b.status = 'occupied';
    _commit();
  }

  void completeMoveOut({
    required String tenantId,
    required double unpaidRent,
    required double unpaidUtility,
    required double damageCharge,
    required double noticeShortfall,
    required double otherDeduction,
    bool keyHandoverVerified = true,
    bool blacklist = false,
    String blacklistReason = '',
    String notes = '',
  }) {
    final t = tenantById(tenantId);
    if (t == null) return;

    final settlement = DepositSettlement(
      id: newId('set'),
      tenantId: t.id,
      propertyId: t.propertyId,
      depositHeld: t.securityDeposit,
      unpaidRent: unpaidRent,
      unpaidUtility: unpaidUtility,
      damageCharge: damageCharge,
      noticeShortfall: noticeShortfall,
      otherDeduction: otherDeduction,
      settledDate: todayIso(),
      notes: notes,
    );
    data.settlements.add(settlement);

    final b = bedById(t.bedId);
    if (b != null && b.tenantId == t.id) {
      b.status = 'vacant';
      b.tenantId = null;
    }

    t.keyHandoverDone = keyHandoverVerified;
    t.actualMoveOutDate = todayIso();
    t.status = blacklist ? 'blacklisted' : 'old';
    if (blacklist) {
      t.blacklistReason =
          blacklistReason.isEmpty ? 'Flagged during move-out' : blacklistReason;
    }
    _commit();
  }

  void toggleBlacklist(String tenantId, {String reason = ''}) {
    final t = tenantById(tenantId);
    if (t == null) return;
    if (t.status == 'blacklisted') {
      t.status = 'old';
      t.blacklistReason = '';
    } else {
      t.status = 'blacklisted';
      t.blacklistReason = reason.isEmpty ? 'Manual flag' : reason;
      final b = bedById(t.bedId);
      if (b != null && b.tenantId == t.id) {
        b.status = 'vacant';
        b.tenantId = null;
      }
    }
    _commit();
  }

  /// Releases any occupied bed and removes the tenant along with linked records.
  void deleteTenant(String tenantId) {
    final t = tenantById(tenantId);
    if (t == null) return;
    final b = bedById(t.bedId);
    if (b != null && b.tenantId == t.id) {
      b.status = 'vacant';
      b.tenantId = null;
    }
    data.tenants.removeWhere((e) => e.id == tenantId);
    data.dues.removeWhere((d) => d.tenantId == tenantId);
    data.payments.removeWhere((p) => p.tenantId == tenantId);
    data.settlements.removeWhere((s) => s.tenantId == tenantId);
    _commit();
  }

  // ---------- Bookings ----------
  void addBooking(Booking booking) {
    final b = booking.bedId.isEmpty
        ? _allocateBedForRoom(booking.roomId)
        : bedById(booking.bedId);
    if (b != null) {
      if (b.status == 'vacant') {
        b.status = 'reserved';
        b.bookingId = booking.id;
      }
      booking.bedId = b.id;
    }
    data.bookings.add(booking);
    _commit();
  }

  void cancelBooking(String bookingId) {
    final bk = data.bookings.where((e) => e.id == bookingId).firstOrNull;
    if (bk == null) return;
    bk.status = 'cancelled';
    final b = bedById(bk.bedId);
    if (b != null && b.bookingId == bk.id) {
      b.status = 'vacant';
      b.bookingId = null;
    }
    _commit();
  }

  // ---------- Rent Cycle, Late Fees, Payments ----------
  String _nextReceiptNo() {
    final year = DateTime.now().year;
    final seq = data.receiptSeq.toString().padLeft(4, '0');
    data.receiptSeq++;
    return 'SL-$year-$seq';
  }

  /// Generates rent dues for active/notice tenants for [monthKey] (idempotent),
  /// honoring each tenant's individual move-in date, due day (with month-end
  /// clamping), and monthly rent amount. Returns count of newly generated dues.
  int generateMonthlyRentCycle(String monthKey, {bool includeFlatElec = true}) {
    int created = 0;
    for (final t in visibleTenants) {
      if (t.status != 'active' && t.status != 'notice') continue;
      // First monthly rent cycle begins based on rentStartDate (defaults to move-in anniversary).
      final startAnchor = t.effectiveRentStartDate;
      if (startAnchor.isNotEmpty && DateTime.tryParse(startAnchor) != null) {
        final firstCycleMk =
            firstRentCycleMonthKey(t.joinDate, startAnchor, t.effectiveDueDay);
        if (monthKey.compareTo(firstCycleMk) < 0) continue;
      }
      final dueDate = dueDateForMonth(monthKey, t.effectiveDueDay);
      final exists = data.dues.any((d) =>
          d.tenantId == t.id && d.monthKey == monthKey && d.category == 'Rent');
      if (!exists) {
        data.dues.add(DueItem(
          id: newId('due'),
          propertyId: t.propertyId,
          tenantId: t.id,
          monthKey: monthKey,
          category: 'Rent',
          title: 'Rent - ${monthLabel(monthKey)}',
          amount: t.monthlyRent,
          dueDate: dueDate,
        ));
        created++;
      }
    }
    if (created > 0) _commit();
    return created;
  }

  /// Calculates and applies late fees according to each property's rules and
  /// each due's tenant-specific due date.
  int applyLateFees({String? asOfIso}) {
    final rawToday = asOfIso != null ? DateTime.tryParse(asOfIso) : null;
    final now = rawToday ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    int updated = 0;
    for (final d in visibleDues) {
      if (d.category != 'Rent' || d.balance <= 0.01) continue;
      final prop = propertyById(d.propertyId);
      if (prop == null || prop.lateFeeType == 'none') continue;
      final parsedDue = DateTime.tryParse(d.dueDate);
      if (parsedDue == null) continue;
      final dueDt = DateTime(parsedDue.year, parsedDue.month, parsedDue.day);
      final graceEnd = dueDt.add(Duration(days: prop.graceDays));
      if (!today.isAfter(graceEnd)) continue;
      final lateDays = today.difference(graceEnd).inDays;
      if (lateDays <= 0) continue;

      double fee = 0;
      switch (prop.lateFeeType) {
        case 'flat':
          fee = prop.lateFeeAmount;
          break;
        case 'per_day':
          fee = prop.lateFeeAmount * lateDays;
          break;
        case 'per_day_capped':
          fee = (prop.lateFeeAmount * lateDays).clamp(0, prop.lateFeeCap);
          break;
      }
      if (fee > d.lateFeeApplied) {
        d.lateFeeApplied = fee;
        updated++;
      }
    }
    if (updated > 0) _commit();
    return updated;
  }

  PaymentRecord recordPayment({
    required String tenantId,
    String? dueId,
    required String category,
    required double amount,
    required String mode,
    String utrRef = '',
    String collectedBy = 'Owner',
    String? paidDate,
    String notes = '',
  }) {
    final t = tenantById(tenantId)!;
    if (dueId != null) {
      final due = data.dues.where((d) => d.id == dueId).firstOrNull;
      if (due != null) {
        due.paidAmount = (due.paidAmount + amount).clamp(0, due.totalDue);
      }
    }
    final rec = PaymentRecord(
      id: newId('pay'),
      receiptNo: _nextReceiptNo(),
      propertyId: t.propertyId,
      tenantId: tenantId,
      dueId: dueId,
      category: category,
      amount: amount,
      mode: mode,
      utrRef: utrRef,
      collectedBy: collectedBy,
      paidDate: paidDate ?? todayIso(),
      notes: notes,
    );
    data.payments.insert(0, rec);
    _commit();
    return rec;
  }

  void addCustomDue(DueItem due) {
    data.dues.insert(0, due);
    _commit();
  }

  void updateDue(DueItem due) {
    final idx = data.dues.indexWhere((d) => d.id == due.id);
    if (idx >= 0) {
      data.dues[idx] = due;
      _commit();
    }
  }

  void deleteDue(String dueId) {
    data.dues.removeWhere((d) => d.id == dueId);
    for (final p in data.payments) {
      if (p.dueId == dueId) p.dueId = null;
    }
    _commit();
  }

  /// Voids a payment record and rolls back paidAmount on its linked due item.
  void deletePayment(String paymentId) {
    final p = data.payments.where((e) => e.id == paymentId).firstOrNull;
    if (p == null) return;
    if (p.dueId != null) {
      final due = data.dues.where((d) => d.id == p.dueId).firstOrNull;
      if (due != null) {
        due.paidAmount = (due.paidAmount - p.amount).clamp(0, due.totalDue);
      }
    }
    data.payments.removeWhere((e) => e.id == paymentId);
    _commit();
  }

  String buildReceiptText(PaymentRecord p) {
    final t = tenantById(p.tenantId);
    final prop = propertyById(p.propertyId);
    final buf = StringBuffer()
      ..writeln('========================================')
      ..writeln('         RENT PAYMENT RECEIPT           ')
      ..writeln('========================================')
      ..writeln('Property   : ${prop?.name ?? ''}')
      ..writeln('Address    : ${prop?.address ?? ''}')
      ..writeln('Owner      : ${prop?.ownerName ?? ''} (${prop?.ownerPhone ?? ''})')
      ..writeln('----------------------------------------')
      ..writeln('Receipt No : ${p.receiptNo}')
      ..writeln('Date       : ${shortDate(p.paidDate)}')
      ..writeln('Tenant     : ${t?.fullName ?? ''}')
      ..writeln('Room       : ${roomLabel(t?.roomId)}')
      ..writeln('Category   : ${p.category}')
      ..writeln('Amount Paid: ${fmtMoney(p.amount)}')
      ..writeln('Mode       : ${p.mode}');
    if (p.utrRef.isNotEmpty) buf.writeln('UTR / Ref  : ${p.utrRef}');
    buf.writeln('Collected  : ${p.collectedBy}');
    if (p.notes.isNotEmpty) buf.writeln('Notes      : ${p.notes}');
    buf
      ..writeln('----------------------------------------')
      ..writeln('Generated locally by StayLedger')
      ..writeln('Local-first record • Open Source (MIT)');
    return buf.toString();
  }

  String buildAgreementText(Tenant t) {
    final prop = propertyById(t.propertyId);
    return '''
========================================
        LEAVE & LICENSE SUMMARY
========================================
Property     : ${prop?.name ?? ''}
Address      : ${prop?.address ?? ''}
Owner        : ${prop?.ownerName ?? ''} (${prop?.ownerPhone ?? ''})
----------------------------------------
Tenant Name  : ${t.fullName}
Phone        : ${t.phone}
Guardian     : ${t.guardianName} (${t.guardianPhone})
Permanent Ad.: ${t.permanentAddress}
Room         : ${roomLabel(t.roomId)}
----------------------------------------
Move-In Date : ${shortDate(t.joinDate)}
Rent Start   : ${shortDate(t.effectiveRentStartDate)}
Start Date   : ${shortDate(t.agreementStartDate.isEmpty ? t.effectiveRentStartDate : t.agreementStartDate)}
End Date     : ${shortDate(t.agreementEndDate)}
Monthly Rent : ${fmtMoney(t.monthlyRent)} (Due on ${ordinalDay(t.effectiveDueDay)} of every month)
Deposit Held : ${fmtMoney(t.securityDeposit)}
Lock-in      : ${t.lockInMonths} months
Notice Period: ${t.noticeDays} days
Late Fee Rule: ${prop?.lateFeeType ?? 'none'} (${fmtMoney(prop?.lateFeeAmount ?? 0)}, grace ${prop?.graceDays ?? 0}d)
Elec. Rate   : ${fmtMoney(prop?.electricityRate ?? 0)} / kWh (per sub-meter)
----------------------------------------
Police Verif.: ${t.policeVerificationStatus.toUpperCase()}
Notes        : ${t.agreementNotes}
----------------------------------------
Owner Signature: _______________________
Tenant Signature: ______________________
Date: ${todayIso()}

Prepared offline with StayLedger (Open Source)
''';
  }

  String buildReminderText(Tenant t) {
    final pending =
        data.dues.where((d) => d.tenantId == t.id && d.balance > 0.01).toList();
    final total = pending.fold(0.0, (a, b) => a + b.balance);
    final prop = propertyById(t.propertyId);
    final lines = pending
        .map((d) => '- ${d.title}: ${fmtMoney(d.balance)} (Due ${shortDate(d.dueDate)})')
        .join('\n');
    return 'Hello ${t.fullName},\n'
        'This is a friendly reminder from ${prop?.name ?? 'StayLedger'} regarding pending dues for ${roomLabel(t.roomId)}:\n'
        '$lines\n'
        'Total Pending: ${fmtMoney(total)}\n'
        '${prop?.upiId.isNotEmpty == true ? 'UPI ID: ${prop!.upiId}\n' : ''}'
        'Please share the UTR/reference after payment so we can issue your receipt. Thank you!';
  }

  // ---------- Standalone Electricity Bills & Payments ----------
  double lastClosingReadingForRoom(String roomId) {
    final bill = data.electricityBills
        .where((b) => b.roomId == roomId && b.currentReading > 0)
        .firstOrNull;
    if (bill != null) return bill.currentReading;
    final legacy = data.readings
        .where((r) => r.roomId == roomId && r.closingReading > 0)
        .firstOrNull;
    return legacy?.closingReading ?? 0.0;
  }

  ElectricityBill addElectricityBill({
    required String propertyId,
    required String roomId,
    String tenantId = '',
    required double previousReading,
    required double currentReading,
    required double ratePerUnit,
    double? totalAmount,
    double waterCharge = 0,
    required String billingDate,
    required String dueDate,
    String notes = '',
  }) {
    final units = (currentReading - previousReading).clamp(0.0, 1e9);
    final computed = totalAmount ?? (units * ratePerUnit);
    final bill = ElectricityBill(
      id: newId('ebill'),
      propertyId: propertyId,
      roomId: roomId,
      tenantId: tenantId,
      previousReading: previousReading,
      currentReading: currentReading,
      ratePerUnit: ratePerUnit,
      totalAmount: computed + waterCharge,
      waterCharge: waterCharge,
      billingDate: billingDate,
      dueDate: dueDate.trim().isEmpty ? billingDate : dueDate.trim(),
      notes: notes,
    );
    data.electricityBills.insert(0, bill);
    _applyElectricityCredit(_creditKey(bill.tenantId, bill.roomId));
    _commit();
    return bill;
  }

  ElectricityPayment? recordElectricityPayment({
    required String billId,
    required double amount,
    required String paymentDate,
    String mode = 'UPI (Manual)',
    String note = '',
  }) {
    final bill = data.electricityBills.where((b) => b.id == billId).firstOrNull;
    if (bill == null || amount <= 0) return null;
    bill.amountPaid = (bill.amountPaid + amount).clamp(0.0, bill.totalAmount);
    final pay = ElectricityPayment(
      id: newId('epay'),
      receiptNo: 'EL-${DateTime.now().year}-${(data.electricityPayments.length + 1).toString().padLeft(4, '0')}',
      billId: bill.id,
      propertyId: bill.propertyId,
      roomId: bill.roomId,
      tenantId: bill.tenantId,
      amount: amount,
      paymentDate: paymentDate.trim().isEmpty ? todayIso() : paymentDate.trim(),
      mode: mode,
      note: note,
    );
    data.electricityPayments.insert(0, pay);
    // Anything above this bill's balance goes to other open bills, and the
    // rest is held for the next one.
    _applyElectricityCredit(_creditKey(bill.tenantId, bill.roomId));
    _commit();
    return pay;
  }

  // ---------- Electricity advance (overpayments) ----------
  // The advance is whatever was paid but not yet set off against a bill, so it
  // stays correct when bills or payments are deleted.
  String _creditKey(String tenantId, String roomId) =>
      tenantId.isNotEmpty ? 't:$tenantId' : 'r:$roomId';

  double _rawElectricityCredit(String key) =>
      data.electricityPayments
          .where((p) => _creditKey(p.tenantId, p.roomId) == key)
          .fold(0.0, (a, p) => a + p.amount) -
      data.electricityBills
          .where((b) => _creditKey(b.tenantId, b.roomId) == key)
          .fold(0.0, (a, b) => a + b.amountPaid);

  /// Advance held for the tenant (or shared room) that [bill] belongs to.
  double electricityCreditFor(ElectricityBill bill) {
    final c = _rawElectricityCredit(_creditKey(bill.tenantId, bill.roomId));
    return c > 0.01 ? c : 0;
  }

  double get totalElectricityCredit {
    final bills = <String, ElectricityBill>{
      for (final b in visibleElectricityBills)
        _creditKey(b.tenantId, b.roomId): b,
    };
    return bills.values.fold(0.0, (a, b) => a + electricityCreditFor(b));
  }

  void _applyElectricityCredit(String key) {
    var credit = _rawElectricityCredit(key);
    final open = data.electricityBills
        .where((b) =>
            _creditKey(b.tenantId, b.roomId) == key && b.balance > 0.01)
        .toList()
      ..sort((a, b) => a.billingDate.compareTo(b.billingDate));
    for (final b in open) {
      if (credit <= 0.01) break;
      final used = credit < b.balance ? credit : b.balance;
      b.amountPaid += used;
      credit -= used;
    }
  }

  /// After money is removed, takes it back from the newest bills first.
  void _reverseElectricityCredit(String key, double creditBefore) {
    final floor = creditBefore < 0 ? creditBefore : 0.0;
    var deficit = floor - _rawElectricityCredit(key);
    final bills = data.electricityBills
        .where((b) => _creditKey(b.tenantId, b.roomId) == key)
        .toList()
      ..sort((a, b) => b.billingDate.compareTo(a.billingDate));
    for (final b in bills) {
      if (deficit <= 0.01) break;
      final back = deficit < b.amountPaid ? deficit : b.amountPaid;
      b.amountPaid -= back;
      deficit -= back;
    }
    _applyElectricityCredit(key);
  }

  void deleteElectricityBill(String billId) {
    final bill = data.electricityBills.where((b) => b.id == billId).firstOrNull;
    if (bill == null) return;
    final key = _creditKey(bill.tenantId, bill.roomId);
    final before = _rawElectricityCredit(key);
    data.electricityBills.removeWhere((b) => b.id == billId);
    data.electricityPayments.removeWhere((p) => p.billId == billId);
    _reverseElectricityCredit(key, before);
    _commit();
  }

  void deleteElectricityPayment(String paymentId) {
    final pay =
        data.electricityPayments.where((p) => p.id == paymentId).firstOrNull;
    if (pay == null) return;
    final key = _creditKey(pay.tenantId, pay.roomId);
    final before = _rawElectricityCredit(key);
    data.electricityPayments.removeWhere((p) => p.id == paymentId);
    _reverseElectricityCredit(key, before);
    _commit();
  }

  List<ElectricityPayment> paymentsForElectricityBill(String billId) =>
      data.electricityPayments.where((p) => p.billId == billId).toList();

  String buildElectricityReceiptText(
    ElectricityBill bill, {
    ElectricityPayment? payment,
  }) {
    final prop = propertyById(bill.propertyId);
    final tenant = bill.tenantId.isEmpty ? null : tenantById(bill.tenantId);
    final latestPay = payment ?? paymentsForElectricityBill(bill.id).firstOrNull;
    final buf = StringBuffer()
      ..writeln('========================================')
      ..writeln('      ELECTRICITY BILL / RECEIPT        ')
      ..writeln('========================================')
      ..writeln('Property   : ${prop?.name ?? ''}')
      ..writeln('Room       : ${roomLabel(bill.roomId)}');
    if (tenant != null) buf.writeln('Tenant     : ${tenant.fullName}');
    buf
      ..writeln('Bill Date  : ${shortDate(bill.billingDate)}')
      ..writeln('Due Date   : ${shortDate(bill.dueDate)}')
      ..writeln('----------------------------------------')
      ..writeln('Prev Read. : ${bill.previousReading.toStringAsFixed(1)} kWh')
      ..writeln('Curr Read. : ${bill.currentReading.toStringAsFixed(1)} kWh')
      ..writeln('Units Used : ${bill.unitsConsumed.toStringAsFixed(1)} kWh')
      ..writeln('Rate/Unit  : ₹${bill.ratePerUnit.toStringAsFixed(2)}')
      ..writeln('Electricity: ${fmtMoney(bill.electricityCharge)}')
      ..writeln('Water      : ${fmtMoney(bill.waterCharge)}')
      ..writeln('Total Bill : ${fmtMoney(bill.totalAmount)}')
      ..writeln('Amount Paid: ${fmtMoney(bill.amountPaid)}')
      ..writeln('Balance    : ${fmtMoney(bill.balance)}')
      ..writeln('Status     : ${bill.status.toUpperCase()}');
    final advance = electricityCreditFor(bill);
    if (advance > 0) {
      buf.writeln('Advance    : ${fmtMoney(advance)} (for next bill)');
    }
    if (latestPay != null) {
      buf
        ..writeln('----------------------------------------')
        ..writeln('Receipt No : ${latestPay.receiptNo}')
        ..writeln('Paid Date  : ${shortDate(latestPay.paymentDate)}')
        ..writeln('Last Paid  : ${fmtMoney(latestPay.amount)} (${latestPay.mode})');
      if (latestPay.note.isNotEmpty) buf.writeln('Note       : ${latestPay.note}');
    }
    if (bill.notes.isNotEmpty) buf.writeln('Bill Notes : ${bill.notes}');
    buf
      ..writeln('----------------------------------------')
      ..writeln('Generated locally by StayLedger')
      ..writeln('Standalone Electricity Record');
    return buf.toString();
  }

  /// Legacy-compatible entry point. Landlord expenses still go to [data.expenses].
  /// Tenant electricity charges now create standalone [ElectricityBill] records
  /// and NEVER touch rental [data.dues].
  int addElectricityReading({
    required String propertyId,
    required String roomId,
    required String monthKey,
    required double opening,
    required double closing,
    required double rate,
    bool autoBillOccupants = true,
    double? flatAmount,
    bool logAsPropertyExpense = false,
    String? targetTenantId,
    String? readingDate,
  }) {
    final dateStr = (readingDate != null && readingDate.trim().isNotEmpty)
        ? readingDate.trim()
        : todayIso();
    final isFlat = flatAmount != null && flatAmount > 0;
    final room = roomById(roomId);
    final reading = ElectricityReading(
      id: newId('el'),
      propertyId: propertyId,
      roomId: roomId,
      monthKey: monthKey,
      openingReading: isFlat ? 0 : opening,
      closingReading: isFlat ? 0 : closing,
      ratePerUnit: isFlat ? 0 : rate,
      readingDate: dateStr,
      billed: false,
      splitCount: 1,
    );
    final totalBill = isFlat ? flatAmount : reading.totalAmount;

    if (!isFlat) {
      data.readings.insert(0, reading);
    }

    if (logAsPropertyExpense && totalBill > 0) {
      data.expenses.insert(
        0,
        ExpenseRecord(
          id: newId('exp'),
          propertyId: propertyId,
          category: 'Electricity',
          title:
              'Electricity Rm ${room?.roomNumber ?? ''} (${monthLabel(monthKey)})',
          amount: totalBill,
          vendor: 'Utility Board',
          paidBy: 'Owner',
          mode: 'UPI (Manual)',
          date: dateStr,
          notes: isFlat
              ? 'Flat electricity bill'
              : '${reading.units.toStringAsFixed(1)} kWh (${opening.toStringAsFixed(0)}→${closing.toStringAsFixed(0)}) @ ₹$rate',
        ),
      );
      _commit();
      return 1;
    }

    final List<Tenant> occupants;
    if (targetTenantId != null && targetTenantId.isNotEmpty) {
      final t = tenantById(targetTenantId);
      occupants = t != null ? [t] : <Tenant>[];
    } else {
      occupants = data.tenants
          .where((t) =>
              t.roomId == roomId &&
              (t.status == 'active' || t.status == 'notice'))
          .toList();
    }

    reading.billed = autoBillOccupants && occupants.isNotEmpty;
    reading.splitCount = occupants.isEmpty ? 1 : occupants.length;

    int billedCount = 0;
    if (autoBillOccupants && occupants.isNotEmpty && totalBill > 0) {
      final share = (totalBill / occupants.length).roundToDouble();
      for (final t in occupants) {
        data.electricityBills.insert(
          0,
          ElectricityBill(
            id: newId('ebill'),
            propertyId: propertyId,
            roomId: roomId,
            tenantId: t.id,
            previousReading: isFlat ? 0 : opening,
            currentReading: isFlat ? 0 : closing,
            ratePerUnit: isFlat ? 0 : rate,
            totalAmount: share,
            billingDate: dateStr,
            dueDate: dateStr,
            notes: isFlat
                ? 'Flat electricity charge (${occupants.length} tenant(s))'
                : '${reading.units.toStringAsFixed(1)} kWh (${opening.toStringAsFixed(0)}→${closing.toStringAsFixed(0)}) @ ₹$rate / ${occupants.length} tenant(s)',
          ),
        );
        billedCount++;
        _applyElectricityCredit(_creditKey(t.id, roomId));
      }
    }
    _commit();
    return billedCount;
  }

  int billExistingReading(String readingId) {
    final r = data.readings.where((e) => e.id == readingId).firstOrNull;
    if (r == null || r.billed) return 0;
    final occupants = data.tenants
        .where((t) =>
            t.roomId == r.roomId &&
            (t.status == 'active' || t.status == 'notice'))
        .toList();
    if (occupants.isEmpty) return 0;
    final share = (r.totalAmount / occupants.length).roundToDouble();
    for (final t in occupants) {
      data.electricityBills.insert(
        0,
        ElectricityBill(
          id: newId('ebill'),
          propertyId: r.propertyId,
          roomId: r.roomId,
          tenantId: t.id,
          previousReading: r.openingReading,
          currentReading: r.closingReading,
          ratePerUnit: r.ratePerUnit,
          totalAmount: share,
          billingDate: r.readingDate,
          dueDate: todayIso(),
          notes:
              '${r.units.toStringAsFixed(1)} kWh @ ₹${r.ratePerUnit} split ${occupants.length} ways',
        ),
      );
    }
    for (final t in occupants) {
      _applyElectricityCredit(_creditKey(t.id, r.roomId));
    }
    r.billed = true;
    r.splitCount = occupants.length;
    _commit();
    return occupants.length;
  }

  void deleteElectricityReading(String readingId) {
    data.readings.removeWhere((r) => r.id == readingId);
    _commit();
  }

  // ---------- Expenses ----------
  void addExpense(ExpenseRecord e) {
    data.expenses.insert(0, e);
    _commit();
  }

  void updateExpense(ExpenseRecord e) {
    final idx = data.expenses.indexWhere((x) => x.id == e.id);
    if (idx >= 0) {
      data.expenses[idx] = e;
      _commit();
    }
  }

  void deleteExpense(String id) {
    data.expenses.removeWhere((e) => e.id == id);
    _commit();
  }

  // ---------- Staff & Salaries & Tasks ----------
  void saveStaff(StaffMember s) {
    final idx = data.staff.indexWhere((e) => e.id == s.id);
    if (idx >= 0) {
      data.staff[idx] = s;
    } else {
      data.staff.add(s);
    }
    _commit();
  }

  /// Removes a staff member and cleans up attendance, salaries, and assignments.
  void deleteStaff(String staffId) {
    data.staff.removeWhere((s) => s.id == staffId);
    data.staffAttendance.removeWhere((a) => a.staffId == staffId);
    data.staffSalaries.removeWhere((r) => r.staffId == staffId);
    for (final t in data.staffTasks) {
      if (t.assignedStaffId == staffId) t.assignedStaffId = null;
    }
    _commit();
  }

  void setStaffAttendance(String staffId, String dateKey, String status) {
    final idx = data.staffAttendance
        .indexWhere((a) => a.staffId == staffId && a.dateKey == dateKey);
    if (idx >= 0) {
      data.staffAttendance[idx].status = status;
    } else {
      data.staffAttendance.add(StaffAttendance(
        id: newId('sa'),
        staffId: staffId,
        dateKey: dateKey,
        status: status,
      ));
    }
    _commit();
  }

  String staffAttendanceFor(String staffId, String dateKey) =>
      data.staffAttendance
          .where((a) => a.staffId == staffId && a.dateKey == dateKey)
          .firstOrNull
          ?.status ??
      'present';

  void generateStaffSalaries(String monthKey) {
    for (final s in data.staff.where((e) => e.active)) {
      final exists = data.staffSalaries
          .any((r) => r.staffId == s.id && r.monthKey == monthKey);
      if (!exists) {
        data.staffSalaries.add(StaffSalaryRecord(
          id: newId('sal'),
          staffId: s.id,
          monthKey: monthKey,
          baseSalary: s.monthlySalary,
        ));
      }
    }
    _commit();
  }

  void updateSalary(StaffSalaryRecord rec, {bool markPaidLogExpense = false}) {
    final idx = data.staffSalaries.indexWhere((r) => r.id == rec.id);
    if (idx >= 0) {
      data.staffSalaries[idx] = rec;
    }
    if (markPaidLogExpense && rec.paid) {
      final s = staffById(rec.staffId);
      data.expenses.insert(
        0,
        ExpenseRecord(
          id: newId('exp'),
          propertyId: s?.assignedPropertyIds.firstOrNull ??
              (data.properties.firstOrNull?.id ?? ''),
          category: 'Staff Salary',
          title: 'Salary: ${s?.name ?? ''} (${monthLabel(rec.monthKey)})',
          amount: rec.netPayable,
          vendor: s?.name ?? '',
          paidBy: 'Owner',
          mode: 'Bank/NEFT',
          date: rec.paidDate ?? todayIso(),
        ),
      );
    }
    _commit();
  }

  void deleteSalary(String salaryId) {
    data.staffSalaries.removeWhere((r) => r.id == salaryId);
    _commit();
  }

  void addTask(StaffTask t) {
    data.staffTasks.insert(0, t);
    _commit();
  }

  void updateTask(StaffTask t) {
    final idx = data.staffTasks.indexWhere((e) => e.id == t.id);
    if (idx >= 0) {
      data.staffTasks[idx] = t;
      _commit();
    }
  }

  void deleteTask(String id) {
    data.staffTasks.removeWhere((e) => e.id == id);
    _commit();
  }

  void toggleTask(String id) {
    final t = data.staffTasks.where((e) => e.id == id).firstOrNull;
    if (t != null) {
      t.done = !t.done;
      t.doneAt = t.done ? nowTimestamp() : null;
      _commit();
    }
  }

  // ---------- Backup / Restore / Demo / Reset ----------
  Future<void> loadDemoData() async {
    final prevUri = data.cloudBackupUri;
    final prevName = data.cloudBackupFileName;
    final prevAuto = data.autoCloudBackupEnabled;
    final prevIncludeAtt = data.cloudBackupIncludeAttachments;
    final prevLastAt = data.lastCloudBackupAt;
    final prevLastStatus = data.lastCloudBackupStatus;
    final prevLastMsg = data.lastCloudBackupMessage;
    final prevLastBytes = data.lastCloudBackupBytes;

    data = buildSampleData()
      ..cloudBackupUri = prevUri
      ..cloudBackupFileName = prevName
      ..autoCloudBackupEnabled = prevAuto
      ..cloudBackupIncludeAttachments = prevIncludeAtt
      ..lastCloudBackupAt = prevLastAt
      ..lastCloudBackupStatus = prevLastStatus
      ..lastCloudBackupMessage = prevLastMsg
      ..lastCloudBackupBytes = prevLastBytes;
    selectedPropertyId = null;
    _commit();
  }

  Future<void> clearAllData() async {
    final prevUri = data.cloudBackupUri;
    final prevName = data.cloudBackupFileName;
    final prevAuto = data.autoCloudBackupEnabled;
    final prevIncludeAtt = data.cloudBackupIncludeAttachments;
    final prevLastAt = data.lastCloudBackupAt;
    final prevLastStatus = data.lastCloudBackupStatus;
    final prevLastMsg = data.lastCloudBackupMessage;
    final prevLastBytes = data.lastCloudBackupBytes;

    data = AppData()
      ..cloudBackupUri = prevUri
      ..cloudBackupFileName = prevName
      ..autoCloudBackupEnabled = prevAuto
      ..cloudBackupIncludeAttachments = prevIncludeAtt
      ..lastCloudBackupAt = prevLastAt
      ..lastCloudBackupStatus = prevLastStatus
      ..lastCloudBackupMessage = prevLastMsg
      ..lastCloudBackupBytes = prevLastBytes;
    selectedPropertyId = null;
    _commit();
  }

  bool importFromJsonString(String raw, {bool triggerCloudSync = true}) {
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final incoming = AppData.fromJson(decoded);
      // Preserve this device's active Google Drive SAF link if already set.
      if (data.cloudBackupUri.isNotEmpty) {
        incoming.cloudBackupUri = data.cloudBackupUri;
        incoming.cloudBackupFileName = data.cloudBackupFileName;
        incoming.autoCloudBackupEnabled = data.autoCloudBackupEnabled;
        incoming.cloudBackupIncludeAttachments =
            data.cloudBackupIncludeAttachments;
        incoming.lastCloudBackupAt = data.lastCloudBackupAt;
        incoming.lastCloudBackupStatus = data.lastCloudBackupStatus;
        incoming.lastCloudBackupMessage = data.lastCloudBackupMessage;
        incoming.lastCloudBackupBytes = data.lastCloudBackupBytes;
      }
      data = incoming;
      selectedPropertyId = null;
      _commit(triggerCloudSync: triggerCloudSync);
      return true;
    } catch (_) {
      return false;
    }
  }

  void _saveCloudMeta() {
    notifyListeners();
    _persist();
  }

  /// Enables or disables automatic Google Drive backup sync.
  void setAutoCloudBackup(bool enabled) {
    data.autoCloudBackupEnabled = enabled;
    if (!enabled) {
      _autoBackupTimer?.cancel();
      _hasPendingCloudSync = false;
      data.lastCloudBackupStatus = 'disabled';
      data.lastCloudBackupMessage = 'Automatic backup paused';
    } else if (data.cloudBackupUri.isEmpty) {
      data.lastCloudBackupStatus = 'pending';
      data.lastCloudBackupMessage = 'Link a Google Drive file to start syncing';
    } else if (data.lastCloudBackupStatus == 'disabled' ||
        data.lastCloudBackupStatus == 'never') {
      data.lastCloudBackupStatus = 'pending';
      data.lastCloudBackupMessage = 'Waiting to sync';
    }
    _saveCloudMeta();
    if (enabled && data.cloudBackupUri.isNotEmpty) {
      _scheduleAutoCloudBackup();
    }
  }

  void setCloudBackupIncludeAttachments(bool include) {
    data.cloudBackupIncludeAttachments = include;
    _saveCloudMeta();
  }

  /// Prompts the user to create/select a Google Drive backup file via SAF.
  Future<CloudTarget?> linkCloudBackupTarget({bool? includeAttachments}) async {
    final useZip = includeAttachments ?? data.cloudBackupIncludeAttachments;
    final target = await cloudBackupAdapter.pickBackupTarget(
      fileName: useZip ? 'stayledger_backup.zip' : 'stayledger_db.json',
      mimeType: useZip ? 'application/zip' : 'application/json',
    );
    if (target == null) return null;
    data.cloudBackupUri = target.uri;
    data.cloudBackupFileName = target.name;
    if (includeAttachments != null) {
      data.cloudBackupIncludeAttachments = includeAttachments;
    }
    if (data.lastCloudBackupStatus == 'never' ||
        data.lastCloudBackupStatus == 'disabled') {
      data.lastCloudBackupStatus = 'pending';
      data.lastCloudBackupMessage = 'Linked to ${target.name}';
    }
    _saveCloudMeta();
    return target;
  }

  Future<void> unlinkCloudBackupTarget() async {
    _autoBackupTimer?.cancel();
    _hasPendingCloudSync = false;
    final oldUri = data.cloudBackupUri;
    if (oldUri.isNotEmpty) {
      await cloudBackupAdapter.releaseUri(oldUri);
    }
    data.cloudBackupUri = '';
    data.cloudBackupFileName = '';
    data.autoCloudBackupEnabled = false;
    data.lastCloudBackupStatus = 'never';
    data.lastCloudBackupMessage = 'Google Drive backup unlinked';
    _saveCloudMeta();
  }

  /// Syncs stayledger_db.json (and attachments ZIP if enabled) to Google Drive.
  Future<CloudBackupResult> backupToCloudNow({
    bool interactiveIfUnlinked = true,
    bool isAuto = false,
  }) async {
    if (isCloudSyncing) {
      _hasPendingCloudSync = true;
      return const CloudBackupResult(
        ok: false,
        error: 'Cloud backup already in progress',
      );
    }

    if (data.cloudBackupUri.isEmpty) {
      if (!interactiveIfUnlinked) {
        data.lastCloudBackupStatus = 'pending';
        data.lastCloudBackupMessage = 'Link a Google Drive file to sync';
        _saveCloudMeta();
        return const CloudBackupResult(
          ok: false,
          error: 'No Google Drive backup file linked',
        );
      }
      final target = await linkCloudBackupTarget(
        includeAttachments: data.cloudBackupIncludeAttachments,
      );
      if (target == null) {
        return const CloudBackupResult(
          ok: false,
          cancelled: true,
          error: 'Backup cancelled',
        );
      }
    }

    await cloudBackupAdapter.notifyOsBackupDataChanged();

    final online = await cloudBackupAdapter.isOnline();
    if (!online) {
      data.lastCloudBackupStatus = 'offline';
      data.lastCloudBackupMessage = 'Offline — will sync when connected';
      _hasPendingCloudSync = true;
      _saveCloudMeta();
      return const CloudBackupResult(
        ok: false,
        error: 'No internet connection. Local data is safe.',
      );
    }

    isCloudSyncing = true;
    notifyListeners();

    CloudBackupResult result;
    try {
      result = await cloudBackupAdapter.writeBackup(
        uri: data.cloudBackupUri,
        jsonContent: data.toPrettyJson(),
        includeAttachments: data.cloudBackupIncludeAttachments,
      );
    } catch (e) {
      result = CloudBackupResult(ok: false, error: e.toString());
    }

    if (result.ok) {
      data.lastCloudBackupAt = DateTime.now().toIso8601String();
      data.lastCloudBackupStatus = 'synced';
      data.lastCloudBackupBytes = result.bytes;
      if (result.name.isNotEmpty) {
        data.cloudBackupFileName = result.name;
      }
      data.lastCloudBackupMessage = result.isZip
          ? 'Synced DB + ${result.attachmentsCount} attachment(s)'
          : 'Synced ${data.cloudBackupFileName.isEmpty ? "stayledger_db.json" : data.cloudBackupFileName}';
      _hasPendingCloudSync = false;
    } else {
      data.lastCloudBackupStatus = 'error';
      data.lastCloudBackupMessage =
          result.error ?? (isAuto ? 'Auto backup failed' : 'Backup failed');
    }

    isCloudSyncing = false;
    notifyListeners();
    await _persist();

    if (_hasPendingCloudSync && result.ok && data.autoCloudBackupEnabled) {
      _hasPendingCloudSync = false;
      _scheduleAutoCloudBackup();
    }
    return result;
  }

  /// Restores database (and attachments if ZIP) from Google Drive.
  Future<CloudRestoreResult> restoreFromCloud({bool pickFile = true}) async {
    CloudRestoreResult? picked;
    if (pickFile || data.cloudBackupUri.isEmpty) {
      picked = await cloudBackupAdapter.pickAndReadRestoreSource();
      if (picked == null) {
        return const CloudRestoreResult(
          ok: false,
          cancelled: true,
          error: 'Restore cancelled',
        );
      }
    } else {
      picked = await cloudBackupAdapter.readBackup(data.cloudBackupUri);
    }

    if (!picked.ok || picked.content == null || picked.content!.isEmpty) {
      return CloudRestoreResult(
        ok: false,
        error: picked.error ?? 'Could not read backup file',
      );
    }

    final ok = importFromJsonString(picked.content!, triggerCloudSync: false);
    if (!ok) {
      return const CloudRestoreResult(
        ok: false,
        error: 'Invalid StayLedger backup JSON file',
      );
    }

    data.lastCloudBackupMessage = picked.isZip
        ? 'Restored DB + ${picked.restoredAttachments} attachment(s)'
        : 'Restored from ${picked.name.isEmpty ? "Google Drive" : picked.name}';
    _saveCloudMeta();
    return picked;
  }

  // ---------- CSV Report Builders (20+ reports) ----------
  String buildCsvReport(String reportKey) {
    final today = todayIso();
    final rows = <List<String>>[];

    switch (reportKey) {
      case 'tenants_active':
        rows.add(['Name', 'Phone', 'Property', 'Room', 'Move-In Date', 'Rent Start Date', 'Due Day', 'Rent', 'Deposit', 'Police Verif.', 'Pending Dues']);
        for (final t in visibleTenants.where((e) => e.status == 'active' || e.status == 'notice')) {
          rows.add([t.fullName, t.phone, propertyName(t.propertyId), roomLabel(t.roomId), t.joinDate, t.effectiveRentStartDate, '${t.effectiveDueDay}', t.monthlyRent.toStringAsFixed(0), t.securityDeposit.toStringAsFixed(0), t.policeVerificationStatus, pendingForTenant(t.id).toStringAsFixed(0)]);
        }
        break;
      case 'tenants_police_pending':
        rows.add(['Name', 'Phone', 'Property', 'Room', 'Police Verification Status', 'Guardian Phone']);
        for (final t in visibleTenants.where((e) => (e.status == 'active' || e.status == 'notice') && e.policeVerificationStatus != 'verified')) {
          rows.add([t.fullName, t.phone, propertyName(t.propertyId), roomLabel(t.roomId), t.policeVerificationStatus, t.guardianPhone]);
        }
        break;
      case 'tenants_notice':
        rows.add(['Name', 'Phone', 'Property', 'Room', 'Notice Date', 'Expected Exit', 'Reason', 'Deposit']);
        for (final t in visibleTenants.where((e) => e.status == 'notice')) {
          rows.add([t.fullName, t.phone, propertyName(t.propertyId), roomLabel(t.roomId), t.noticeDate ?? '', t.expectedMoveOutDate ?? '', t.noticeReason, t.securityDeposit.toStringAsFixed(0)]);
        }
        break;
      case 'tenants_old':
        rows.add(['Name', 'Phone', 'Property', 'Move-In Date', 'Move-Out Date', 'Status', 'Blacklist Reason']);
        for (final t in visibleTenants.where((e) => e.status == 'old' || e.status == 'blacklisted')) {
          rows.add([t.fullName, t.phone, propertyName(t.propertyId), t.joinDate, t.actualMoveOutDate ?? '', t.status, t.blacklistReason]);
        }
        break;
      case 'beds_vacancy':
        rows.add(['Property', 'Floor', 'Room', 'Status', 'Tenant(s)', 'Default Rent']);
        for (final r in visibleRooms) {
          final occupants = tenantsInRoom(r.id);
          final names = occupants.map((t) => t.fullName).join('; ');
          rows.add([propertyName(r.propertyId), floorLabelFor(r.propertyId, r.floor), r.roomNumber, roomOccupancyStatus(r.id), names, r.defaultRent.toStringAsFixed(0)]);
        }
        break;
      case 'dues_all':
        rows.add(['Month', 'Tenant', 'Property', 'Room', 'Category', 'Title', 'Amount', 'Late Fee', 'Paid', 'Balance', 'Due Date', 'Status']);
        for (final d in visibleDues) {
          final t = tenantById(d.tenantId);
          rows.add([d.monthKey, t?.fullName ?? '', propertyName(d.propertyId), roomLabel(t?.roomId), d.category, d.title, d.amount.toStringAsFixed(0), d.lateFeeApplied.toStringAsFixed(0), d.paidAmount.toStringAsFixed(0), d.balance.toStringAsFixed(0), d.dueDate, d.statusAt(today)]);
        }
        break;
      case 'dues_overdue':
        rows.add(['Tenant', 'Phone', 'Property', 'Room', 'Title', 'Balance', 'Due Date', 'Late Fee']);
        for (final d in visibleDues.where((e) => e.statusAt(today) == 'overdue')) {
          final t = tenantById(d.tenantId);
          rows.add([t?.fullName ?? '', t?.phone ?? '', propertyName(d.propertyId), roomLabel(t?.roomId), d.title, d.balance.toStringAsFixed(0), d.dueDate, d.lateFeeApplied.toStringAsFixed(0)]);
        }
        break;
      case 'collections':
        rows.add(['Receipt No', 'Date', 'Tenant', 'Property', 'Category', 'Amount', 'Mode', 'UTR/Ref', 'Collected By']);
        for (final p in visiblePayments) {
          rows.add([p.receiptNo, p.paidDate, tenantById(p.tenantId)?.fullName ?? '', propertyName(p.propertyId), p.category, p.amount.toStringAsFixed(0), p.mode, p.utrRef, p.collectedBy]);
        }
        break;
      case 'expenses':
        rows.add(['Date', 'Property', 'Category', 'Title', 'Vendor', 'Paid By', 'Mode', 'Amount']);
        for (final e in visibleExpenses) {
          rows.add([e.date, propertyName(e.propertyId), e.category, e.title, e.vendor, e.paidBy, e.mode, e.amount.toStringAsFixed(0)]);
        }
        break;
      case 'pnl':
        final months = <String>{
          for (final p in visiblePayments)
            if (p.paidDate.length >= 7) p.paidDate.substring(0, 7),
          for (final e in visibleExpenses)
            if (e.date.length >= 7) e.date.substring(0, 7),
        }.toList()
          ..sort();
        rows.add(['Month', 'Collections', 'Expenses', 'Net Profit']);
        for (final m in months) {
          final inc = collectedForMonth(m);
          final exp = expensesForMonth(m);
          rows.add([m, inc.toStringAsFixed(0), exp.toStringAsFixed(0), (inc - exp).toStringAsFixed(0)]);
        }
        break;
      case 'deposits':
        rows.add(['Tenant', 'Property', 'Status', 'Deposit Held', 'Settled Date', 'Deductions', 'Refund']);
        for (final t in visibleTenants) {
          final s = data.settlements.where((e) => e.tenantId == t.id).firstOrNull;
          rows.add([t.fullName, propertyName(t.propertyId), t.status, t.securityDeposit.toStringAsFixed(0), s?.settledDate ?? 'Held', s?.totalDeductions.toStringAsFixed(0) ?? '0', s?.refundAmount.toStringAsFixed(0) ?? t.securityDeposit.toStringAsFixed(0)]);
        }
        break;
      case 'electricity':
        rows.add(['Month', 'Property', 'Room', 'Opening', 'Closing', 'Units', 'Rate', 'Total', 'Billed', 'Date']);
        for (final r in visibleReadings) {
          rows.add([r.monthKey, propertyName(r.propertyId), roomLabel(r.roomId), r.openingReading.toStringAsFixed(1), r.closingReading.toStringAsFixed(1), r.units.toStringAsFixed(1), r.ratePerUnit.toStringAsFixed(2), r.totalAmount.toStringAsFixed(0), r.billed ? 'Yes' : 'No', r.readingDate]);
        }
        break;
      case 'bookings':
        rows.add(['Prospect', 'Phone', 'Property', 'Room', 'Token', 'Expected Move-in', 'Status']);
        for (final b in visibleBookings) {
          rows.add([b.prospectName, b.phone, propertyName(b.propertyId), roomLabel(b.roomId), b.tokenAmount.toStringAsFixed(0), b.expectedMoveInDate, b.status]);
        }
        break;
      case 'staff_salaries':
        rows.add(['Month', 'Staff', 'Role', 'Base Salary', 'Advance', 'Deduction', 'Net Payable', 'Paid', 'Paid Date']);
        for (final r in data.staffSalaries) {
          final s = staffById(r.staffId);
          if (selectedPropertyId != null) {
            if (s == null ||
                (s.assignedPropertyIds.isNotEmpty &&
                    !s.assignedPropertyIds.contains(selectedPropertyId))) {
              continue;
            }
          }
          rows.add([r.monthKey, s?.name ?? '', s?.role ?? '', r.baseSalary.toStringAsFixed(0), r.advance.toStringAsFixed(0), r.deduction.toStringAsFixed(0), r.netPayable.toStringAsFixed(0), r.paid ? 'Yes' : 'No', r.paidDate ?? '']);
        }
        break;
      case 'agreements':
        rows.add(['Tenant', 'Property', 'Room', 'Start', 'End', 'Signed', 'Lock-in Months', 'Notice Days']);
        for (final t in visibleTenants) {
          rows.add([t.fullName, propertyName(t.propertyId), roomLabel(t.roomId), t.agreementStartDate, t.agreementEndDate, t.agreementSigned ? 'Yes' : 'No', '${t.lockInMonths}', '${t.noticeDays}']);
        }
        break;
    }

    return rows.map((r) => r.map(escapeCsv).join(',')).join('\n');
  }
}
