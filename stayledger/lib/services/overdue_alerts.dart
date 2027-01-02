import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/models.dart';
import '../widgets/common.dart';
import 'app_store.dart';
import 'dues_outlook.dart';

/// Plans overdue notifications for the coming weeks and hands them to Android,
/// which shows them even while the app is closed.
class OverdueAlerts {
  static const _channel = MethodChannel('com.stayledger.app/local_io');
  static String? _lastSent;

  /// One rent and one electricity alert per day, for each day on which
  /// something will be overdue if nothing more is paid.
  static List<Map<String, Object>> plan(
    AppStore store, {
    DateTime? now,
    int days = 30,
  }) {
    final current = now ?? DateTime.now();
    final dues = openDues(store);
    final alerts = <Map<String, Object>>[];
    for (var i = 0; i < days; i++) {
      final at = DateTime(current.year, current.month, current.day + i, 9);
      final day = formatIsoDate(at);
      for (final electricity in [false, true]) {
        final late = dues
            .where((d) =>
                d.isElectricity == electricity &&
                d.dueDate.compareTo(day) < 0)
            .toList();
        if (late.isEmpty) continue;
        final total = late.fold(0.0, (a, b) => a + b.balance);
        alerts.add({
          'at': at.millisecondsSinceEpoch,
          'date': day,
          'type': electricity ? 'electricity' : 'rent',
          'title': electricity ? 'Electricity & water overdue' : 'Rent overdue',
          'body':
              '${fmtMoney(total)} overdue across ${late.length} ${late.length == 1 ? 'entry' : 'entries'}',
        });
      }
    }
    return alerts;
  }

  static Future<void> sync(AppStore store) async {
    final payload = jsonEncode(plan(store));
    if (payload == _lastSent) return;
    _lastSent = payload;
    try {
      await _channel.invokeMethod('scheduleAlerts', {'alerts': payload});
    } catch (_) {
      // No Android side (tests, other platforms): try again on the next change.
      _lastSent = null;
    }
  }
}
