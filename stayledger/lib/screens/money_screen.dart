import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/app_store.dart';
import '../services/local_io.dart';
import '../widgets/common.dart';

class MoneyScreen extends StatefulWidget {
  final AppStore store;
  const MoneyScreen({super.key, required this.store});

  @override
  State<MoneyScreen> createState() => _MoneyScreenState();
}

class _MoneyScreenState extends State<MoneyScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 5, vsync: this);
  String _dueFilter = 'overdue'; // overdue, pending, paid, all
  String _dueCatFilter = 'All';
  String _modeFilter = 'All';
  String _expCatFilter = 'All';
  final _dueSearchCtrl = TextEditingController();
  final _paySearchCtrl = TextEditingController();
  final _expSearchCtrl = TextEditingController();

  @override
  void dispose() {
    _tabs.dispose();
    _dueSearchCtrl.dispose();
    _paySearchCtrl.dispose();
    _expSearchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return Column(
      children: [
        Container(
          color: Theme.of(context).colorScheme.surface,
          child: TabBar(
            controller: _tabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: const [
              Tab(text: 'Dues'),
              Tab(text: 'Receipts'),
              Tab(text: 'Electricity'),
              Tab(text: 'Expenses'),
              Tab(text: 'Deposits'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _duesTab(store),
              _paymentsTab(store),
              _electricityTab(store),
              _expensesTab(store),
              _depositsTab(store),
            ],
          ),
        ),
      ],
    );
  }

  Widget _duesTab(AppStore store) {
    final today = todayIso();
    final q = _dueSearchCtrl.text.trim().toLowerCase();
    final all = store.visibleDues;
    final filtered = all.where((d) {
      final st = d.statusAt(today);
      if (_dueFilter == 'pending' && st == 'paid') return false;
      if (_dueFilter == 'overdue' && st != 'overdue') return false;
      if (_dueFilter == 'paid' && st != 'paid') return false;
      if (_dueCatFilter != 'All' && d.category != _dueCatFilter) return false;
      if (q.isNotEmpty) {
        final tName = store.tenantById(d.tenantId)?.fullName ?? '';
        final hay = '$tName ${d.title} ${d.category} ${d.notes}'.toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            14, 10, 14, MediaQuery.paddingOf(context).bottom + 90),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: () {
                  final mk = currentMonthKey();
                  final n = store.generateMonthlyRentCycle(mk);
                  showSnack(
                      context,
                      n > 0
                          ? 'Generated $n due(s) for ${monthLabel(mk)}'
                          : 'All rent dues already exist for ${monthLabel(mk)}');
                },
                icon: const Icon(Icons.autorenew, size: 18),
                label: Text('Run ${monthLabel(currentMonthKey())} Cycle'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  final n = store.applyLateFees();
                  showSnack(
                      context,
                      n > 0
                          ? 'Applied late fees to $n overdue due(s)'
                          : 'No new late fees due per policy');
                },
                icon: const Icon(Icons.gavel_outlined, size: 18),
                label: const Text('Apply Late Fees'),
              ),
              OutlinedButton.icon(
                onPressed: () => _showAddDueDialog(context, store),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add Charge'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _dueSearchCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search dues by tenant, title, or notes...',
              prefixIcon: const Icon(Icons.search, size: 19),
              suffixIcon: q.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        _dueSearchCtrl.clear();
                        setState(() {});
                      },
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final f in [
                  ('overdue', 'Overdue'),
                  ('pending', 'Unpaid / Partial'),
                  ('paid', 'Paid'),
                  ('all', 'All'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(f.$2, style: const TextStyle(fontSize: 12)),
                      selected: _dueFilter == f.$1,
                      onSelected: (_) => setState(() => _dueFilter = f.$1),
                    ),
                  ),
                for (final c in ['All', 'Rent', 'Electricity', 'Other'])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      label: Text(c == 'All' ? 'Any Type' : c,
                          style: const TextStyle(fontSize: 11.5)),
                      selected: _dueCatFilter == c,
                      onSelected: (_) => setState(() => _dueCatFilter = c),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (filtered.isEmpty)
            const EmptyState(
              icon: Icons.check_circle_outline,
              title: 'No matching dues',
              subtitle: 'Run the monthly rent cycle or adjust filters.',
            )
          else
            for (final d in filtered) ...[
              _dueCard(context, store, d, today),
              const SizedBox(height: 8),
            ],
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'collect_fab',
        onPressed: () {
          final targetDue =
              filtered.where((d) => d.balance > 0.01).firstOrNull ??
                  filtered.firstOrNull;
          showCollectPaymentSheet(
            context,
            store,
            preselectedTenantId: targetDue?.tenantId,
            preselectedDue: targetDue,
          );
        },
        icon: const Icon(Icons.currency_rupee),
        label: const Text('Collect'),
      ),
    );
  }

  Widget _dueCard(
      BuildContext context, AppStore store, DueItem d, String today) {
    final t = store.tenantById(d.tenantId);
    final st = d.statusAt(today);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t?.fullName ?? 'Tenant',
                        style: const TextStyle(
                            fontSize: 14.5, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '${d.title} • ${store.roomLabel(t?.roomId)}',
                        style: const TextStyle(
                            fontSize: 12, color: AppTheme.slate),
                      ),
                    ],
                  ),
                ),
                StatusBadge(label: st.toUpperCase(), color: statusColor(st)),
                IconButton(
                  tooltip: 'Delete Due',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.delete_outline,
                      size: 18, color: AppTheme.slate),
                  onPressed: () async {
                    final ok = await showConfirmDialog(
                      context,
                      title: 'Delete Due?',
                      message:
                          'Remove "${d.title}" (${fmtMoney(d.totalDue)})? Linked receipts remain intact.',
                      confirmLabel: 'Delete',
                      destructive: true,
                    );
                    if (ok) store.deleteDue(d.id);
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Due: ${shortDate(d.dueDate)} • Billed: ${fmtMoney(d.amount)}'
                    '${d.lateFeeApplied > 0 ? ' + ${fmtMoney(d.lateFeeApplied)} fine' : ''}'
                    ' • Paid: ${fmtMoney(d.paidAmount)}',
                    style: const TextStyle(fontSize: 11.5, color: AppTheme.slate),
                  ),
                ),
                Text(
                  fmtMoney(d.balance),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: d.balance > 0 ? AppTheme.danger : AppTheme.success,
                  ),
                ),
              ],
            ),
            if (d.notes.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(d.notes,
                  style: const TextStyle(fontSize: 11.5, color: AppTheme.slate)),
            ],
            if (d.balance > 0.01 && t != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(
                          ClipboardData(text: store.buildReminderText(t)));
                      showSnack(context, 'Reminder text copied (offline)');
                    },
                    icon: const Icon(Icons.copy, size: 15),
                    label: const Text('Copy Reminder'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    onPressed: () => showCollectPaymentSheet(
                      context,
                      store,
                      preselectedTenantId: t.id,
                      preselectedDue: d,
                    ),
                    icon: const Icon(Icons.payments_outlined, size: 15),
                    label: const Text('Record Paid'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _paymentsTab(AppStore store) {
    final q = _paySearchCtrl.text.trim().toLowerCase();
    final payments = store.visiblePayments.where((p) {
      if (_modeFilter != 'All' && p.mode != _modeFilter) return false;
      if (q.isNotEmpty) {
        final tName = store.tenantById(p.tenantId)?.fullName ?? '';
        final hay =
            '$tName ${p.receiptNo} ${p.utrRef} ${p.mode} ${p.category}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();

    final total = payments.fold(0.0, (a, b) => a + b.amount);
    return ListView(
      padding: EdgeInsets.fromLTRB(
          14, 10, 14, MediaQuery.paddingOf(context).bottom + 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Total Shown',
                          style:
                              TextStyle(fontSize: 12, color: AppTheme.slate)),
                      Text(fmtMoney(total),
                          style: const TextStyle(
                              fontSize: 20, fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                Text('${payments.length} receipt(s)',
                    style: const TextStyle(color: AppTheme.slate)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _paySearchCtrl,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Search receipts by tenant, receipt no., or UTR...',
            prefixIcon: const Icon(Icons.search, size: 19),
            suffixIcon: q.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      _paySearchCtrl.clear();
                      setState(() {});
                    },
                  )
                : null,
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final m in [
                'All',
                'UPI (Manual)',
                'Cash',
                'Bank/NEFT',
                'Cheque',
                'Card'
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(m, style: const TextStyle(fontSize: 11.5)),
                    selected: _modeFilter == m,
                    onSelected: (_) => setState(() => _modeFilter = m),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (payments.isEmpty)
          const EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'No receipts match',
            subtitle: 'Collected payments generate offline numbered receipts.',
          )
        else
          for (final p in payments) ...[
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppTheme.success.withValues(alpha: 0.14),
                  child: const Icon(Icons.receipt, color: AppTheme.success),
                ),
                title: Text(
                  '${store.tenantById(p.tenantId)?.fullName ?? 'Tenant'} • ${fmtMoney(p.amount)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  '${p.receiptNo} • ${shortDate(p.paidDate)} • ${p.mode}\n'
                  'By: ${p.collectedBy}${p.utrRef.isNotEmpty ? ' • UTR: ${p.utrRef}' : ''}',
                ),
                isThreeLine: true,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Print / View Receipt',
                      icon: const Icon(Icons.print_outlined, size: 20),
                      onPressed: () => showReceiptDialog(
                          context, p.receiptNo, store.buildReceiptText(p)),
                    ),
                    IconButton(
                      tooltip: 'Void Receipt',
                      icon: const Icon(Icons.delete_outline,
                          size: 20, color: AppTheme.danger),
                      onPressed: () async {
                        final ok = await showConfirmDialog(
                          context,
                          title: 'Void ${p.receiptNo}?',
                          message:
                              'Remove this ${fmtMoney(p.amount)} payment and restore the balance on its linked due.',
                          confirmLabel: 'Void',
                          destructive: true,
                        );
                        if (ok) {
                          store.deletePayment(p.id);
                          if (mounted) {
                            showSnack(context, 'Payment voided');
                          }
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  Widget _electricityTab(AppStore store) {
    final readings = store.visibleReadings;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: readings.isEmpty
          ? EmptyState(
              icon: Icons.electric_bolt_outlined,
              title: 'No meter readings',
              subtitle:
                  'Log room sub-meter readings to auto-split bills across room occupants.',
              buttonLabel: 'Add Reading',
              onPressed: () => showElectricityDialog(context, store),
            )
          : ListView.separated(
              padding: EdgeInsets.fromLTRB(
                  14, 10, 14, MediaQuery.paddingOf(context).bottom + 90),
              itemCount: readings.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (ctx, i) {
                final r = readings[i];
                final room = store.roomById(r.roomId);
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: AppTheme.warning.withValues(alpha: 0.14),
                      child: Icon(Icons.electric_meter_outlined,
                          color: r.billed ? AppTheme.success : AppTheme.warning),
                    ),
                    title: Text(
                      'Rm ${room?.roomNumber ?? ''} — ${r.units.toStringAsFixed(1)} kWh (${fmtMoney(r.totalAmount)})',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${r.openingReading.toStringAsFixed(0)} → ${r.closingReading.toStringAsFixed(0)} @ ₹${r.ratePerUnit}/unit • ${monthLabel(r.monthKey)}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        r.billed
                            ? StatusBadge(
                                label: 'Billed (${r.splitCount})',
                                color: AppTheme.success)
                            : FilledButton.tonal(
                                onPressed: () {
                                  final cnt = store.billExistingReading(r.id);
                                  showSnack(
                                      context,
                                      cnt > 0
                                          ? 'Posted split electricity due to $cnt tenant(s)'
                                          : 'No active occupants in this room');
                                },
                                child: const Text('Bill Room'),
                              ),
                        IconButton(
                          tooltip: 'Delete Reading',
                          icon: const Icon(Icons.delete_outline,
                              size: 19, color: AppTheme.slate),
                          onPressed: () async {
                            final ok = await showConfirmDialog(
                              context,
                              title: 'Delete Meter Reading?',
                              message:
                                  'Remove reading for Rm ${room?.roomNumber ?? ''} (${monthLabel(r.monthKey)})?',
                              confirmLabel: 'Delete',
                              destructive: true,
                            );
                            if (ok) store.deleteElectricityReading(r.id);
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'elec_fab',
        onPressed: () => showElectricityDialog(context, store),
        icon: const Icon(Icons.electric_bolt),
        label: const Text('Add Reading'),
      ),
    );
  }

  Widget _expensesTab(AppStore store) {
    final q = _expSearchCtrl.text.trim().toLowerCase();
    final expenses = store.visibleExpenses.where((e) {
      if (_expCatFilter != 'All' && e.category != _expCatFilter) return false;
      if (q.isNotEmpty) {
        final hay =
            '${e.title} ${e.vendor} ${e.category} ${e.paidBy} ${e.mode}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
    final total = expenses.fold(0.0, (a, b) => a + b.amount);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            14, 10, 14, MediaQuery.paddingOf(context).bottom + 90),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Total Expenses',
                            style: TextStyle(
                                fontSize: 12, color: AppTheme.slate)),
                        Text(fmtMoney(total),
                            style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.danger)),
                      ],
                    ),
                  ),
                  Text('${expenses.length} item(s)',
                      style: const TextStyle(color: AppTheme.slate)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _expSearchCtrl,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search expenses by title, vendor, or payer...',
              prefixIcon: const Icon(Icons.search, size: 19),
              suffixIcon: q.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        _expSearchCtrl.clear();
                        setState(() {});
                      },
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final c in [
                  'All',
                  'Maintenance',
                  'Electricity',
                  'Staff Salary',
                  'Water',
                  'Internet',
                  'Cleaning',
                  'Misc'
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(c, style: const TextStyle(fontSize: 11.5)),
                      selected: _expCatFilter == c,
                      onSelected: (_) => setState(() => _expCatFilter = c),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (expenses.isEmpty)
            const EmptyState(
              icon: Icons.account_balance_wallet_outlined,
              title: 'No expenses match',
              subtitle: 'Track groceries, power, maintenance, and vendor bills.',
            )
          else
            for (final e in expenses) ...[
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppTheme.danger.withValues(alpha: 0.14),
                    child: const Icon(Icons.receipt_long, color: AppTheme.danger),
                  ),
                  title: Text('${e.title} • ${fmtMoney(e.amount)}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    '${e.category} • ${shortDate(e.date)} • ${e.vendor.isEmpty ? e.mode : e.vendor}\n'
                    'Paid by: ${e.paidBy}${e.attachmentName.isNotEmpty ? ' • 📎 ${e.attachmentName}' : ''}',
                  ),
                  isThreeLine: true,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Edit Expense',
                        icon: const Icon(Icons.edit_outlined, size: 19),
                        onPressed: () =>
                            showAddExpenseSheet(context, store, existing: e),
                      ),
                      IconButton(
                        tooltip: 'Delete Expense',
                        icon: const Icon(Icons.delete_outline,
                            size: 20, color: AppTheme.danger),
                        onPressed: () async {
                          final ok = await showConfirmDialog(
                            context,
                            title: 'Delete Expense?',
                            message:
                                'Remove "${e.title}" (${fmtMoney(e.amount)})?',
                            destructive: true,
                            confirmLabel: 'Delete',
                          );
                          if (ok) store.deleteExpense(e.id);
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'exp_fab',
        onPressed: () => showAddExpenseSheet(context, store),
        icon: const Icon(Icons.add),
        label: const Text('Add Expense'),
      ),
    );
  }

  Widget _depositsTab(AppStore store) {
    final activeTenants = store.visibleTenants
        .where((t) => t.status == 'active' || t.status == 'notice')
        .toList();
    final totalHeld =
        activeTenants.fold(0.0, (a, b) => a + b.securityDeposit);
    final settlements = store.data.settlements
        .where((s) =>
            store.selectedPropertyId == null ||
            s.propertyId == store.selectedPropertyId)
        .toList();

    return ListView(
      padding: EdgeInsets.fromLTRB(
          14, 10, 14, MediaQuery.paddingOf(context).bottom + 24),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Total Deposits Held',
                          style:
                              TextStyle(fontSize: 12, color: AppTheme.slate)),
                      Text(fmtMoney(totalHeld),
                          style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.secondary)),
                    ],
                  ),
                ),
                Text('${activeTenants.length} active',
                    style: const TextStyle(color: AppTheme.slate)),
              ],
            ),
          ),
        ),
        const SectionHeader(title: 'Held Deposits'),
        for (final t in activeTenants) ...[
          Card(
            child: ListTile(
              dense: true,
              title: Text(t.fullName,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                  '${store.propertyName(t.propertyId)} • ${store.roomLabel(t.roomId)}'),
              trailing: Text(fmtMoney(t.securityDeposit),
                  style: const TextStyle(
                      fontSize: 14.5, fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(height: 6),
        ],
        const SectionHeader(title: 'Completed Move-Out Settlements'),
        if (settlements.isEmpty)
          const Card(
              child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('No settled deposits yet.')))
        else
          for (final s in settlements) ...[
            Card(
              child: ListTile(
                title: Text(store.tenantById(s.tenantId)?.fullName ?? 'Tenant',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                    'Held ${fmtMoney(s.depositHeld)} − Deductions ${fmtMoney(s.totalDeductions)} • ${shortDate(s.settledDate)}'
                    '${s.notes.isNotEmpty ? '\n${s.notes}' : ''}'),
                trailing: Text('Refund\n${fmtMoney(s.refundAmount)}',
                    textAlign: TextAlign.end,
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, color: AppTheme.success)),
              ),
            ),
            const SizedBox(height: 6),
          ],
      ],
    );
  }

  void _showAddDueDialog(BuildContext context, AppStore store) {
    final active = store.visibleTenants
        .where((t) => t.status == 'active' || t.status == 'notice')
        .toList();
    if (active.isEmpty) {
      showSnack(context, 'Add a tenant first', isError: true);
      return;
    }
    String tenantId = active.first.id;
    String category = 'Other';
    final titleCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    final dueCtrl = TextEditingController(text: todayIso());

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Custom Charge / Due'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: tenantId,
                  decoration: const InputDecoration(labelText: 'Tenant'),
                  items: [
                    for (final t in active)
                      DropdownMenuItem(value: t.id, child: Text(t.fullName))
                  ],
                  onChanged: (v) => setS(() => tenantId = v ?? tenantId),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: const [
                    'Rent',
                    'Electricity',
                    'Security Deposit',
                    'Late Fee',
                    'Damage',
                    'Other'
                  ]
                      .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                      .toList(),
                  onChanged: (v) => setS(() => category = v ?? category),
                ),
                const SizedBox(height: 8),
                TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(labelText: 'Description')),
                const SizedBox(height: 8),
                TextField(
                    controller: amtCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Amount (₹)')),
                const SizedBox(height: 8),
                TextField(
                    controller: dueCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Due Date (YYYY-MM-DD)')),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                final amt = double.tryParse(amtCtrl.text) ?? 0;
                if (amt <= 0) return;
                final t = store.tenantById(tenantId)!;
                store.addCustomDue(DueItem(
                  id: newId('due'),
                  propertyId: t.propertyId,
                  tenantId: t.id,
                  monthKey: currentMonthKey(),
                  category: category,
                  title: titleCtrl.text.trim().isEmpty
                      ? category
                      : titleCtrl.text.trim(),
                  amount: amt,
                  dueDate: dueCtrl.text.trim(),
                ));
                Navigator.pop(ctx);
                showSnack(context, 'Due added');
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}

void showCollectPaymentSheet(
  BuildContext context,
  AppStore store, {
  String? preselectedTenantId,
  DueItem? preselectedDue,
}) {
  final active = store.data.tenants
      .where((t) => t.status == 'active' || t.status == 'notice')
      .toList();
  if (active.isEmpty) {
    showSnack(context, 'Add an active tenant first', isError: true);
    return;
  }
  String tenantId = preselectedTenantId ?? active.first.id;
  String? dueId = preselectedDue?.id;
  String mode = 'UPI (Manual)';
  final amtCtrl = TextEditingController(
      text: preselectedDue != null
          ? preselectedDue.balance.toStringAsFixed(0)
          : store.pendingForTenant(tenantId).toStringAsFixed(0));
  final utrCtrl = TextEditingController();
  final byCtrl = TextEditingController(text: 'Owner');
  final paidDateCtrl = TextEditingController(text: todayIso());
  final notesCtrl = TextEditingController();

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final tenantDues = store.data.dues
            .where((d) => d.tenantId == tenantId && d.balance > 0.01)
            .toList();
        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                16, 0, 16, MediaQuery.viewInsetsOf(ctx).bottom + 18),
            child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Record Payment & Issue Receipt',
                    style:
                        TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: tenantId,
                  decoration: const InputDecoration(labelText: 'Tenant'),
                  items: [
                    for (final t in active)
                      DropdownMenuItem(
                        value: t.id,
                        child: Text(
                            '${t.fullName} (${store.roomLabel(t.roomId)})'),
                      )
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setS(() {
                      tenantId = v;
                      dueId = null;
                      amtCtrl.text =
                          store.pendingForTenant(tenantId).toStringAsFixed(0);
                    });
                  },
                ),
                if (tenantDues.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    initialValue:
                        tenantDues.any((d) => d.id == dueId) ? dueId : null,
                    decoration:
                        const InputDecoration(labelText: 'Link to Due (Optional)'),
                    items: [
                      const DropdownMenuItem(
                          value: null, child: Text('General / Advance')),
                      for (final d in tenantDues)
                        DropdownMenuItem(
                          value: d.id,
                          child: Text(
                              '${d.title} (Bal ${fmtMoney(d.balance)})'),
                        ),
                    ],
                    onChanged: (v) {
                      setS(() {
                        dueId = v;
                        final d =
                            tenantDues.where((e) => e.id == v).firstOrNull;
                        if (d != null) {
                          amtCtrl.text = d.balance.toStringAsFixed(0);
                        }
                      });
                    },
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                          controller: amtCtrl,
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'Amount (₹)')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: mode,
                        decoration:
                            const InputDecoration(labelText: 'Payment Mode'),
                        items: const [
                          'UPI (Manual)',
                          'Cash',
                          'Bank/NEFT',
                          'Cheque',
                          'Card'
                        ]
                            .map((e) =>
                                DropdownMenuItem(value: e, child: Text(e)))
                            .toList(),
                        onChanged: (v) => setS(() => mode = v ?? mode),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: paidDateCtrl,
                  readOnly: true,
                  decoration: InputDecoration(
                    labelText: 'Payment Date (YYYY-MM-DD)',
                    suffixIcon: IconButton(
                      tooltip: 'Pick Payment Date',
                      icon: const Icon(Icons.calendar_today, size: 17),
                      onPressed: () async {
                        final initial =
                            DateTime.tryParse(paidDateCtrl.text.trim()) ??
                                DateTime.now();
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: initial,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked == null || !ctx.mounted) return;
                        setS(() => paidDateCtrl.text = formatIsoDate(picked));
                      },
                    ),
                  ),
                  onTap: () async {
                    final initial =
                        DateTime.tryParse(paidDateCtrl.text.trim()) ??
                            DateTime.now();
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: initial,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2035),
                    );
                    if (picked == null || !ctx.mounted) return;
                    setS(() => paidDateCtrl.text = formatIsoDate(picked));
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                          controller: utrCtrl,
                          decoration: const InputDecoration(
                              labelText: 'UTR / Ref No')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                          controller: byCtrl,
                          decoration: const InputDecoration(
                              labelText: 'Collected By')),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(labelText: 'Notes')),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      final amt = double.tryParse(amtCtrl.text) ?? 0;
                      if (amt <= 0) return;
                      final linkedDue = tenantDues
                          .where((e) => e.id == dueId)
                          .firstOrNull;
                      final chosenDate = paidDateCtrl.text.trim().isEmpty
                          ? todayIso()
                          : paidDateCtrl.text.trim();
                      final rec = store.recordPayment(
                        tenantId: tenantId,
                        dueId: dueId,
                        category: linkedDue?.category ?? 'Rent',
                        amount: amt,
                        mode: mode,
                        utrRef: utrCtrl.text.trim(),
                        collectedBy: byCtrl.text.trim().isEmpty
                            ? 'Owner'
                            : byCtrl.text.trim(),
                        paidDate: chosenDate,
                        notes: notesCtrl.text.trim(),
                      );
                      Navigator.pop(ctx);
                      showReceiptDialog(
                          context, rec.receiptNo, store.buildReceiptText(rec));
                    },
                    icon: const Icon(Icons.check),
                    label: const Text('Save & Generate Receipt'),
                  ),
                ),
              ],
            ),
            ),
          ),
        );
      },
    ),
  );
}

void showElectricityDialog(BuildContext context, AppStore store) {
  final rooms = store.visibleRooms;
  if (rooms.isEmpty) {
    showSnack(context, 'Add a room first', isError: true);
    return;
  }
  String roomId = rooms.first.id;
  final prop = store.propertyById(rooms.first.propertyId);
  final lastFirst =
      store.data.readings.where((e) => e.roomId == roomId).firstOrNull;
  final openCtrl = TextEditingController(
      text: lastFirst != null ? lastFirst.closingReading.toStringAsFixed(0) : '0');
  final closeCtrl = TextEditingController(
      text: lastFirst != null ? lastFirst.closingReading.toStringAsFixed(0) : '0');
  final rateCtrl =
      TextEditingController(text: '${prop?.electricityRate ?? 9.0}');
  final flatCtrl = TextEditingController(text: '');
  final dateCtrl = TextEditingController(text: todayIso());
  bool isFlat = false;
  bool logAsExpense = false;
  bool autoBill = true;

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final o = double.tryParse(openCtrl.text) ?? 0;
        final c = double.tryParse(closeCtrl.text) ?? 0;
        final r = double.tryParse(rateCtrl.text) ?? 0;
        final flat = double.tryParse(flatCtrl.text) ?? 0;
        final units = (c - o).clamp(0, 1e9);
        final totalBill = isFlat ? flat : units * r;
        return AlertDialog(
          title: const Text('Log Electricity Bill'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: roomId,
                  decoration: const InputDecoration(labelText: 'Room'),
                  items: [
                    for (final rm in rooms)
                      DropdownMenuItem(
                        value: rm.id,
                        child: Text(
                            '${store.propertyName(rm.propertyId)} • Rm ${rm.roomNumber}'),
                      )
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    final rm = store.roomById(v)!;
                    final last = store.data.readings
                        .where((e) => e.roomId == v)
                        .firstOrNull;
                    setS(() {
                      roomId = v;
                      if (last != null) {
                        openCtrl.text = last.closingReading.toStringAsFixed(0);
                      }
                      rateCtrl.text =
                          '${store.propertyById(rm.propertyId)?.electricityRate ?? 9.0}';
                    });
                  },
                ),
                const SizedBox(height: 10),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Sub-Meter')),
                    ButtonSegment(value: true, label: Text('Flat Amount')),
                  ],
                  selected: {isFlat},
                  onSelectionChanged: (sel) => setS(() => isFlat = sel.first),
                ),
                const SizedBox(height: 10),
                if (isFlat)
                  TextField(
                    controller: flatCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setS(() {}),
                    decoration: const InputDecoration(
                        labelText: 'Flat Electricity Amount (₹)'),
                  )
                else ...[
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: openCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setS(() {}),
                          decoration:
                              const InputDecoration(labelText: 'Previous'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: closeCtrl,
                          keyboardType: TextInputType.number,
                          onChanged: (_) => setS(() {}),
                          decoration:
                              const InputDecoration(labelText: 'Current'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: rateCtrl,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setS(() {}),
                    decoration:
                        const InputDecoration(labelText: 'Rate per Unit (₹)'),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: dateCtrl,
                  readOnly: true,
                  decoration: InputDecoration(
                    labelText: 'Reading Date (YYYY-MM-DD)',
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.calendar_today, size: 17),
                      onPressed: () async {
                        final initial =
                            DateTime.tryParse(dateCtrl.text.trim()) ??
                                DateTime.now();
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: initial,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked == null || !ctx.mounted) return;
                        setS(() => dateCtrl.text = formatIsoDate(picked));
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  isFlat
                      ? 'Total: ${fmtMoney(totalBill)}'
                      : '${units.toStringAsFixed(1)} units × ₹$r = ${fmtMoney(totalBill)}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, color: AppTheme.primary),
                ),
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Bill Tenant')),
                    ButtonSegment(value: true, label: Text('Expense')),
                  ],
                  selected: {logAsExpense},
                  onSelectionChanged: (sel) =>
                      setS(() => logAsExpense = sel.first),
                ),
                if (!logAsExpense)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: autoBill,
                    onChanged: (v) => setS(() => autoBill = v),
                    title: const Text('Split & bill occupants now',
                        style: TextStyle(fontSize: 13)),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (isFlat && flat <= 0) return;
                final rm = store.roomById(roomId)!;
                final chosenDate = dateCtrl.text.trim().isEmpty
                    ? todayIso()
                    : dateCtrl.text.trim();
                final cnt = store.addElectricityReading(
                  propertyId: rm.propertyId,
                  roomId: rm.id,
                  monthKey: chosenDate.length >= 7
                      ? chosenDate.substring(0, 7)
                      : currentMonthKey(),
                  opening: isFlat ? 0 : o,
                  closing: isFlat ? 0 : c,
                  rate: isFlat ? 0 : r,
                  flatAmount: isFlat ? flat : null,
                  logAsPropertyExpense: logAsExpense,
                  autoBillOccupants: !logAsExpense && autoBill,
                  readingDate: chosenDate,
                );
                Navigator.pop(ctx);
                showSnack(
                  context,
                  logAsExpense
                      ? 'Electricity logged as landlord expense'
                      : (autoBill
                          ? 'Saved & billed to $cnt occupant(s)'
                          : 'Reading saved'),
                );
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    ),
  );
}

void showAddExpenseSheet(BuildContext context, AppStore store,
    {ExpenseRecord? existing}) {
  if (store.data.properties.isEmpty) {
    showSnack(context, 'Add a property first', isError: true);
    return;
  }
  String propId = existing?.propertyId ??
      store.selectedPropertyId ??
      store.data.properties.first.id;
  String category = existing?.category ?? 'Maintenance';
  String mode = existing?.mode ?? 'UPI (Manual)';
  final titleCtrl = TextEditingController(text: existing?.title ?? '');
  final amtCtrl = TextEditingController(
      text: existing != null ? existing.amount.toStringAsFixed(0) : '');
  final vendorCtrl = TextEditingController(text: existing?.vendor ?? '');
  final paidByCtrl = TextEditingController(text: existing?.paidBy ?? 'Owner');
  final dateCtrl = TextEditingController(text: existing?.date ?? todayIso());
  String attachPath = existing?.attachmentPath ?? '';
  String attachName = existing?.attachmentName ?? '';

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              16, 0, 16, MediaQuery.viewInsetsOf(ctx).bottom + 18),
          child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(existing == null ? 'Add Expense' : 'Edit Expense',
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: store.data.properties.any((p) => p.id == propId)
                    ? propId
                    : store.data.properties.first.id,
                decoration: const InputDecoration(labelText: 'Property'),
                items: [
                  for (final p in store.data.properties)
                    DropdownMenuItem(value: p.id, child: Text(p.name))
                ],
                onChanged: (v) => setS(() => propId = v ?? propId),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: category,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: const [
                        'Electricity',
                        'Water',
                        'Staff Salary',
                        'Maintenance',
                        'Internet',
                        'Lease',
                        'Cleaning',
                        'Misc'
                      ]
                          .map((e) =>
                              DropdownMenuItem(value: e, child: Text(e)))
                          .toList(),
                      onChanged: (v) => setS(() => category = v ?? category),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                        controller: amtCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Amount (₹)')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(labelText: 'Title')),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                        controller: vendorCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Vendor')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                        controller: paidByCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Paid By')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                        controller: dateCtrl,
                        decoration: const InputDecoration(labelText: 'Date')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: mode,
                      decoration: const InputDecoration(labelText: 'Mode'),
                      items: const ['UPI (Manual)', 'Cash', 'Bank/NEFT', 'Card']
                          .map((e) =>
                              DropdownMenuItem(value: e, child: Text(e)))
                          .toList(),
                      onChanged: (v) => setS(() => mode = v ?? mode),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await LocalIo.pickAttachment('bill');
                  if (picked != null) {
                    setS(() {
                      attachPath = picked.path;
                      attachName = picked.name;
                    });
                  }
                },
                icon: const Icon(Icons.camera_alt_outlined),
                label: Text(
                    attachName.isEmpty ? 'Attach Bill Photo (Local)' : attachName),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    final amt = double.tryParse(amtCtrl.text) ?? 0;
                    if (amt <= 0 || titleCtrl.text.trim().isEmpty) return;
                    final rec = ExpenseRecord(
                      id: existing?.id ?? newId('exp'),
                      propertyId: propId,
                      category: category,
                      title: titleCtrl.text.trim(),
                      amount: amt,
                      vendor: vendorCtrl.text.trim(),
                      paidBy: paidByCtrl.text.trim(),
                      mode: mode,
                      date: dateCtrl.text.trim(),
                      attachmentPath: attachPath,
                      attachmentName: attachName,
                      notes: existing?.notes ?? '',
                    );
                    if (existing == null) {
                      store.addExpense(rec);
                    } else {
                      store.updateExpense(rec);
                    }
                    Navigator.pop(ctx);
                    showSnack(context,
                        existing == null ? 'Expense saved' : 'Expense updated');
                  },
                  child: const Text('Save Expense'),
                ),
              ),
            ],
          ),
          ),
        ),
      ),
    ),
  );
}

void showReceiptDialog(BuildContext context, String receiptNo, String text) {
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Receipt $receiptNo'),
      content: SingleChildScrollView(
        child: SelectableText(
          text,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: text));
            showSnack(context, 'Receipt copied');
          },
          child: const Text('Copy'),
        ),
        FilledButton.icon(
          onPressed: () async {
            await LocalIo.printDocument(
              title: 'Receipt $receiptNo',
              body: text,
            );
          },
          icon: const Icon(Icons.print, size: 17),
          label: const Text('Print PDF'),
        ),
      ],
    ),
  );
}
