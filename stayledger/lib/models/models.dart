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

class KycDocument {
  String id;
  String docType; // Aadhaar (Last 4/Ref), PAN, Voter ID, Passport, College/Office ID
  String docNumber;
  String status; // pending, verified, rejected
  String localPath;
  String fileName;
  String notes;
  String? verifiedAt;

  KycDocument({
    required this.id,
    required this.docType,
    this.docNumber = '',
    this.status = 'pending',
    this.localPath = '',
    this.fileName = '',
    this.notes = '',
    this.verifiedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'docType': docType,
        'docNumber': docNumber,
        'status': status,
        'localPath': localPath,
        'fileName': fileName,
        'notes': notes,
        'verifiedAt': verifiedAt,
      };

  factory KycDocument.fromJson(Map<String, dynamic> j) => KycDocument(
        id: j['id'] as String,
        docType: j['docType'] as String,
        docNumber: (j['docNumber'] ?? '') as String,
        status: (j['status'] ?? 'pending') as String,
        localPath: (j['localPath'] ?? '') as String,
        fileName: (j['fileName'] ?? '') as String,
        notes: (j['notes'] ?? '') as String,
        verifiedAt: j['verifiedAt'] as String?,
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
  String joinDate; // YYYY-MM-DD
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
  List<KycDocument> kycDocs;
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
    int? rentCycleDay,
    required this.monthlyRent,
    required this.securityDeposit,
    this.foodIncluded = true,
    this.lockInMonths = 3,
    this.noticeDays = 30,
    this.status = 'active',
    this.policeVerificationStatus = 'not_started',
    this.agreementStartDate = '',
    this.agreementEndDate = '',
    this.agreementSigned = false,
    this.agreementNotes = '',
    List<KycDocument>? kycDocs,
    this.noticeDate,
    this.expectedMoveOutDate,
    this.actualMoveOutDate,
    this.noticeReason = '',
    this.keyHandoverPin = '',
    this.keyHandoverDone = false,
    this.blacklistReason = '',
    List<String>? transferHistory,
  })  : rentCycleDay =
            (rentCycleDay ?? dayOfMonthFromIso(joinDate)).clamp(1, 31),
        kycDocs = kycDocs ?? [],
        transferHistory = transferHistory ?? [];

  int get effectiveDueDay => rentCycleDay.clamp(1, 31);

  String get firstDueDate => firstDueDateAfterMoveIn(joinDate, effectiveDueDay);

  String get overallKycStatus {
    if (kycDocs.isEmpty) return 'pending';
    if (kycDocs.any((d) => d.status == 'verified')) return 'verified';
    if (kycDocs.any((d) => d.status == 'rejected')) return 'rejected';
    return 'pending';
  }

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
        'kycDocs': kycDocs.map((e) => e.toJson()).toList(),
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
    final rawDueDay = j['rentCycleDay'];
    final parsedDueDay = rawDueDay is num
        ? rawDueDay.toInt()
        : dayOfMonthFromIso(joinDate);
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
        rentCycleDay: parsedDueDay.clamp(1, 31),
        monthlyRent: ((j['monthlyRent'] ?? 0) as num).toDouble(),
        securityDeposit: ((j['securityDeposit'] ?? 0) as num).toDouble(),
        foodIncluded: (j['foodIncluded'] ?? true) as bool,
        lockInMonths: (j['lockInMonths'] ?? 3) as int,
        noticeDays: (j['noticeDays'] ?? 30) as int,
        status: (j['status'] ?? 'active') as String,
        policeVerificationStatus:
            (j['policeVerificationStatus'] ?? 'not_started') as String,
        agreementStartDate: (j['agreementStartDate'] ?? '') as String,
        agreementEndDate: (j['agreementEndDate'] ?? '') as String,
        agreementSigned: (j['agreementSigned'] ?? false) as bool,
        agreementNotes: (j['agreementNotes'] ?? '') as String,
        kycDocs: (j['kycDocs'] as List?)
                ?.map((e) => KycDocument.fromJson(e as Map<String, dynamic>))
                .toList() ??
            [],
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

class Lead {
  String id;
  String propertyId;
  String name;
  String phone;
  String source; // Walk-in, Call, Referral, Poster, Other
  String sharingPref;
  double budget;
  String expectedMoveIn;
  String? assignedStaffId;
  String status; // new, visited, follow_up, booked, converted, lost
  String followUpDate;
  String notes;
  String createdAt;

  Lead({
    required this.id,
    required this.propertyId,
    required this.name,
    required this.phone,
    this.source = 'Walk-in',
    this.sharingPref = 'Double',
    this.budget = 8000,
    this.expectedMoveIn = '',
    this.assignedStaffId,
    this.status = 'new',
    this.followUpDate = '',
    this.notes = '',
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyId': propertyId,
        'name': name,
        'phone': phone,
        'source': source,
        'sharingPref': sharingPref,
        'budget': budget,
        'expectedMoveIn': expectedMoveIn,
        'assignedStaffId': assignedStaffId,
        'status': status,
        'followUpDate': followUpDate,
        'notes': notes,
        'createdAt': createdAt,
      };

  factory Lead.fromJson(Map<String, dynamic> j) => Lead(
        id: j['id'] as String,
        propertyId: j['propertyId'] as String,
        name: j['name'] as String,
        phone: (j['phone'] ?? '') as String,
        source: (j['source'] ?? 'Walk-in') as String,
        sharingPref: (j['sharingPref'] ?? 'Double') as String,
        budget: ((j['budget'] ?? 0) as num).toDouble(),
        expectedMoveIn: (j['expectedMoveIn'] ?? '') as String,
        assignedStaffId: j['assignedStaffId'] as String?,
        status: (j['status'] ?? 'new') as String,
        followUpDate: (j['followUpDate'] ?? '') as String,
        notes: (j['notes'] ?? '') as String,
        createdAt: j['createdAt'] as String,
      );
}

class Complaint {
  String id;
  String propertyId;
  String? roomId;
  String? tenantId;
  String title;
  String description;
  String category; // Electrical, Plumbing, Wi-Fi, Cleaning, Food, Furniture, Security, Other
  String priority; // low, medium, high, urgent
  String? assignedStaffId;
  String status; // open, in_progress, resolved, closed
  double cost;
  String createdAt;
  String? resolvedAt;
  List<String> activityLog;

  Complaint({
    required this.id,
    required this.propertyId,
    this.roomId,
    this.tenantId,
    required this.title,
    this.description = '',
    this.category = 'Maintenance',
    this.priority = 'medium',
    this.assignedStaffId,
    this.status = 'open',
    this.cost = 0,
    required this.createdAt,
    this.resolvedAt,
    List<String>? activityLog,
  }) : activityLog = activityLog ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyId': propertyId,
        'roomId': roomId,
        'tenantId': tenantId,
        'title': title,
        'description': description,
        'category': category,
        'priority': priority,
        'assignedStaffId': assignedStaffId,
        'status': status,
        'cost': cost,
        'createdAt': createdAt,
        'resolvedAt': resolvedAt,
        'activityLog': activityLog,
      };

  factory Complaint.fromJson(Map<String, dynamic> j) => Complaint(
        id: j['id'] as String,
        propertyId: j['propertyId'] as String,
        roomId: j['roomId'] as String?,
        tenantId: j['tenantId'] as String?,
        title: j['title'] as String,
        description: (j['description'] ?? '') as String,
        category: (j['category'] ?? 'Other') as String,
        priority: (j['priority'] ?? 'medium') as String,
        assignedStaffId: j['assignedStaffId'] as String?,
        status: (j['status'] ?? 'open') as String,
        cost: ((j['cost'] ?? 0) as num).toDouble(),
        createdAt: j['createdAt'] as String,
        resolvedAt: j['resolvedAt'] as String?,
        activityLog: (j['activityLog'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            [],
      );
}

class MenuDay {
  String id;
  String propertyId;
  int dayOfWeek; // 1=Mon .. 7=Sun
  String breakfast;
  String lunch;
  String snacks;
  String dinner;
  String notes;

  MenuDay({
    required this.id,
    required this.propertyId,
    required this.dayOfWeek,
    this.breakfast = '',
    this.lunch = '',
    this.snacks = '',
    this.dinner = '',
    this.notes = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyId': propertyId,
        'dayOfWeek': dayOfWeek,
        'breakfast': breakfast,
        'lunch': lunch,
        'snacks': snacks,
        'dinner': dinner,
        'notes': notes,
      };

  factory MenuDay.fromJson(Map<String, dynamic> j) => MenuDay(
        id: j['id'] as String,
        propertyId: j['propertyId'] as String,
        dayOfWeek: (j['dayOfWeek'] ?? 1) as int,
        breakfast: (j['breakfast'] ?? '') as String,
        lunch: (j['lunch'] ?? '') as String,
        snacks: (j['snacks'] ?? '') as String,
        dinner: (j['dinner'] ?? '') as String,
        notes: (j['notes'] ?? '') as String,
      );
}

class AttendanceEntry {
  String id;
  String propertyId;
  String tenantId;
  String dateKey; // YYYY-MM-DD
  String status; // present, absent, leave

  AttendanceEntry({
    required this.id,
    required this.propertyId,
    required this.tenantId,
    required this.dateKey,
    this.status = 'present',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyId': propertyId,
        'tenantId': tenantId,
        'dateKey': dateKey,
        'status': status,
      };

  factory AttendanceEntry.fromJson(Map<String, dynamic> j) => AttendanceEntry(
        id: j['id'] as String,
        propertyId: j['propertyId'] as String,
        tenantId: j['tenantId'] as String,
        dateKey: j['dateKey'] as String,
        status: (j['status'] ?? 'present') as String,
      );
}

class GateLog {
  String id;
  String propertyId;
  String entryType; // tenant, visitor, delivery
  String personName;
  String? tenantId;
  String phone;
  String roomNumber;
  String direction; // in, out
  String timestamp; // ISO or YYYY-MM-DD HH:mm
  String purpose;
  bool lateFlag;
  String approvalStatus; // none, pending, approved, rejected
  String approvedBy;

  GateLog({
    required this.id,
    required this.propertyId,
    required this.entryType,
    required this.personName,
    this.tenantId,
    this.phone = '',
    this.roomNumber = '',
    required this.direction,
    required this.timestamp,
    this.purpose = '',
    this.lateFlag = false,
    this.approvalStatus = 'none',
    this.approvedBy = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyId': propertyId,
        'entryType': entryType,
        'personName': personName,
        'tenantId': tenantId,
        'phone': phone,
        'roomNumber': roomNumber,
        'direction': direction,
        'timestamp': timestamp,
        'purpose': purpose,
        'lateFlag': lateFlag,
        'approvalStatus': approvalStatus,
        'approvedBy': approvedBy,
      };

  factory GateLog.fromJson(Map<String, dynamic> j) => GateLog(
        id: j['id'] as String,
        propertyId: j['propertyId'] as String,
        entryType: (j['entryType'] ?? 'tenant') as String,
        personName: j['personName'] as String,
        tenantId: j['tenantId'] as String?,
        phone: (j['phone'] ?? '') as String,
        roomNumber: (j['roomNumber'] ?? '') as String,
        direction: (j['direction'] ?? 'in') as String,
        timestamp: j['timestamp'] as String,
        purpose: (j['purpose'] ?? '') as String,
        lateFlag: (j['lateFlag'] ?? false) as bool,
        approvalStatus: (j['approvalStatus'] ?? 'none') as String,
        approvedBy: (j['approvedBy'] ?? '') as String,
      );
}

class NoticeItem {
  String id;
  String propertyId; // empty = all properties
  String title;
  String body;
  String priority; // normal, important, urgent
  bool pinned;
  String createdAt;

  NoticeItem({
    required this.id,
    this.propertyId = '',
    required this.title,
    required this.body,
    this.priority = 'normal',
    this.pinned = false,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyId': propertyId,
        'title': title,
        'body': body,
        'priority': priority,
        'pinned': pinned,
        'createdAt': createdAt,
      };

  factory NoticeItem.fromJson(Map<String, dynamic> j) => NoticeItem(
        id: j['id'] as String,
        propertyId: (j['propertyId'] ?? '') as String,
        title: j['title'] as String,
        body: (j['body'] ?? '') as String,
        priority: (j['priority'] ?? 'normal') as String,
        pinned: (j['pinned'] ?? false) as bool,
        createdAt: j['createdAt'] as String,
      );
}

class VehicleRecord {
  String id;
  String propertyId;
  String tenantId;
  String type; // 2-Wheeler, 4-Wheeler, Bicycle
  String regNumber;
  String model;
  String parkingSlot;

  VehicleRecord({
    required this.id,
    required this.propertyId,
    required this.tenantId,
    this.type = '2-Wheeler',
    required this.regNumber,
    this.model = '',
    this.parkingSlot = '',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'propertyId': propertyId,
        'tenantId': tenantId,
        'type': type,
        'regNumber': regNumber,
        'model': model,
        'parkingSlot': parkingSlot,
      };

  factory VehicleRecord.fromJson(Map<String, dynamic> j) => VehicleRecord(
        id: j['id'] as String,
        propertyId: j['propertyId'] as String,
        tenantId: j['tenantId'] as String,
        type: (j['type'] ?? '2-Wheeler') as String,
        regNumber: j['regNumber'] as String,
        model: (j['model'] ?? '') as String,
        parkingSlot: (j['parkingSlot'] ?? '') as String,
      );
}

class StaffMember {
  String id;
  String name;
  String phone;
  String role; // Manager, Warden, Caretaker, Cook, Cleaner, Guard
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
        permissions = permissions ?? ['Rooms', 'Complaints'];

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
            ['Rooms', 'Complaints'],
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
  List<ExpenseRecord> expenses;
  List<Lead> leads;
  List<Complaint> complaints;
  List<MenuDay> menuDays;
  List<AttendanceEntry> attendance;
  List<GateLog> gateLogs;
  List<NoticeItem> notices;
  List<VehicleRecord> vehicles;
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
    List<ExpenseRecord>? expenses,
    List<Lead>? leads,
    List<Complaint>? complaints,
    List<MenuDay>? menuDays,
    List<AttendanceEntry>? attendance,
    List<GateLog>? gateLogs,
    List<NoticeItem>? notices,
    List<VehicleRecord>? vehicles,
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
        expenses = expenses ?? [],
        leads = leads ?? [],
        complaints = complaints ?? [],
        menuDays = menuDays ?? [],
        attendance = attendance ?? [],
        gateLogs = gateLogs ?? [],
        notices = notices ?? [],
        vehicles = vehicles ?? [],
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
        'expenses': expenses.map((e) => e.toJson()).toList(),
        'leads': leads.map((e) => e.toJson()).toList(),
        'complaints': complaints.map((e) => e.toJson()).toList(),
        'menuDays': menuDays.map((e) => e.toJson()).toList(),
        'attendance': attendance.map((e) => e.toJson()).toList(),
        'gateLogs': gateLogs.map((e) => e.toJson()).toList(),
        'notices': notices.map((e) => e.toJson()).toList(),
        'vehicles': vehicles.map((e) => e.toJson()).toList(),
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
        expenses: _list(j['expenses'], ExpenseRecord.fromJson),
        leads: _list(j['leads'], Lead.fromJson),
        complaints: _list(j['complaints'], Complaint.fromJson),
        menuDays: _list(j['menuDays'], MenuDay.fromJson),
        attendance: _list(j['attendance'], AttendanceEntry.fromJson),
        gateLogs: _list(j['gateLogs'], GateLog.fromJson),
        notices: _list(j['notices'], NoticeItem.fromJson),
        vehicles: _list(j['vehicles'], VehicleRecord.fromJson),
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
