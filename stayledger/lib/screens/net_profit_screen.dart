import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/analytics_data.dart';
import '../services/app_store.dart';
import '../widgets/analytics_charts.dart';
import '../widgets/common.dart';

/// Net profit (all collections minus expenses) with trend chart and findings.
class NetProfitScreen extends StatefulWidget {
  final AppStore store;
  const NetProfitScreen({super.key, required this.store});

  @override
  State<NetProfitScreen> createState() => _NetProfitScreenState();
}

class _NetProfitScreenState extends State<NetProfitScreen> {
  /// Number of months shown; 0 means everything on record.
  int _range = 6;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final now = DateTime.now();
        final totals = CollectionTotals.compute(
          store,
          propertyId: store.selectedPropertyId,
          now: now,
        );
        final byKey = <String, MonthTotal>{
          for (final y in totals.years)
            for (final m in y.months) m.monthKey: m,
        };
        MonthTotal monthAgo(int back) {
          final key = formatMonthKey(DateTime(now.year, now.month - back, 1));
          return byKey[key] ??
              MonthTotal(
                  monthKey: key, rent: 0, electricity: 0, expenses: 0);
        }

        var count = _range;
        if (count == 0) {
          final active = byKey.values
              .where((m) => m.collected != 0 || m.expenses != 0)
              .map((m) => m.monthKey)
              .toList()
            ..sort();
          count = 1;
          if (active.isNotEmpty) {
            final first = active.first.split('-');
            count = (now.year - int.parse(first[0])) * 12 +
                now.month -
                int.parse(first[1]) +
                1;
          }
        }
        final months = [for (var i = count - 1; i >= 0; i--) monthAgo(i)];
        final collected = months.fold(0.0, (a, m) => a + m.collected);
        final expenses = months.fold(0.0, (a, m) => a + m.expenses);
        final net = collected - expenses;
        final margin = collected <= 0 ? 0.0 : net / collected * 100;
        final previousNet = _range == 0
            ? null
            : [for (var i = 0; i < count; i++) monthAgo(count + i)]
                .fold<double>(0.0, (a, m) => a + m.net);

        final active = months
            .where((m) => m.collected != 0 || m.expenses != 0)
            .toList();
        MonthTotal? best;
        MonthTotal? worst;
        for (final m in active) {
          if (best == null || m.net > best.net) best = m;
          if (worst == null || m.net < worst.net) worst = m;
        }
        final profitable = active.where((m) => m.net > 0).length;

        final keys = {for (final m in months) m.monthKey};
        final today = formatIsoDate(now);
        final categories = <String, double>{};
        for (final e in store.visibleExpenses) {
          if (e.date.length < 10 || e.date.compareTo(today) > 0) continue;
          if (!keys.contains(e.date.substring(0, 7))) continue;
          categories[e.category] = (categories[e.category] ?? 0) + e.amount;
        }
        final topCategories = categories.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

        final findings = <String>[];
        if (active.isEmpty) {
          findings.add('No collections or expenses recorded in this period.');
        } else {
          findings.add(net >= 0
              ? 'You kept ${margin.toStringAsFixed(0)}% of what you collected.'
              : 'Expenses were ${fmtMoney(-net)} more than collections.');
          if (previousNet != null && previousNet != 0) {
            final diff = net - previousNet;
            findings.add(
                'Net profit is ${diff >= 0 ? 'up' : 'down'} ${fmtMoney(diff.abs())} compared with the $count months before.');
          }
          final last = monthAgo(1);
          final before = monthAgo(2);
          if (last.net != before.net) {
            final diff = last.net - before.net;
            findings.add(
                '${monthLabel(last.monthKey)} made ${fmtMoney(diff.abs())} ${diff > 0 ? 'more' : 'less'} than ${monthLabel(before.monthKey)}.');
          }
          if (topCategories.isNotEmpty && expenses > 0) {
            final top = topCategories.first;
            findings.add(
                '${top.key} is your biggest cost at ${(top.value / expenses * 100).toStringAsFixed(0)}% of expenses.');
          }
          if (store.totalOverdueDues > 0) {
            findings.add(
                'Collecting overdue dues would add ${fmtMoney(store.totalOverdueDues)}.');
          }
        }

        final color = net >= 0 ? kEmeraldColor : kCoralColor;

        return Scaffold(
          appBar: AppBar(title: const Text('Net Profit')),
          body: ListView(
            padding: EdgeInsets.fromLTRB(
                16, 4, 16, MediaQuery.paddingOf(context).bottom + 24),
            children: [
              Wrap(
                spacing: 8,
                children: [
                  for (final option in const [
                    (6, '6 Months'),
                    (12, '12 Months'),
                    (0, 'All Time'),
                  ])
                    ChoiceChip(
                      label: Text(option.$2),
                      selected: _range == option.$1,
                      onSelected: (_) => setState(() => _range = option.$1),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Net profit for this period',
                          style: TextStyle(color: AppTheme.slate)),
                      Text(fmtMoney(net),
                          style: TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1,
                              color: color)),
                      const SizedBox(height: 8),
                      _line('Collected (incl. electricity)', collected),
                      _line('Expenses', expenses),
                    ],
                  ),
                ),
              ),
              const SectionHeader(title: 'Monthly Net Profit'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: NetProfitBarChart(months: months),
                ),
              ),
              const SectionHeader(title: 'Analysis'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      for (final f in findings)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.lightbulb_outline,
                                  size: 18, color: AppTheme.warning),
                              const SizedBox(width: 10),
                              Expanded(child: Text(f)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (active.isNotEmpty) ...[
                const SectionHeader(title: 'Key Figures'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        _line('Average per active month', net / active.length),
                        _line('Best: ${monthLabel(best!.monthKey)}', best.net),
                        _line('Weakest: ${monthLabel(worst!.monthKey)}',
                            worst.net),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              const Expanded(child: Text('Profitable months')),
                              Text('$profitable of ${active.length}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (topCategories.isNotEmpty) ...[
                const SectionHeader(title: 'Where The Money Went'),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        for (final c in topCategories) ...[
                          _line(c.key, c.value),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: expenses <= 0
                                  ? 0
                                  : (c.value / expenses).clamp(0.0, 1.0),
                              minHeight: 8,
                              color: kCoralColor,
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _line(String label, double value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(child: Text(label)),
            Text(fmtMoney(value),
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
        ),
      );
}
