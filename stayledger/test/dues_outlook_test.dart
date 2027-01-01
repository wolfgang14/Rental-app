import 'package:flutter_test/flutter_test.dart';
import 'package:stayledger/models/models.dart';
import 'package:stayledger/services/app_store.dart';
import 'package:stayledger/services/dues_outlook.dart';
import 'package:stayledger/services/overdue_alerts.dart';

DueItem _due(String id, String date, {double paid = 0}) => DueItem(
      id: id,
      propertyId: 'p1',
      tenantId: 't1',
      monthKey: date.substring(0, 7),
      category: 'Rent',
      title: 'Rent',
      amount: 1000,
      paidAmount: paid,
      dueDate: date,
    );

void main() {
  final store = AppStore(
    initialData: AppData(
      dues: [
        _due('late', '2026-12-20', paid: 400),
        _due('soon', '2027-01-15'),
        _due('next', '2027-02-01'),
        _due('paid', '2027-01-10', paid: 1000),
      ],
    ),
  );
  final now = DateTime(2027, 1, 2);

  test('due this month skips overdue, paid and later months', () {
    final items = dueLaterThisMonth(store, now: now);
    expect(items.map((d) => d.dueDate), ['2027-01-15']);
  });

  test('alerts include part-paid overdue rent and grow as dates pass', () {
    final alerts = OverdueAlerts.plan(store, now: now);
    expect(alerts.length, 30);
    expect(alerts.first['type'], 'rent');
    expect(alerts.first['body'], contains('1 entry'));
    expect(alerts.last['body'], contains('2 entries'));
  });
}
