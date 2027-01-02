import 'dart:convert';

int _idSeq = 0;

String _id(String prefix) =>
    '${prefix}_${DateTime.now().microsecondsSinceEpoch}_${_idSeq++}';

String newId(String prefix) => _id(prefix);

String defaultFloorLabel(int floor) {
  if (floor == 0) return 'Ground Floor';
  if (floor < 0) return 'Basement ${floor.abs()}';
  return 'Floor $floor';
}

class FloorConfig {
  int number;
  String label;

  FloorConfig({required this.number, required this.label});

  FloorConfig copy() => FloorConfig(number: number, label: label);

  Map<String, dynamic> toJson() => {
        'number': number,
        'label': label,
      };

  factory FloorConfig.fromJson(Map<String, dynamic> j) {
    final number = ((j['number'] ?? 0) as num).toInt();
    final label = (j['label'] ?? defaultFloorLabel(number)).toString().trim();
    return FloorConfig(
      number: number,
      label: label.isEmpty ? defaultFloorLabel(number) : label,
    );
  }
}

/// Number of days in a Gregorian calendar month (handles leap years).
int daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

/// Clamps [dueDay] (1..31) safely to the last valid day of [year]-[month].
DateTime clampedDateInMonth(int year, int month, int dueDay) {
  final maxDay = daysInMonth(year, month);
  return DateTime(year, month, dueDay.clamp(1, maxDay));
}

String formatIsoDate(DateTime dt) =>
    '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';

String formatMonthKey(DateTime dt) =>
    '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}';

/// Extracts day-of-month (1..31) from an ISO date string (YYYY-MM-DD).
int dayOfMonthFromIso(String iso, {int fallback = 1}) {
  final dt = DateTime.tryParse(iso);
  return dt?.day ?? fallback.clamp(1, 31);
}

/// Returns the due date (YYYY-MM-DD) for [monthKey] (YYYY-MM) and [dueDay] (1..31),
/// clamping cleanly to the last day of shorter months (e.g. Feb 28/29, Apr 30).
String dueDateForMonth(String monthKey, int dueDay) {
  final parts = monthKey.split('-');
  if (parts.length != 2) {
    return '$monthKey-${dueDay.clamp(1, 28).toString().padLeft(2, '0')}';
  }
  final year = int.tryParse(parts[0]) ?? DateTime.now().year;
  final month = (int.tryParse(parts[1]) ?? DateTime.now().month).clamp(1, 12);
  return formatIsoDate(clampedDateInMonth(year, month, dueDay));
}

/// Returns the month key (YYYY-MM) immediately following the month of [isoDate].
String nextMonthKeyFromIso(String isoDate) {
  final dt = DateTime.tryParse(isoDate) ?? DateTime.now();
  return formatMonthKey(DateTime(dt.year, dt.month + 1, 1));
}

/// Returns the first monthly rent due date (YYYY-MM-DD) anchored to [moveInIso]
/// and [dueDay]. E.g. move-in 2026-12-10 -> 2027-01-10; 2026-01-31 -> 2026-02-28.
String firstDueDateAfterMoveIn(String moveInIso, int dueDay) {
  return dueDateForMonth(nextMonthKeyFromIso(moveInIso), dueDay);
}

/// Returns the first monthly rent due date (YYYY-MM-DD) anchored to [rentStartIso]
/// when explicitly different from [moveInIso] (e.g. move-in 25th, rent start 1st),
/// or falls back to [firstDueDateAfterMoveIn] when they match.
String firstRentDueDate(String moveInIso, String rentStartIso, int dueDay) {
  final effectiveStart = rentStartIso.trim().isEmpty ? moveInIso : rentStartIso.trim();
  if (effectiveStart != moveInIso.trim()) {
    final startDt = DateTime.tryParse(effectiveStart);
    if (startDt != null) {
      final mk = startDt.day <= dueDay
          ? formatMonthKey(startDt)
          : nextMonthKeyFromIso(effectiveStart);
      return dueDateForMonth(mk, dueDay);
    }
  }
  return firstDueDateAfterMoveIn(effectiveStart, dueDay);
}

/// Returns the first billing month key (YYYY-MM) for a tenant.
String firstRentCycleMonthKey(String moveInIso, String rentStartIso, int dueDay) {
  return firstRentDueDate(moveInIso, rentStartIso, dueDay).substring(0, 7);
}

/// Formats a day-of-month with English ordinal suffix (e.g. 1st, 10th, 22nd, 31st).
String ordinalDay(int day) {
  final d = day.clamp(1, 31);
  if (d >= 11 && d <= 13) return '${d}th';
  return switch (d % 10) {
    1 => '${d}st',
    2 => '${d}nd',
    3 => '${d}rd',
    _ => '${d}th',
  };
}

const List<String> kPropertyTypes = [
  'Building',
  'Hostel',
  'Co-Living',
  'Flat',
  'Studio',
];

const List<String> kRoomTypes = [
  'Single',
  'Double',
  'Triple',
  'Quad',
  'Flat',
  'Studio',
];

/// Migrates legacy 'PG' or blank property types cleanly to 'Building'.
String normalizePropertyType(dynamic raw) {
  final s = (raw ?? '').toString().trim();
  if (s.isEmpty || s.toLowerCase() == 'pg') return 'Building';
  for (final t in kPropertyTypes) {
    if (t.toLowerCase() == s.toLowerCase()) return t;
  }
  return s;
}

class Property {
  String id;
  String name;
  String type; // Building, Hostel, Co-Living, Flat, Studio
  String genderType; // Boys, Girls, Co-ed
  String address;
  String ownerName;
  String ownerPhone;
  String upiId;
  int defaultDueDay; // 1..31
  int graceDays;
  String lateFeeType; // none, flat, per_day, per_day_capped
  double lateFeeAmount;
  double lateFeeCap;
  double electricityRate;
  int defaultNoticeDays;
  int defaultLockInMonths;
  String curfewTime; // HH:mm e.g. "22:30"
  String femaleCurfewTime;
  bool foodIncludedByDefault;
  List<FloorConfig> floors;

  Property({
    required this.id,
    required this.name,
    String type = 'Building',
    this.genderType = 'Co-ed',
    this.address = '',
    this.ownerName = '',
    this.ownerPhone = '',
    this.upiId = '',
    this.defaultDueDay = 5,
    this.graceDays = 2,
    this.lateFeeType = 'per_day_capped',
    this.lateFeeAmount = 50,
    this.lateFeeCap = 500,
    this.electricityRate = 9.0,
    this.defaultNoticeDays = 30,
    this.defaultLockInMonths = 3,
    this.curfewTime = '23:00',
    this.femaleCurfewTime = '22:00',
    this.foodIncludedByDefault = true,
    List<FloorConfig>? floors,
  })  : type = normalizePropertyType(type),
        floors = floors != null
            ? floors.map((f) => f.copy()).toList()
            : <FloorConfig>[];

  String floorLabel(int floorNumber) {
    for (final f in floors) {
      if (f.number == floorNumber) return f.label;
    }
    return defaultFloorLabel(floorNumber);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type,
        'genderType': genderType,
        'address': address,
        'ownerName': ownerName,
        'ownerPhone': ownerPhone,
        'upiId': upiId,
        'defaultDueDay': defaultDueDay,
        'graceDays': graceDays,
        'lateFeeType': lateFeeType,
        'lateFeeAmount': lateFeeAmount,
        'lateFeeCap': lateFeeCap,
        'electricityRate': electricityRate,
        'defaultNoticeDays': defaultNoticeDays,
        'defaultLockInMonths': defaultLockInMonths,
        'curfewTime': curfewTime,
        'femaleCurfewTime': femaleCurfewTime,
        'foodIncludedByDefault': foodIncludedByDefault,
        'floors': floors.map((e) => e.toJson()).toList(),
      };

  static List<FloorConfig> _parseFloors(dynamic raw) {
    if (raw is! List) return <FloorConfig>[];
    final parsed = <FloorConfig>[];
    final seen = <int>{};
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      FloorConfig? fc;
      if (item is Map) {
        fc = FloorConfig.fromJson(Map<String, dynamic>.from(item));
      } else if (item is String && item.trim().isNotEmpty) {
        fc = FloorConfig(number: i, label: item.trim());
      }
      if (fc != null && seen.add(fc.number)) {
        parsed.add(fc);
      }
    }
    parsed.sort((a, b) => a.number.compareTo(b.number));
    return parsed;
  }

  factory Property.fromJson(Map<String, dynamic> j) => Property(
        id: j['id'] as String,
        name: j['name'] as String,
        type: normalizePropertyType(j['type']),
        genderType: (j['genderType'] ?? 'Co-ed') as String,
        address: (j['address'] ?? '') as String,
        ownerName: (j['ownerName'] ?? '') as String,
        ownerPhone: (j['ownerPhone'] ?? '') as String,
        upiId: (j['upiId'] ?? '') as String,
        defaultDueDay: (j['defaultDueDay'] ?? 5) as int,
        graceDays: (j['graceDays'] ?? 2) as int,
        lateFeeType: (j['lateFeeType'] ?? 'per_day_capped') as String,
        lateFeeAmount: ((j['lateFeeAmount'] ?? 50) as num).toDouble(),
        lateFeeCap: ((j['lateFeeCap'] ?? 500) as num).toDouble(),
        electricityRate: ((j['electricityRate'] ?? 9.0) as num).toDouble(),
        defaultNoticeDays: (j['defaultNoticeDays'] ?? 30) as int,
        defaultLockInMonths: (j['defaultLockInMonths'] ?? 3) as int,
        curfewTime: (j['curfewTime'] ?? '23:00') as String,
        femaleCurfewTime: (j['femaleCurfewTime'] ?? '22:00') as String,
        foodIncludedByDefault: (j['foodIncludedByDefault'] ?? true) as bool,
        floors: _parseFloors(j['floors']),
      );
}

class Room {
  String id;
  String propertyId;
  int floor;
  String roomNumber;
  String sharingType; // Single, Double, Triple, Quad, Flat
  double defaultRent;
  double defaultDeposit;
  bool isAc;
  bool hasAttachedBath;
  List<String> amenities;
  String meterId;
  double flatElectricityPerBed; // 0 = use sub-meter

  Room({
    required this.id,
    required this.propertyId,
    required this.floor,
    required this.roomNumber,
    this.sharingType = 'Double',
    this.defaultRent = 8000,
    this.defaultDeposit = 16000,
    this.isAc = false,
    this.hasAttachedBath = true,
    this.amenities = const ['Wi-Fi', 'Wardrobe', 'Bed'],
    this.meterId = '',
    this.flatElectricityPerBed = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyId': propertyId,
        'floor': floor,
        'roomNumber': roomNumber,
        'sharingType': sharingType,
        'defaultRent': defaultRent,
        'defaultDeposit': defaultDeposit,
        'isAc': isAc,
        'hasAttachedBath': hasAttachedBath,
        'amenities': amenities,
        'meterId': meterId,
        'flatElectricityPerBed': flatElectricityPerBed,
      };

  factory Room.fromJson(Map<String, dynamic> j) => Room(
        id: j['id'] as String,
        propertyId: j['propertyId'] as String,
        floor: (j['floor'] ?? 1) as int,
        roomNumber: j['roomNumber'] as String,
        sharingType: (j['sharingType'] ?? 'Double') as String,
        defaultRent: ((j['defaultRent'] ?? 8000) as num).toDouble(),
        defaultDeposit: ((j['defaultDeposit'] ?? 16000) as num).toDouble(),
        isAc: (j['isAc'] ?? false) as bool,
        hasAttachedBath: (j['hasAttachedBath'] ?? true) as bool,
        amenities: (j['amenities'] as List?)?.map((e) => e.toString()).toList() ??
            const ['Wi-Fi', 'Wardrobe', 'Bed'],
        meterId: (j['meterId'] ?? '') as String,
        flatElectricityPerBed:
            ((j['flatElectricityPerBed'] ?? 0) as num).toDouble(),
      );
}

class Bed {
  String id;
  String propertyId;
  String roomId;
  String label; // A, B, C, etc.
  String status; // vacant, occupied, notice, reserved, blocked
  String? tenantId;
  String? bookingId;
  String blockReason;

  Bed({
    required this.id,
    required this.propertyId,
    required this.roomId,
    required this.label,
    this.status = 'vacant',
    this.tenantId,
    this.bookingId,
    this.blockReason = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyId': propertyId,
        'roomId': roomId,
        'label': label,
        'status': status,
        'tenantId': tenantId,
        'bookingId': bookingId,
        'blockReason': blockReason,
      };

  factory Bed.fromJson(Map<String, dynamic> j) => Bed(
        id: j['id'] as String,
        propertyId: j['propertyId'] as String,
        roomId: j['roomId'] as String,
        label: j['label'] as String,
        status: (j['status'] ?? 'vacant') as String,
        tenantId: j['tenantId'] as String?,
        bookingId: j['bookingId'] as String?,
        blockReason: (j['blockReason'] ?? '') as String,
      );
}

class Tenant {
  String id;
  String propertyId;
  String roomId;
  String bedId;
  String fullName;
  String phone;
  String email;
  String gender;
  String occupation;
  String organization;
  String foodPref; // Veg, Non-Veg, Jain, Eggetarian
  String guardianName;
  String guardianPhone;
  String emergencyContact;
  String permanentAddress;
  String joinDate; // YYYY-MM-DD (move-in date)
  String rentStartDate; // YYYY-MM-DD (rent cycle start date; defaults to joinDate)
  int rentCycleDay;
  double monthlyRent;
  double securityDeposit;
  bool foodIncluded;
  int lockInMonths;
  int noticeDays;
  String status; // active, notice, old, blacklisted
  String policeVerificationStatus; // not_started, submitted, verified
  String agreementStartDate;
  String agreementEndDate;
  bool agreementSigned;
  String agreementNotes;
  String? noticeDate;
  String? expectedMoveOutDate;
  String? actualMoveOutDate;
  String noticeReason;
  String keyHandoverPin;
  bool keyHandoverDone;
  String blacklistReason;
  List<String> transferHistory;

  Tenant({
    required this.id,
    required this.propertyId,
    required this.roomId,
    this.bedId = '',
    required this.fullName,
    required this.phone,
    this.email = '',
    this.gender = 'Male',
    this.occupation = 'Working',
    this.organization = '',
    this.foodPref = 'Veg',
    this.guardianName = '',
    this.guardianPhone = '',
    this.emergencyContact = '',
    this.permanentAddress = '',
    required this.joinDate,
    String? rentStartDate,
    int? rentCycleDay,
    required this.monthlyRent,
    required this.securityDeposit,
    this.foodIncluded = false,
    this.lockInMonths = 3,
    this.noticeDays = 30,
    this.status = 'active',
    this.policeVerificationStatus = 'not_started',
    this.agreementStartDate = '',
    this.agreementEndDate = '',
    this.agreementSigned = false,
    this.agreementNotes = '',
    this.noticeDate,
    this.expectedMoveOutDate,
    this.actualMoveOutDate,
    this.noticeReason = '',
    this.keyHandoverPin = '',
    this.keyHandoverDone = false,
    this.blacklistReason = '',
    List<String>? transferHistory,
  })  : rentStartDate = (rentStartDate == null || rentStartDate.trim().isEmpty)
            ? joinDate
            : rentStartDate.trim(),
        rentCycleDay = (rentCycleDay ??
                dayOfMonthFromIso(
                  (rentStartDate == null || rentStartDate.trim().isEmpty)
                      ? joinDate
                      : rentStartDate.trim(),
                ))
            .clamp(1, 31),
        transferHistory = transferHistory ?? [];

  String get effectiveRentStartDate =>
      rentStartDate.trim().isEmpty ? joinDate : rentStartDate.trim();

  int get effectiveDueDay => rentCycleDay.clamp(1, 31);

  String get firstDueDate =>
      firstRentDueDate(joinDate, effectiveRentStartDate, effectiveDueDay);

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyId': propertyId,
        'roomId': roomId,
        'bedId': bedId,
        'fullName': fullName,
        'phone': phone,
        'email': email,
        'gender': gender,
        'occupation': occupation,
        'organization': organization,
        'foodPref': foodPref,
        'guardianName': guardianName,
        'guardianPhone': guardianPhone,
        'emergencyContact': emergencyContact,
        'permanentAddress': permanentAddress,
        'joinDate': joinDate,
        'rentStartDate': effectiveRentStartDate,
        'rentCycleDay': rentCycleDay,
        'monthlyRent': monthlyRent,
        'securityDeposit': securityDeposit,
        'foodIncluded': foodIncluded,
        'lockInMonths': lockInMonths,
        'noticeDays': noticeDays,
        'status': status,
        'policeVerificationStatus': policeVerificationStatus,
        'agreementStartDate': agreementStartDate,
        'agreementEndDate': agreementEndDate,
        'agreementSigned': agreementSigned,
        'agreementNotes': agreementNotes,
        'noticeDate': noticeDate,
        'expectedMoveOutDate': expectedMoveOutDate,
        'actualMoveOutDate': actualMoveOutDate,
        'noticeReason': noticeReason,
        'keyHandoverPin': keyHandoverPin,
        'keyHandoverDone': keyHandoverDone,
        'blacklistReason': blacklistReason,
        'transferHistory': transferHistory,
      };

  factory Tenant.fromJson(Map<String, dynamic> j) {
    final joinDate = (j['joinDate'] ?? '') as String;
    final rawRentStart = (j['rentStartDate'] ?? '').toString().trim();
    final rentStartDate = rawRentStart.isEmpty ? joinDate : rawRentStart;
    final rawDueDay = j['rentCycleDay'];
    final parsedDueDay = rawDueDay is num
        ? rawDueDay.toInt()
        : dayOfMonthFromIso(rentStartDate);
    return Tenant(
        id: j['id'] as String,
        propertyId: j['propertyId'] as String,
        roomId: j['roomId'] as String,
        bedId: (j['bedId'] ?? '') as String,
        fullName: j['fullName'] as String,
        phone: (j['phone'] ?? '') as String,
        email: (j['email'] ?? '') as String,
        gender: (j['gender'] ?? 'Male') as String,
        occupation: (j['occupation'] ?? 'Working') as String,
        organization: (j['organization'] ?? '') as String,
        foodPref: (j['foodPref'] ?? 'Veg') as String,
        guardianName: (j['guardianName'] ?? '') as String,
        guardianPhone: (j['guardianPhone'] ?? '') as String,
        emergencyContact: (j['emergencyContact'] ?? '') as String,
        permanentAddress: (j['permanentAddress'] ?? '') as String,
        joinDate: joinDate,
        rentStartDate: rentStartDate,
        rentCycleDay: parsedDueDay.clamp(1, 31),
        monthlyRent: ((j['monthlyRent'] ?? 0) as num).toDouble(),
        securityDeposit: ((j['securityDeposit'] ?? 0) as num).toDouble(),
        foodIncluded: (j['foodIncluded'] ?? false) as bool,
        lockInMonths: (j['lockInMonths'] ?? 3) as int,
        noticeDays: (j['noticeDays'] ?? 30) as int,
        status: (j['status'] ?? 'active') as String,
        policeVerificationStatus:
            (j['policeVerificationStatus'] ?? 'not_started') as String,
        agreementStartDate: (j['agreementStartDate'] ?? '') as String,
        agreementEndDate: (j['agreementEndDate'] ?? '') as String,
        agreementSigned: (j['agreementSigned'] ?? false) as bool,
        agreementNotes: (j['agreementNotes'] ?? '') as String,
        noticeDate: j['noticeDate'] as String?,
        expectedMoveOutDate: j['expectedMoveOutDate'] as String?,
        actualMoveOutDate: j['actualMoveOutDate'] as String?,
        noticeReason: (j['noticeReason'] ?? '') as String,
        keyHandoverPin: (j['keyHandoverPin'] ?? '') as String,
        keyHandoverDone: (j['keyHandoverDone'] ?? false) as bool,
        blacklistReason: (j['blacklistReason'] ?? '') as String,
        transferHistory: (j['transferHistory'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            [],
      );
  }
}

class Booking {
  String id;
  String propertyId;
  String roomId;
  String bedId;
  String prospectName;
  String phone;
  double tokenAmount;
  double agreedRent;
  double agreedDeposit;
  String expectedMoveInDate;
  String status; // reserved, converted, cancelled
  String notes;
  String createdAt;

  Booking({
    required this.id,
    required this.propertyId,
    required this.roomId,
    this.bedId = '',
    required this.prospectName,
    required this.phone,
    this.tokenAmount = 0,
    this.agreedRent = 0,
    this.agreedDeposit = 0,
    required this.expectedMoveInDate,
    this.status = 'reserved',
    this.notes = '',
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyId': propertyId,
        'roomId': roomId,
        'bedId': bedId,
        'prospectName': prospectName,
        'phone': phone,
        'tokenAmount': tokenAmount,
        'agreedRent': agreedRent,
        'agreedDeposit': agreedDeposit,
        'expectedMoveInDate': expectedMoveInDate,
        'status': status,
        'notes': notes,
        'createdAt': createdAt,
      };

  factory Booking.fromJson(Map<String, dynamic> j) => Booking(
        id: j['id'] as String,
        propertyId: j['propertyId'] as String,
        roomId: j['roomId'] as String,
        bedId: (j['bedId'] ?? '') as String,
        prospectName: j['prospectName'] as String,
        phone: (j['phone'] ?? '') as String,
        tokenAmount: ((j['tokenAmount'] ?? 0) as num).toDouble(),
        agreedRent: ((j['agreedRent'] ?? 0) as num).toDouble(),
        agreedDeposit: ((j['agreedDeposit'] ?? 0) as num).toDouble(),
        expectedMoveInDate: j['expectedMoveInDate'] as String,
        status: (j['status'] ?? 'reserved') as String,
        notes: (j['notes'] ?? '') as String,
        createdAt: j['createdAt'] as String,
      );
}

class DueItem {
  String id;
  String propertyId;
  String tenantId;
  String monthKey; // YYYY-MM
  String category; // Rent, Electricity, Security Deposit, Late Fee, Food, Damage, Other
  String title;
  double amount;
  double paidAmount;
  String dueDate; // YYYY-MM-DD
  double lateFeeApplied;
  String notes;

  DueItem({
    required this.id,
    required this.propertyId,
    required this.tenantId,
    required this.monthKey,
    required this.category,
    required this.title,
    required this.amount,
    this.paidAmount = 0,
    required this.dueDate,
    this.lateFeeApplied = 0,
    this.notes = '',
  });

  double get balance => (amount + lateFeeApplied - paidAmount).clamp(0, 1e12);
  double get totalDue => amount + lateFeeApplied;

  String statusAt(String todayIso) {
    if (balance <= 0.01) return 'paid';
    if (paidAmount > 0.01) return 'partial';
    if (dueDate.compareTo(todayIso) < 0) return 'overdue';
    return 'unpaid';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyId': propertyId,
        'tenantId': tenantId,
        'monthKey': monthKey,
        'category': category,
        'title': title,
        'amount': amount,
        'paidAmount': paidAmount,
        'dueDate': dueDate,
        'lateFeeApplied': lateFeeApplied,
        'notes': notes,
      };

  factory DueItem.fromJson(Map<String, dynamic> j) => DueItem(
        id: j['id'] as String,
        propertyId: j['propertyId'] as String,
        tenantId: j['tenantId'] as String,
        monthKey: j['monthKey'] as String,
        category: j['category'] as String,
        title: j['title'] as String,
        amount: ((j['amount'] ?? 0) as num).toDouble(),
        paidAmount: ((j['paidAmount'] ?? 0) as num).toDouble(),
        dueDate: j['dueDate'] as String,
        lateFeeApplied: ((j['lateFeeApplied'] ?? 0) as num).toDouble(),
        notes: (j['notes'] ?? '') as String,
      );
}

class PaymentRecord {
  String id;
  String receiptNo;
  String propertyId;
  String tenantId;
  String? dueId;
  String category;
  double amount;
  String mode; // Cash, UPI (Manual), Bank/NEFT, Cheque, Card
  String utrRef;
  String collectedBy;
  String paidDate; // YYYY-MM-DD
  String notes;

  PaymentRecord({
    required this.id,
    required this.receiptNo,
    required this.propertyId,
    required this.tenantId,
    this.dueId,
    required this.category,
    required this.amount,
    this.mode = 'UPI (Manual)',
    this.utrRef = '',
    this.collectedBy = 'Owner',
    required this.paidDate,
    this.notes = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'receiptNo': receiptNo,
        'propertyId': propertyId,
        'tenantId': tenantId,
        'dueId': dueId,
        'category': category,
        'amount': amount,
        'mode': mode,
        'utrRef': utrRef,
        'collectedBy': collectedBy,
        'paidDate': paidDate,
        'notes': notes,
      };

  factory PaymentRecord.fromJson(Map<String, dynamic> j) => PaymentRecord(
        id: j['id'] as String,
        receiptNo: j['receiptNo'] as String,
        propertyId: j['propertyId'] as String,
        tenantId: j['tenantId'] as String,
        dueId: j['dueId'] as String?,
        category: (j['category'] ?? 'Rent') as String,
        amount: ((j['amount'] ?? 0) as num).toDouble(),
        mode: (j['mode'] ?? 'Cash') as String,
        utrRef: (j['utrRef'] ?? '') as String,
        collectedBy: (j['collectedBy'] ?? 'Owner') as String,
        paidDate: j['paidDate'] as String,
        notes: (j['notes'] ?? '') as String,
      );
}

class ElectricityReading {
  String id;
  String propertyId;
  String roomId;
  String monthKey;
  double openingReading;
  double closingReading;
  double ratePerUnit;
  String readingDate;
  bool billed;
  int splitCount;

  ElectricityReading({
    required this.id,
    required this.propertyId,
    required this.roomId,
    required this.monthKey,
    required this.openingReading,
    required this.closingReading,
    required this.ratePerUnit,
    required this.readingDate,
    this.billed = false,
    this.splitCount = 1,
  });

  double get units => (closingReading - openingReading).clamp(0, 1e9);
  double get totalAmount => units * ratePerUnit;

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyId': propertyId,
        'roomId': roomId,
        'monthKey': monthKey,
        'openingReading': openingReading,
        'closingReading': closingReading,
        'ratePerUnit': ratePerUnit,
        'readingDate': readingDate,
        'billed': billed,
        'splitCount': splitCount,
      };

  factory ElectricityReading.fromJson(Map<String, dynamic> j) =>
      ElectricityReading(
        id: j['id'] as String,
        propertyId: j['propertyId'] as String,
        roomId: j['roomId'] as String,
        monthKey: j['monthKey'] as String,
        openingReading: ((j['openingReading'] ?? 0) as num).toDouble(),
        closingReading: ((j['closingReading'] ?? 0) as num).toDouble(),
        ratePerUnit: ((j['ratePerUnit'] ?? 9) as num).toDouble(),
        readingDate: j['readingDate'] as String,
        billed: (j['billed'] ?? false) as bool,
        splitCount: (j['splitCount'] ?? 1) as int,
      );
}

/// Standalone Electricity Bill decoupled from Rent [DueItem]s.
class ElectricityBill {
  String id;
  String propertyId;
  String roomId;
  String tenantId;
  double previousReading;
  double currentReading;
  double ratePerUnit;
  double totalAmount; // electricity plus water
  double waterCharge;
  double amountPaid;
  String billingDate; // YYYY-MM-DD
  String dueDate; // YYYY-MM-DD
  String notes;

  ElectricityBill({
    required this.id,
    required this.propertyId,
    required this.roomId,
    this.tenantId = '',
    required this.previousReading,
    required this.currentReading,
    required this.ratePerUnit,
    double? totalAmount,
    this.amountPaid = 0,
    this.waterCharge = 0,
    required this.billingDate,
    required this.dueDate,
    this.notes = '',
  }) : totalAmount = totalAmount ??
            ((currentReading - previousReading).clamp(0, 1e9) * ratePerUnit +
                waterCharge);

  double get unitsConsumed => (currentReading - previousReading).clamp(0, 1e9);
  double get balance => (totalAmount - amountPaid).clamp(0, 1e12);
  double get electricityCharge =>
      (totalAmount - waterCharge).clamp(0, 1e12);
  String get monthKey =>
      billingDate.length >= 7 ? billingDate.substring(0, 7) : '';

  String get status {
    if (balance <= 0.01) return 'paid';
    if (amountPaid > 0.01) return 'partial';
    return 'unpaid';
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyId': propertyId,
        'roomId': roomId,
        'tenantId': tenantId,
        'previousReading': previousReading,
        'currentReading': currentReading,
        'unitsConsumed': unitsConsumed,
        'ratePerUnit': ratePerUnit,
        'totalAmount': totalAmount,
        'waterCharge': waterCharge,
        'amountPaid': amountPaid,
        'billingDate': billingDate,
        'dueDate': dueDate,
        'status': status,
        'notes': notes,
      };

  factory ElectricityBill.fromJson(Map<String, dynamic> j) => ElectricityBill(
        id: j['id'] as String,
        propertyId: j['propertyId'] as String,
        roomId: (j['roomId'] ?? '') as String,
        tenantId: (j['tenantId'] ?? '') as String,
        previousReading: ((j['previousReading'] ?? 0) as num).toDouble(),
        currentReading: ((j['currentReading'] ?? 0) as num).toDouble(),
        ratePerUnit: ((j['ratePerUnit'] ?? 0) as num).toDouble(),
        totalAmount: j['totalAmount'] is num
            ? (j['totalAmount'] as num).toDouble()
            : null,
        waterCharge: ((j['waterCharge'] ?? 0) as num).toDouble(),
        amountPaid: ((j['amountPaid'] ?? 0) as num).toDouble(),
        billingDate: (j['billingDate'] ?? '') as String,
        dueDate: (j['dueDate'] ?? (j['billingDate'] ?? '')) as String,
        notes: (j['notes'] ?? '') as String,
      );
}

/// Standalone Electricity Payment decoupled from Rent [PaymentRecord]s.
class ElectricityPayment {
  String id;
  String receiptNo;
  String billId;
  String propertyId;
  String roomId;
  String tenantId;
  double amount;
  String paymentDate; // YYYY-MM-DD
  String mode;
  String note;

  ElectricityPayment({
    required this.id,
    this.receiptNo = '',
    required this.billId,
    required this.propertyId,
    required this.roomId,
    this.tenantId = '',
    required this.amount,
    required this.paymentDate,
    this.mode = 'UPI (Manual)',
    this.note = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'receiptNo': receiptNo,
        'billId': billId,
        'propertyId': propertyId,
        'roomId': roomId,
        'tenantId': tenantId,
        'amount': amount,
        'paymentDate': paymentDate,
        'mode': mode,
        'note': note,
      };

  factory ElectricityPayment.fromJson(Map<String, dynamic> j) =>
      ElectricityPayment(
        id: j['id'] as String,
        receiptNo: (j['receiptNo'] ?? '') as String,
        billId: (j['billId'] ?? '') as String,
        propertyId: j['propertyId'] as String,
        roomId: (j['roomId'] ?? '') as String,
        tenantId: (j['tenantId'] ?? '') as String,
        amount: ((j['amount'] ?? 0) as num).toDouble(),
        paymentDate: (j['paymentDate'] ?? '') as String,
        mode: (j['mode'] ?? 'Cash') as String,
        note: (j['note'] ?? '') as String,
      );
}

class ExpenseRecord {
  String id;
  String propertyId;
  String category; // Electricity, Water, Food/Groceries, Staff Salary, Maintenance, Internet, Lease, Cleaning, Misc
  String title;
  double amount;
  String vendor;
  String paidBy;
  String mode;
  String date; // YYYY-MM-DD
  String attachmentPath;
  String attachmentName;
  String notes;

  ExpenseRecord({
    required this.id,
    required this.propertyId,
    required this.category,
    required this.title,
    required this.amount,
    this.vendor = '',
    this.paidBy = 'Owner',
    this.mode = 'UPI (Manual)',
    required this.date,
    this.attachmentPath = '',
    this.attachmentName = '',
    this.notes = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyId': propertyId,
        'category': category,
        'title': title,
        'amount': amount,
        'vendor': vendor,
        'paidBy': paidBy,
        'mode': mode,
        'date': date,
        'attachmentPath': attachmentPath,
        'attachmentName': attachmentName,
        'notes': notes,
      };

  factory ExpenseRecord.fromJson(Map<String, dynamic> j) => ExpenseRecord(
        id: j['id'] as String,
        propertyId: j['propertyId'] as String,
        category: j['category'] as String,
        title: j['title'] as String,
        amount: ((j['amount'] ?? 0) as num).toDouble(),
        vendor: (j['vendor'] ?? '') as String,
        paidBy: (j['paidBy'] ?? 'Owner') as String,
        mode: (j['mode'] ?? 'Cash') as String,
        date: j['date'] as String,
        attachmentPath: (j['attachmentPath'] ?? '') as String,
        attachmentName: (j['attachmentName'] ?? '') as String,
        notes: (j['notes'] ?? '') as String,
      );
}

class StaffMember {
  String id;
  String name;
  String phone;
  String role; // Manager, Warden, Caretaker, Cleaner, Guard
  List<String> assignedPropertyIds;
  double monthlySalary;
  bool active;
  List<String> permissions;

  StaffMember({
    required this.id,
    required this.name,
    required this.phone,
    this.role = 'Caretaker',
    List<String>? assignedPropertyIds,
    this.monthlySalary = 12000,
    this.active = true,
    List<String>? permissions,
  })  : assignedPropertyIds = assignedPropertyIds ?? [],
        permissions = permissions ?? ['Rooms', 'Tenants'];

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'phone': phone,
        'role': role,
        'assignedPropertyIds': assignedPropertyIds,
        'monthlySalary': monthlySalary,
        'active': active,
        'permissions': permissions,
      };

  factory StaffMember.fromJson(Map<String, dynamic> j) => StaffMember(
        id: j['id'] as String,
        name: j['name'] as String,
        phone: (j['phone'] ?? '') as String,
        role: (j['role'] ?? 'Caretaker') as String,
        assignedPropertyIds: (j['assignedPropertyIds'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            [],
        monthlySalary: ((j['monthlySalary'] ?? 12000) as num).toDouble(),
        active: (j['active'] ?? true) as bool,
        permissions: (j['permissions'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            ['Rooms', 'Tenants'],
      );
}

class StaffAttendance {
  String id;
  String staffId;
  String dateKey;
  String status; // present, absent, half_day, leave

  StaffAttendance({
    required this.id,
    required this.staffId,
    required this.dateKey,
    this.status = 'present',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'staffId': staffId,
        'dateKey': dateKey,
        'status': status,
      };

  factory StaffAttendance.fromJson(Map<String, dynamic> j) => StaffAttendance(
        id: j['id'] as String,
        staffId: j['staffId'] as String,
        dateKey: j['dateKey'] as String,
        status: (j['status'] ?? 'present') as String,
      );
}

class StaffSalaryRecord {
  String id;
  String staffId;
  String monthKey;
  double baseSalary;
  double advance;
  double deduction;
  bool paid;
  String? paidDate;

  StaffSalaryRecord({
    required this.id,
    required this.staffId,
    required this.monthKey,
    required this.baseSalary,
    this.advance = 0,
    this.deduction = 0,
    this.paid = false,
    this.paidDate,
  });

  double get netPayable => (baseSalary - advance - deduction).clamp(0, 1e9);

  Map<String, dynamic> toJson() => {
        'id': id,
        'staffId': staffId,
        'monthKey': monthKey,
        'baseSalary': baseSalary,
        'advance': advance,
        'deduction': deduction,
        'paid': paid,
        'paidDate': paidDate,
      };

  factory StaffSalaryRecord.fromJson(Map<String, dynamic> j) =>
      StaffSalaryRecord(
        id: j['id'] as String,
        staffId: j['staffId'] as String,
        monthKey: j['monthKey'] as String,
        baseSalary: ((j['baseSalary'] ?? 0) as num).toDouble(),
        advance: ((j['advance'] ?? 0) as num).toDouble(),
        deduction: ((j['deduction'] ?? 0) as num).toDouble(),
        paid: (j['paid'] ?? false) as bool,
        paidDate: j['paidDate'] as String?,
      );
}

class StaffTask {
  String id;
  String propertyId;
  String title;
  String? assignedStaffId;
  String frequency; // Daily, Weekly, One-time
  String dueDate;
  bool done;
  String? doneAt;
  String notes;

  StaffTask({
    required this.id,
    required this.propertyId,
    required this.title,
    this.assignedStaffId,
    this.frequency = 'Daily',
    required this.dueDate,
    this.done = false,
    this.doneAt,
    this.notes = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyId': propertyId,
        'title': title,
        'assignedStaffId': assignedStaffId,
        'frequency': frequency,
        'dueDate': dueDate,
        'done': done,
        'doneAt': doneAt,
        'notes': notes,
      };

  factory StaffTask.fromJson(Map<String, dynamic> j) => StaffTask(
        id: j['id'] as String,
        propertyId: j['propertyId'] as String,
        title: j['title'] as String,
        assignedStaffId: j['assignedStaffId'] as String?,
        frequency: (j['frequency'] ?? 'Daily') as String,
        dueDate: j['dueDate'] as String,
        done: (j['done'] ?? false) as bool,
        doneAt: j['doneAt'] as String?,
        notes: (j['notes'] ?? '') as String,
      );
}

class DepositSettlement {
  String id;
  String tenantId;
  String propertyId;
  double depositHeld;
  double unpaidRent;
  double unpaidUtility;
  double damageCharge;
  double noticeShortfall;
  double otherDeduction;
  String settledDate;
  String notes;

  DepositSettlement({
    required this.id,
    required this.tenantId,
    required this.propertyId,
    required this.depositHeld,
    this.unpaidRent = 0,
    this.unpaidUtility = 0,
    this.damageCharge = 0,
    this.noticeShortfall = 0,
    this.otherDeduction = 0,
    required this.settledDate,
    this.notes = '',
  });

  double get totalDeductions =>
      unpaidRent + unpaidUtility + damageCharge + noticeShortfall + otherDeduction;
  double get refundAmount => depositHeld - totalDeductions;

  Map<String, dynamic> toJson() => {
        'id': id,
        'tenantId': tenantId,
        'propertyId': propertyId,
        'depositHeld': depositHeld,
        'unpaidRent': unpaidRent,
        'unpaidUtility': unpaidUtility,
        'damageCharge': damageCharge,
        'noticeShortfall': noticeShortfall,
        'otherDeduction': otherDeduction,
        'settledDate': settledDate,
        'notes': notes,
      };

  factory DepositSettlement.fromJson(Map<String, dynamic> j) =>
      DepositSettlement(
        id: j['id'] as String,
        tenantId: j['tenantId'] as String,
        propertyId: j['propertyId'] as String,
        depositHeld: ((j['depositHeld'] ?? 0) as num).toDouble(),
        unpaidRent: ((j['unpaidRent'] ?? 0) as num).toDouble(),
        unpaidUtility: ((j['unpaidUtility'] ?? 0) as num).toDouble(),
        damageCharge: ((j['damageCharge'] ?? 0) as num).toDouble(),
        noticeShortfall: ((j['noticeShortfall'] ?? 0) as num).toDouble(),
        otherDeduction: ((j['otherDeduction'] ?? 0) as num).toDouble(),
        settledDate: j['settledDate'] as String,
        notes: (j['notes'] ?? '') as String,
      );
}

class AppData {
  int schemaVersion;
  int receiptSeq;
  String currencySymbol;
  bool darkMode;
  bool autoCloudBackupEnabled;
  bool cloudBackupIncludeAttachments;
  String cloudBackupUri;
  String cloudBackupFileName;
  String lastCloudBackupAt;
  String lastCloudBackupStatus; // never, synced, pending, offline, error, disabled
  String lastCloudBackupMessage;
  int lastCloudBackupBytes;
  List<Property> properties;
  List<Room> rooms;
  List<Bed> beds;
  List<Tenant> tenants;
  List<Booking> bookings;
  List<DueItem> dues;
  List<PaymentRecord> payments;
  List<ElectricityReading> readings;
  List<ElectricityBill> electricityBills;
  List<ElectricityPayment> electricityPayments;
  List<ExpenseRecord> expenses;
  List<StaffMember> staff;
  List<StaffAttendance> staffAttendance;
  List<StaffSalaryRecord> staffSalaries;
  List<StaffTask> staffTasks;
  List<DepositSettlement> settlements;

  AppData({
    this.schemaVersion = 1,
    this.receiptSeq = 1,
    this.currencySymbol = '₹',
    this.darkMode = false,
    this.autoCloudBackupEnabled = false,
    this.cloudBackupIncludeAttachments = false,
    this.cloudBackupUri = '',
    this.cloudBackupFileName = '',
    this.lastCloudBackupAt = '',
    this.lastCloudBackupStatus = 'never',
    this.lastCloudBackupMessage = '',
    this.lastCloudBackupBytes = 0,
    List<Property>? properties,
    List<Room>? rooms,
    List<Bed>? beds,
    List<Tenant>? tenants,
    List<Booking>? bookings,
    List<DueItem>? dues,
    List<PaymentRecord>? payments,
    List<ElectricityReading>? readings,
    List<ElectricityBill>? electricityBills,
    List<ElectricityPayment>? electricityPayments,
    List<ExpenseRecord>? expenses,
    List<StaffMember>? staff,
    List<StaffAttendance>? staffAttendance,
    List<StaffSalaryRecord>? staffSalaries,
    List<StaffTask>? staffTasks,
    List<DepositSettlement>? settlements,
  })  : properties = properties ?? [],
        rooms = rooms ?? [],
        beds = beds ?? [],
        tenants = tenants ?? [],
        bookings = bookings ?? [],
        dues = dues ?? [],
        payments = payments ?? [],
        readings = readings ?? [],
        electricityBills = electricityBills ?? [],
        electricityPayments = electricityPayments ?? [],
        expenses = expenses ?? [],
        staff = staff ?? [],
        staffAttendance = staffAttendance ?? [],
        staffSalaries = staffSalaries ?? [],
        staffTasks = staffTasks ?? [],
        settlements = settlements ?? [];

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'receiptSeq': receiptSeq,
        'currencySymbol': currencySymbol,
        'darkMode': darkMode,
        'autoCloudBackupEnabled': autoCloudBackupEnabled,
        'cloudBackupIncludeAttachments': cloudBackupIncludeAttachments,
        'cloudBackupUri': cloudBackupUri,
        'cloudBackupFileName': cloudBackupFileName,
        'lastCloudBackupAt': lastCloudBackupAt,
        'lastCloudBackupStatus': lastCloudBackupStatus,
        'lastCloudBackupMessage': lastCloudBackupMessage,
        'lastCloudBackupBytes': lastCloudBackupBytes,
        'properties': properties.map((e) => e.toJson()).toList(),
        'rooms': rooms.map((e) => e.toJson()).toList(),
        'beds': beds.map((e) => e.toJson()).toList(),
        'tenants': tenants.map((e) => e.toJson()).toList(),
        'bookings': bookings.map((e) => e.toJson()).toList(),
        'dues': dues.map((e) => e.toJson()).toList(),
        'payments': payments.map((e) => e.toJson()).toList(),
        'readings': readings.map((e) => e.toJson()).toList(),
        'electricityBills': electricityBills.map((e) => e.toJson()).toList(),
        'electricityPayments':
            electricityPayments.map((e) => e.toJson()).toList(),
        'expenses': expenses.map((e) => e.toJson()).toList(),
        'staff': staff.map((e) => e.toJson()).toList(),
        'staffAttendance': staffAttendance.map((e) => e.toJson()).toList(),
        'staffSalaries': staffSalaries.map((e) => e.toJson()).toList(),
        'staffTasks': staffTasks.map((e) => e.toJson()).toList(),
        'settlements': settlements.map((e) => e.toJson()).toList(),
      };

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJson());

  factory AppData.fromJson(Map<String, dynamic> j) => AppData(
        schemaVersion: (j['schemaVersion'] ?? 1) as int,
        receiptSeq: (j['receiptSeq'] ?? 1) as int,
        currencySymbol: (j['currencySymbol'] ?? '₹') as String,
        darkMode: (j['darkMode'] ?? false) as bool,
        autoCloudBackupEnabled: (j['autoCloudBackupEnabled'] ?? false) as bool,
        cloudBackupIncludeAttachments:
            (j['cloudBackupIncludeAttachments'] ?? false) as bool,
        cloudBackupUri: (j['cloudBackupUri'] ?? '') as String,
        cloudBackupFileName: (j['cloudBackupFileName'] ?? '') as String,
        lastCloudBackupAt: (j['lastCloudBackupAt'] ?? '') as String,
        lastCloudBackupStatus: (j['lastCloudBackupStatus'] ?? 'never') as String,
        lastCloudBackupMessage: (j['lastCloudBackupMessage'] ?? '') as String,
        lastCloudBackupBytes:
            ((j['lastCloudBackupBytes'] ?? 0) as num).toInt(),
        properties: _list(j['properties'], Property.fromJson),
        rooms: _list(j['rooms'], Room.fromJson),
        beds: _list(j['beds'], Bed.fromJson),
        tenants: _list(j['tenants'], Tenant.fromJson),
        bookings: _list(j['bookings'], Booking.fromJson),
        dues: _list(j['dues'], DueItem.fromJson),
        payments: _list(j['payments'], PaymentRecord.fromJson),
        readings: _list(j['readings'], ElectricityReading.fromJson),
        electricityBills: _list(j['electricityBills'], ElectricityBill.fromJson),
        electricityPayments:
            _list(j['electricityPayments'], ElectricityPayment.fromJson),
        expenses: _list(j['expenses'], ExpenseRecord.fromJson),
        staff: _list(j['staff'], StaffMember.fromJson),
        staffAttendance: _list(j['staffAttendance'], StaffAttendance.fromJson),
        staffSalaries: _list(j['staffSalaries'], StaffSalaryRecord.fromJson),
        staffTasks: _list(j['staffTasks'], StaffTask.fromJson),
        settlements: _list(j['settlements'], DepositSettlement.fromJson),
      );

  static List<T> _list<T>(
      dynamic raw, T Function(Map<String, dynamic>) fromJson) {
    if (raw is! List) return [];
    return raw.map((e) => fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
}
