import '../models/models.dart';
import 'app_store.dart';

/// Timeframe options for filtering the Analytics tab.
enum AnalyticsTimeframe {
  thisMonth('This Month'),
  last3Months('Last 3 Months'),
  last6Months('Last 6 Months'),
  thisYear('This Year');

  final String label;
  const AnalyticsTimeframe(this.label);

  /// Returns ordered `YYYY-MM` keys (oldest -> newest) for this timeframe.
  List<String> monthKeys(DateTime now) {
    switch (this) {
      case AnalyticsTimeframe.thisMonth:
        return [formatMonthKey(DateTime(now.year, now.month, 1))];
      case AnalyticsTimeframe.last3Months:
        return [
          for (var i = 2; i >= 0; i--)
            formatMonthKey(DateTime(now.year, now.month - i, 1)),
        ];
      case AnalyticsTimeframe.last6Months:
        return [
          for (var i = 5; i >= 0; i--)
            formatMonthKey(DateTime(now.year, now.month - i, 1)),
        ];
      case AnalyticsTimeframe.thisYear:
        return [
          for (var m = 1; m <= now.month; m++)
            formatMonthKey(DateTime(now.year, m, 1)),
        ];
    }
  }
}

class MonthlyBarPoint {
  final String monthKey;
  final double collected;
  final double expenses;

  const MonthlyBarPoint({
    required this.monthKey,
    required this.collected,
    required this.expenses,
  });

  double get net => collected - expenses;
}

class OverdueBucket {
  final String label;
  final int tenantCount;
  final int itemCount;
  final double amount;

  const OverdueBucket({
    required this.label,
    required this.tenantCount,
    required this.itemCount,
    required this.amount,
  });
}

class PropertyRankItem {
  final Property property;
  final double billed;
  final double collected;
  final double expenses;

  const PropertyRankItem({
    required this.property,
    required this.billed,
    required this.collected,
    required this.expenses,
  });

  double get netProfit => collected - expenses;
  double get collectionRate =>
      billed <= 0 ? (collected > 0 ? 100.0 : 0.0) : (collected / billed * 100).clamp(0, 100);
}

class CategoryShare {
  final String category;
  final double amount;
  final double sharePct;

  const CategoryShare({
    required this.category,
    required this.amount,
    required this.sharePct,
  });
}

/// Pure, testable snapshot of all metrics and chart series for Analytics.
class AnalyticsSnapshot {
  final AnalyticsTimeframe timeframe;
  final String? propertyId;
  final List<String> monthKeys;

  // NOI Summary
  final double grossBilled;
  final double actualCollected;
  final double totalExpenses;
  final double electricityExpenses;
  final double electricityBilled;
  final double electricityCollected;
  final double electricityPending;
  final double netCashFlow;
  final double collectionEfficiencyPct;

  // Collection & Dues Donut slices (for selected timeframe)
  final double donutCollected;
  final double donutPending;
  final double donutOverdue;
  final double donutTotal;

  // Monthly trend bars
  final List<MonthlyBarPoint> monthlyTrend;

  // Occupancy (rooms & beds)
  final int occupiedRooms;
  final int vacantRooms;
  final int noticeRooms;
  final int reservedRooms;
  final int blockedRooms;
  final int totalRooms;
  final double roomOccupancyRate;

  final int occupiedBeds;
  final int vacantBeds;
  final int noticeBeds;
  final int reservedBeds;
  final int blockedBeds;
  final int totalBeds;
  final double bedOccupancyRate;

  // Overdue aging (all currently overdue visible dues)
  final OverdueBucket overdue1to7;
  final OverdueBucket overdue8to30;
  final OverdueBucket overdue30Plus;
  final int totalOverdueTenants;
  final int totalOverdueItems;
  final double totalOverdueAmount;

  // Breakdowns
  final List<PropertyRankItem> propertyRankings;
  final List<CategoryShare> expenseBreakdown;
  final List<CategoryShare> collectionByMode;

  const AnalyticsSnapshot({
    required this.timeframe,
    required this.propertyId,
    required this.monthKeys,
    required this.grossBilled,
    required this.actualCollected,
    required this.totalExpenses,
    required this.electricityExpenses,
    required this.electricityBilled,
    required this.electricityCollected,
    required this.electricityPending,
    required this.netCashFlow,
    required this.collectionEfficiencyPct,
    required this.donutCollected,
    required this.donutPending,
    required this.donutOverdue,
    required this.donutTotal,
    required this.monthlyTrend,
    required this.occupiedRooms,
    required this.vacantRooms,
    required this.noticeRooms,
    required this.reservedRooms,
    required this.blockedRooms,
    required this.totalRooms,
    required this.roomOccupancyRate,
    required this.occupiedBeds,
    required this.vacantBeds,
    required this.noticeBeds,
    required this.reservedBeds,
    required this.blockedBeds,
    required this.totalBeds,
    required this.bedOccupancyRate,
    required this.overdue1to7,
    required this.overdue8to30,
    required this.overdue30Plus,
    required this.totalOverdueTenants,
    required this.totalOverdueItems,
    required this.totalOverdueAmount,
    required this.propertyRankings,
    required this.expenseBreakdown,
    required this.collectionByMode,
  });

  static AnalyticsSnapshot compute(
    AppStore store, {
    required AnalyticsTimeframe timeframe,
    String? propertyId,
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);
    final todayStr = formatIsoDate(today);
    final months = timeframe.monthKeys(current);
    final monthSet = months.toSet();

    bool matchProp(String pid) => propertyId == null || pid == propertyId;
    bool matchMonthKey(String mk) => monthSet.contains(mk);
    bool matchDateStr(String iso) =>
        iso.length >= 7 && monthSet.contains(iso.substring(0, 7));

    final scopedDues = store.data.dues
        .where((d) => matchProp(d.propertyId) && d.category != 'Electricity')
        .toList();
    final scopedPayments = store.data.payments
        .where((p) => matchProp(p.propertyId) && p.category != 'Electricity')
        .toList();
    final scopedExpenses =
        store.data.expenses.where((e) => matchProp(e.propertyId)).toList();

    final scopedElecBills = store.data.electricityBills
        .where((b) => matchProp(b.propertyId))
        .toList();
    final scopedElecPayments = store.data.electricityPayments
        .where((p) => matchProp(p.propertyId))
        .toList();

    final periodElecBills =
        scopedElecBills.where((b) => matchDateStr(b.billingDate)).toList();
    final periodElecPayments =
        scopedElecPayments.where((p) => matchDateStr(p.paymentDate)).toList();
    final electricityBilled =
        periodElecBills.fold(0.0, (a, b) => a + b.totalAmount);
    final electricityCollected =
        periodElecPayments.fold(0.0, (a, b) => a + b.amount);
    final electricityPending =
        scopedElecBills.fold(0.0, (a, b) => a + b.balance);

    // Timeframe-filtered totals (pure rent)
    final periodDues = scopedDues.where((d) => matchMonthKey(d.monthKey)).toList();
    final periodPayments =
        scopedPayments.where((p) => matchDateStr(p.paidDate)).toList();
    final periodExpenses =
        scopedExpenses.where((e) => matchDateStr(e.date)).toList();

    final grossBilled = periodDues.fold(0.0, (a, b) => a + b.totalDue);
    final actualCollected = periodPayments.fold(0.0, (a, b) => a + b.amount);
    final totalExpenses = periodExpenses.fold(0.0, (a, b) => a + b.amount);
    final electricityExpenses = periodExpenses
        .where((e) => e.category.toLowerCase().contains('electric'))
        .fold(0.0, (a, b) => a + b.amount);
    final netCashFlow = actualCollected - totalExpenses;
    final collectionEfficiencyPct = grossBilled <= 0
        ? (actualCollected > 0 ? 100.0 : 0.0)
        : (actualCollected / grossBilled * 100).clamp(0.0, 100.0);

    // Donut breakdown based on due items in timeframe
    double donutCol = 0;
    double donutPend = 0;
    double donutOver = 0;
    for (final d in periodDues) {
      donutCol += d.paidAmount.clamp(0.0, d.totalDue);
      final bal = d.balance;
      if (bal > 0.01) {
        if (d.statusAt(todayStr) == 'overdue') {
          donutOver += bal;
        } else {
          donutPend += bal;
        }
      }
    }
    final donutTotal = donutCol + donutPend + donutOver;

    // Monthly grouped bars
    final trend = <MonthlyBarPoint>[];
    for (final mk in months) {
      final col = scopedPayments
          .where((p) => p.paidDate.startsWith(mk))
          .fold(0.0, (a, b) => a + b.amount);
      final exp = scopedExpenses
          .where((e) => e.date.startsWith(mk))
          .fold(0.0, (a, b) => a + b.amount);
      trend.add(MonthlyBarPoint(monthKey: mk, collected: col, expenses: exp));
    }

    // Occupancy for scoped property
    final scopedRooms =
        store.data.rooms.where((r) => matchProp(r.propertyId)).toList();
    int occR = 0, vacR = 0, notR = 0, resR = 0, blkR = 0;
    for (final r in scopedRooms) {
      switch (store.roomOccupancyStatus(r.id)) {
        case 'occupied':
          occR++;
          break;
        case 'notice':
          notR++;
          break;
        case 'reserved':
          resR++;
          break;
        case 'blocked':
          blkR++;
          break;
        default:
          vacR++;
      }
    }
    final roomRate = scopedRooms.isEmpty
        ? 0.0
        : ((occR + notR) / scopedRooms.length * 100).clamp(0.0, 100.0);

    final scopedBeds =
        store.data.beds.where((b) => matchProp(b.propertyId)).toList();
    int occB = 0, vacB = 0, notB = 0, resB = 0, blkB = 0;
    for (final b in scopedBeds) {
      switch (b.status) {
        case 'occupied':
          occB++;
          break;
        case 'notice':
          notB++;
          break;
        case 'reserved':
          resB++;
          break;
        case 'blocked':
          blkB++;
          break;
        default:
          vacB++;
      }
    }
    final bedRate = scopedBeds.isEmpty
        ? 0.0
        : ((occB + notB) / scopedBeds.length * 100).clamp(0.0, 100.0);

    // Overdue aging buckets (1-7, 8-30, 30+ days) across all currently overdue visible dues
    final t1to7 = <String>{};
    final t8to30 = <String>{};
    final t30Plus = <String>{};
    final tAll = <String>{};
    int c1to7 = 0, c8to30 = 0, c30Plus = 0;
    double a1to7 = 0, a8to30 = 0, a30Plus = 0;

    for (final d in scopedDues) {
      if (d.balance <= 0.01) continue;
      if (d.statusAt(todayStr) != 'overdue') continue;
      final dueDt = DateTime.tryParse(d.dueDate);
      if (dueDt == null) continue;
      final daysLate =
          today.difference(DateTime(dueDt.year, dueDt.month, dueDt.day)).inDays;
      if (daysLate <= 0) continue;
      tAll.add(d.tenantId);
      if (daysLate <= 7) {
        t1to7.add(d.tenantId);
        c1to7++;
        a1to7 += d.balance;
      } else if (daysLate <= 30) {
        t8to30.add(d.tenantId);
        c8to30++;
        a8to30 += d.balance;
      } else {
        t30Plus.add(d.tenantId);
        c30Plus++;
        a30Plus += d.balance;
      }
    }

    // Property-wise rankings (pure rent, across all properties)
    final rankings = <PropertyRankItem>[];
    for (final prop in store.data.properties) {
      final pBilled = store.data.dues
          .where((d) =>
              d.propertyId == prop.id &&
              d.category != 'Electricity' &&
              matchMonthKey(d.monthKey))
          .fold(0.0, (a, b) => a + b.totalDue);
      final pCollected = store.data.payments
          .where((p) =>
              p.propertyId == prop.id &&
              p.category != 'Electricity' &&
              matchDateStr(p.paidDate))
          .fold(0.0, (a, b) => a + b.amount);
      final pExpenses = store.data.expenses
          .where((e) => e.propertyId == prop.id && matchDateStr(e.date))
          .fold(0.0, (a, b) => a + b.amount);
      rankings.add(PropertyRankItem(
        property: prop,
        billed: pBilled,
        collected: pCollected,
        expenses: pExpenses,
      ));
    }
    rankings.sort((a, b) {
      final cmpRate = b.collectionRate.compareTo(a.collectionRate);
      if (cmpRate != 0) return cmpRate;
      return b.netProfit.compareTo(a.netProfit);
    });

    // Expense breakdown by category (sorted descending)
    final expMap = <String, double>{};
    for (final e in periodExpenses) {
      expMap[e.category] = (expMap[e.category] ?? 0) + e.amount;
    }
    final expBreakdown = expMap.entries
        .map((e) => CategoryShare(
              category: e.key,
              amount: e.value,
              sharePct: totalExpenses <= 0 ? 0.0 : (e.value / totalExpenses * 100),
            ))
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));

    // Collection by payment mode (sorted descending)
    final modeMap = <String, double>{};
    for (final p in periodPayments) {
      modeMap[p.mode] = (modeMap[p.mode] ?? 0) + p.amount;
    }
    final modeBreakdown = modeMap.entries
        .map((e) => CategoryShare(
              category: e.key,
              amount: e.value,
              sharePct:
                  actualCollected <= 0 ? 0.0 : (e.value / actualCollected * 100),
            ))
        .toList()
      ..sort((a, b) => b.amount.compareTo(a.amount));

    return AnalyticsSnapshot(
      timeframe: timeframe,
      propertyId: propertyId,
      monthKeys: months,
      grossBilled: grossBilled,
      actualCollected: actualCollected,
      totalExpenses: totalExpenses,
      electricityExpenses: electricityExpenses,
      electricityBilled: electricityBilled,
      electricityCollected: electricityCollected,
      electricityPending: electricityPending,
      netCashFlow: netCashFlow,
      collectionEfficiencyPct: collectionEfficiencyPct,
      donutCollected: donutCol,
      donutPending: donutPend,
      donutOverdue: donutOver,
      donutTotal: donutTotal,
      monthlyTrend: trend,
      occupiedRooms: occR,
      vacantRooms: vacR,
      noticeRooms: notR,
      reservedRooms: resR,
      blockedRooms: blkR,
      totalRooms: scopedRooms.length,
      roomOccupancyRate: roomRate,
      occupiedBeds: occB,
      vacantBeds: vacB,
      noticeBeds: notB,
      reservedBeds: resB,
      blockedBeds: blkB,
      totalBeds: scopedBeds.length,
      bedOccupancyRate: bedRate,
      overdue1to7: OverdueBucket(
        label: '1–7 days',
        tenantCount: t1to7.length,
        itemCount: c1to7,
        amount: a1to7,
      ),
      overdue8to30: OverdueBucket(
        label: '8–30 days',
        tenantCount: t8to30.length,
        itemCount: c8to30,
        amount: a8to30,
      ),
      overdue30Plus: OverdueBucket(
        label: '30+ days',
        tenantCount: t30Plus.length,
        itemCount: c30Plus,
        amount: a30Plus,
      ),
      totalOverdueTenants: tAll.length,
      totalOverdueItems: c1to7 + c8to30 + c30Plus,
      totalOverdueAmount: a1to7 + a8to30 + a30Plus,
      propertyRankings: rankings,
      expenseBreakdown: expBreakdown,
      collectionByMode: modeBreakdown,
    );
  }
}

/// Money in and out for one calendar month.
class MonthTotal {
  final String monthKey;
  final double rent;
  final double electricity;
  final double expenses;

  const MonthTotal({
    required this.monthKey,
    required this.rent,
    required this.electricity,
    required this.expenses,
  });

  double get collected => rent + electricity;
  double get net => collected - expenses;
}

class YearTotal {
  final int year;
  final List<MonthTotal> months;

  const YearTotal({required this.year, required this.months});

  double get collected => months.fold(0.0, (a, m) => a + m.collected);
  double get expenses => months.fold(0.0, (a, m) => a + m.expenses);
  double get net => collected - expenses;
}

/// All-time, year-to-date and month-to-date totals. Entries dated after
/// today are left out, and electricity collections are counted.
class CollectionTotals {
  final double allRent;
  final double allElectricity;
  final double allExpenses;
  final double monthCollected;
  final double monthExpenses;
  final double yearCollected;
  final double yearExpenses;

  /// Newest year first; always includes the current year.
  final List<YearTotal> years;

  const CollectionTotals({
    required this.allRent,
    required this.allElectricity,
    required this.allExpenses,
    required this.monthCollected,
    required this.monthExpenses,
    required this.yearCollected,
    required this.yearExpenses,
    required this.years,
  });

  double get allCollected => allRent + allElectricity;
  double get allNet => allCollected - allExpenses;

  static CollectionTotals compute(
    AppStore store, {
    String? propertyId,
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final todayStr = formatIsoDate(current);
    final monthNow = formatMonthKey(current);

    final rent = <String, double>{};
    final elec = <String, double>{};
    final exp = <String, double>{};

    void add(Map<String, double> map, String pid, String date, double amount) {
      if (propertyId != null && pid != propertyId) return;
      if (date.length < 10 || date.compareTo(todayStr) > 0) return;
      final mk = date.substring(0, 7);
      map[mk] = (map[mk] ?? 0) + amount;
    }

    for (final p in store.data.payments) {
      if (p.category == 'Electricity') continue;
      add(rent, p.propertyId, p.paidDate, p.amount);
    }
    for (final p in store.data.electricityPayments) {
      add(elec, p.propertyId, p.paymentDate, p.amount);
    }
    for (final e in store.data.expenses) {
      add(exp, e.propertyId, e.date, e.amount);
    }

    final yearSet = <int>{current.year};
    for (final mk in [...rent.keys, ...elec.keys, ...exp.keys]) {
      final y = int.tryParse(mk.substring(0, 4));
      if (y != null) yearSet.add(y);
    }

    final years = [
      for (final y in yearSet.toList()..sort((a, b) => b.compareTo(a)))
        YearTotal(
          year: y,
          months: [
            for (var m = 1; m <= (y == current.year ? current.month : 12); m++)
              MonthTotal(
                monthKey: formatMonthKey(DateTime(y, m, 1)),
                rent: rent[formatMonthKey(DateTime(y, m, 1))] ?? 0,
                electricity: elec[formatMonthKey(DateTime(y, m, 1))] ?? 0,
                expenses: exp[formatMonthKey(DateTime(y, m, 1))] ?? 0,
              ),
          ],
        ),
    ];

    double sum(Map<String, double> map) => map.values.fold(0.0, (a, b) => a + b);
    final thisYear = years.firstWhere((y) => y.year == current.year);

    return CollectionTotals(
      allRent: sum(rent),
      allElectricity: sum(elec),
      allExpenses: sum(exp),
      monthCollected: (rent[monthNow] ?? 0) + (elec[monthNow] ?? 0),
      monthExpenses: exp[monthNow] ?? 0,
      yearCollected: thisYear.collected,
      yearExpenses: thisYear.expenses,
      years: years,
    );
  }
}
