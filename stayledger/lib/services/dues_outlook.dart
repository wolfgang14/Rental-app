import '../models/models.dart';
import 'app_store.dart';

/// An unpaid rent charge or electricity bill.
class OpenDue {
  final bool isElectricity;
  final String propertyId;
  final String tenantId;
  final String title;
  final String dueDate; // YYYY-MM-DD
  final double balance;

  const OpenDue({
    required this.isElectricity,
    required this.propertyId,
    required this.tenantId,
    required this.title,
    required this.dueDate,
    required this.balance,
  });
}

/// Everything still unpaid, oldest due date first. Rent includes other charges.
List<OpenDue> openDues(AppStore store, {String? propertyId}) {
  bool wanted(String pid) => propertyId == null || pid == propertyId;
  return [
    for (final d in store.data.dues)
      if (d.balance > 0.01 && wanted(d.propertyId))
        OpenDue(
          isElectricity: d.category == 'Electricity',
          propertyId: d.propertyId,
          tenantId: d.tenantId,
          title: d.title,
          dueDate: d.dueDate,
          balance: d.balance,
        ),
    for (final b in store.data.electricityBills)
      if (b.balance > 0.01 && wanted(b.propertyId))
        OpenDue(
          isElectricity: true,
          propertyId: b.propertyId,
          tenantId: b.tenantId,
          title: b.waterCharge > 0
              ? 'Electricity & water bill'
              : 'Electricity bill',
          dueDate: b.dueDate,
          balance: b.balance,
        ),
  ]..sort((a, b) => a.dueDate.compareTo(b.dueDate));
}

/// Unpaid items not yet late that fall due before the month ends.
List<OpenDue> dueLaterThisMonth(
  AppStore store, {
  String? propertyId,
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  final today = formatIsoDate(current);
  final month = formatMonthKey(current);
  return openDues(store, propertyId: propertyId)
      .where((d) =>
          d.dueDate.compareTo(today) >= 0 && d.dueDate.startsWith(month))
      .toList();
}
