import 'package:material_ui/material_ui.dart';

import '../services/app_store.dart';
import '../services/local_io.dart';
import '../widgets/common.dart';

class ReportsScreen extends StatelessWidget {
  final AppStore store;
  const ReportsScreen({super.key, required this.store});

  static const List<(String key, String label, String desc)> _reports = [
    ('tenants_active', 'Active Tenants', 'All staying & notice tenants with dues'),
    ('tenants_notice', 'Under Notice', 'Upcoming exits & deposits'),
    ('tenants_old', 'Old & Blacklisted', 'Archived resident history'),
    ('beds_vacancy', 'Rooms & Vacancy', 'Complete room-level inventory'),
    ('dues_all', 'All Dues Ledger', 'Rent, electricity & custom charges'),
    ('dues_overdue', 'Overdue Dues', 'Past-due balances with late fines'),
    ('collections', 'Collections / Receipts', 'Every payment, mode & UTR'),
    ('expenses', 'Expenses Report', 'All property expenses & vendors'),
    ('pnl', 'Profit & Loss', 'Monthly collections vs expenses'),
    ('deposits', 'Security Deposits', 'Held deposits & settlements'),
    ('electricity', 'Electricity Readings', 'Sub-meter logs & billed units'),
    ('bookings', 'Bookings & Tokens', 'Reserved rooms & token amounts'),
    ('staff_salaries', 'Staff Salaries', 'Advances, deductions & net pay'),
    ('agreements', 'Rent Agreements', 'Dates, signed status & terms'),
  ];

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final modeTotals = <String, double>{};
        for (final p in store.visiblePayments) {
          modeTotals[p.mode] = (modeTotals[p.mode] ?? 0) + p.amount;
        }
        final totalCol =
            modeTotals.values.fold(0.0, (a, b) => a + b);

        final expByCat = <String, double>{};
        for (final e in store.visibleExpenses) {
          expByCat[e.category] = (expByCat[e.category] ?? 0) + e.amount;
        }
        final totalExp = expByCat.values.fold(0.0, (a, b) => a + b);

        return Scaffold(
          appBar: AppBar(title: const Text('Reports')),
          body: ListView(
            padding: EdgeInsets.fromLTRB(
                14, 10, 14, MediaQuery.paddingOf(context).bottom + 24),
            children: [
              const SectionHeader(title: 'Payment Mode Breakdown'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: modeTotals.isEmpty
                      ? const Text('No payment records yet.')
                      : Column(
                          children: [
                            for (final e in modeTotals.entries)
                              _ratioRow(e.key, e.value, totalCol,
                                  AppTheme.success),
                          ],
                        ),
                ),
              ),

              const SectionHeader(title: 'Expense Category Breakdown'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: expByCat.isEmpty
                      ? const Text('No expense records yet.')
                      : Column(
                          children: [
                            for (final e in expByCat.entries)
                              _ratioRow(
                                  e.key, e.value, totalExp, AppTheme.danger),
                          ],
                        ),
                ),
              ),

              SectionHeader(title: 'Export CSV Reports (${_reports.length})'),
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < _reports.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.table_chart_outlined,
                            color: AppTheme.primary),
                        title: Text(_reports[i].$2,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 13.5)),
                        subtitle: Text(_reports[i].$3,
                            style: const TextStyle(fontSize: 11.5)),
                        trailing: const Icon(Icons.file_download_outlined),
                        onTap: () async {
                          final csv = store.buildCsvReport(_reports[i].$1);
                          final saved = await LocalIo.exportFile(
                            fileName:
                                'stayledger_${_reports[i].$1}_${todayIso()}.csv',
                            mimeType: 'text/csv',
                            content: csv,
                          );
                          if (!context.mounted) return;
                          showSnack(
                            context,
                            saved != null
                                ? 'Exported $saved'
                                : 'Export cancelled',
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _ratioRow(String label, double val, double total, Color color) {
    final pct = total <= 0 ? 0.0 : (val / total);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w600)),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                value: pct.clamp(0, 1),
                minHeight: 8,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 72,
            child: Text(fmtMoney(val),
                textAlign: TextAlign.end,
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}
