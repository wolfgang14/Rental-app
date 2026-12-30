import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/app_store.dart';
import '../widgets/common.dart';

class ComplaintsScreen extends StatefulWidget {
  final AppStore store;
  const ComplaintsScreen({super.key, required this.store});

  @override
  State<ComplaintsScreen> createState() => _ComplaintsScreenState();
}

class _ComplaintsScreenState extends State<ComplaintsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  String _statusFilter = 'all';
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _tabs.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final store = widget.store;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Complaints & Maintenance'),
            bottom: TabBar(
              controller: _tabs,
              tabs: const [
                Tab(text: 'Tickets'),
                Tab(text: 'Issue Analytics'),
              ],
            ),
          ),
          body: TabBarView(
            controller: _tabs,
            children: [
              _ticketsTab(store),
              _analyticsTab(store),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => showAddComplaintDialog(context, store),
            icon: const Icon(Icons.add),
            label: const Text('Log Issue'),
          ),
        );
      },
    );
  }

  Widget _ticketsTab(AppStore store) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final list = store.visibleComplaints.where((c) {
      if (_statusFilter != 'all' && c.status != _statusFilter) return false;
      if (q.isNotEmpty) {
        final hay =
            '${c.title} ${c.description} ${c.category} ${store.roomLabel(c.roomId)}'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
    return Column(
      children: [
        Container(
          color: Theme.of(context).colorScheme.surface,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Column(
            children: [
              TextField(
                controller: _searchCtrl,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search tickets by title, category, or room...',
                  prefixIcon: const Icon(Icons.search, size: 19),
                  suffixIcon: q.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _searchCtrl.clear();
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
                    for (final s in [
                      ('all', 'All'),
                      ('open', 'Open'),
                      ('in_progress', 'In Progress'),
                      ('resolved', 'Resolved'),
                      ('closed', 'Closed'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(s.$2,
                              style: const TextStyle(fontSize: 12)),
                          selected: _statusFilter == s.$1,
                          onSelected: (_) =>
                              setState(() => _statusFilter = s.$1),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const EmptyState(
                  icon: Icons.build_circle_outlined,
                  title: 'No matching complaints',
                  subtitle:
                      'Track maintenance tickets with activity logs & costs.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 88),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final c = list[i];
                    return Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _showTicketSheet(context, store, c),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(c.title,
                                        style: const TextStyle(
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w700)),
                                  ),
                                  StatusBadge(
                                    label: c.status
                                        .replaceAll('_', ' ')
                                        .toUpperCase(),
                                    color: statusColor(c.status),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${store.propertyName(c.propertyId)} • ${store.roomLabel(c.roomId)} • ${c.category}'
                                '${c.cost > 0 ? ' • Cost ${fmtMoney(c.cost)}' : ''}',
                                style: const TextStyle(
                                    fontSize: 12, color: AppTheme.slate),
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 6,
                                children: [
                                  StatusBadge(
                                    label: 'Priority: ${c.priority}',
                                    color: statusColor(c.priority),
                                  ),
                                  if (c.assignedStaffId != null)
                                    StatusBadge(
                                      label: store
                                              .staffById(c.assignedStaffId)
                                              ?.name ??
                                          '',
                                      color: AppTheme.primary,
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _analyticsTab(AppStore store) {
    final all = store.visibleComplaints;
    final open = all.where((c) => c.status == 'open').length;
    final inProg = all.where((c) => c.status == 'in_progress').length;
    final resolved = all
        .where((c) => c.status == 'resolved' || c.status == 'closed')
        .length;
    final totalCost = all.fold(0.0, (a, b) => a + b.cost);

    final byCat = <String, int>{};
    for (final c in all) {
      byCat[c.category] = (byCat[c.category] ?? 0) + 1;
    }

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.5,
          children: [
            KpiCard(
              label: 'Open Backlog',
              value: '$open',
              icon: Icons.error_outline,
              color: AppTheme.danger,
            ),
            KpiCard(
              label: 'In Progress',
              value: '$inProg',
              icon: Icons.pending_outlined,
              color: AppTheme.warning,
            ),
            KpiCard(
              label: 'Resolved',
              value: '$resolved',
              icon: Icons.check_circle_outline,
              color: AppTheme.success,
            ),
            KpiCard(
              label: 'Repair Cost',
              value: fmtMoney(totalCost),
              icon: Icons.currency_rupee,
              color: AppTheme.primary,
            ),
          ],
        ),
        const SectionHeader(title: 'Tickets by Category'),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: byCat.isEmpty
                ? const Text('No data yet.')
                : Column(
                    children: [
                      for (final e in byCat.entries)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              SizedBox(
                                  width: 100,
                                  child: Text(e.key,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600))),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(5),
                                  child: LinearProgressIndicator(
                                    value: e.value /
                                        (all.isEmpty ? 1 : all.length),
                                    minHeight: 8,
                                    backgroundColor: Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHighest,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text('${e.value}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800)),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }

  void _showTicketSheet(BuildContext context, AppStore store, Complaint c) {
    String status = c.status;
    String? staffId = c.assignedStaffId;
    final costCtrl = TextEditingController(
        text: c.cost > 0 ? c.cost.toStringAsFixed(0) : '');
    bool logExp = false;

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
                Text(c.title,
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800)),
                if (c.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(c.description,
                      style: const TextStyle(color: AppTheme.slate)),
                ],
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: const [
                    DropdownMenuItem(value: 'open', child: Text('Open')),
                    DropdownMenuItem(
                        value: 'in_progress', child: Text('In Progress')),
                    DropdownMenuItem(
                        value: 'resolved', child: Text('Resolved')),
                    DropdownMenuItem(value: 'closed', child: Text('Closed')),
                  ],
                  onChanged: (v) => setS(() => status = v ?? status),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String?>(
                  initialValue: staffId,
                  decoration:
                      const InputDecoration(labelText: 'Assign to Staff'),
                  items: [
                    const DropdownMenuItem(
                        value: null, child: Text('Unassigned')),
                    for (final s in store.data.staff)
                      DropdownMenuItem(
                          value: s.id, child: Text('${s.name} (${s.role})'))
                  ],
                  onChanged: (v) => setS(() => staffId = v),
                ),
                const SizedBox(height: 8),
                TextField(
                    controller: costCtrl,
                    keyboardType: TextInputType.number,
                    decoration:
                        const InputDecoration(labelText: 'Resolution Cost (₹)')),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: logExp,
                  onChanged: (v) => setS(() => logExp = v ?? false),
                  title: const Text('Also add repair cost to Expenses',
                      style: TextStyle(fontSize: 13)),
                ),
                const SectionHeader(title: 'Activity Log'),
                for (final log in c.activityLog)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text('• $log',
                        style: const TextStyle(
                            fontSize: 12, color: AppTheme.slate)),
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.danger),
                      onPressed: () async {
                        final ok = await showConfirmDialog(
                          ctx,
                          title: 'Delete Ticket?',
                          message: 'Remove "${c.title}"?',
                          confirmLabel: 'Delete',
                          destructive: true,
                        );
                        if (ok) {
                          store.deleteComplaint(c.id);
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            showSnack(context, 'Ticket deleted');
                          }
                        }
                      },
                      icon: const Icon(Icons.delete_outline, size: 17),
                      label: const Text('Delete'),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: () {
                          store.updateComplaintStatus(
                            c.id,
                            status,
                            assignedStaffId: staffId,
                            cost: double.tryParse(costCtrl.text),
                            logAsExpense: logExp,
                          );
                          Navigator.pop(ctx);
                          showSnack(context, 'Ticket updated');
                        },
                        child: const Text('Update Ticket'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            ),
          ),
        ),
      ),
    );
  }
}

void showAddComplaintDialog(
  BuildContext context,
  AppStore store, {
  String? preselectedTenantId,
}) {
  if (store.data.properties.isEmpty) {
    showSnack(context, 'Add a property first', isError: true);
    return;
  }
  final t = store.tenantById(preselectedTenantId);
  String propId =
      t?.propertyId ?? store.selectedPropertyId ?? store.data.properties.first.id;
  String? roomId = t?.roomId;
  String category = 'Plumbing';
  String priority = 'medium';
  final titleCtrl = TextEditingController();
  final descCtrl = TextEditingController();

  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final rooms =
            store.data.rooms.where((r) => r.propertyId == propId).toList();
        return AlertDialog(
          title: const Text('Log Complaint / Issue'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: titleCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Issue Title')),
                const SizedBox(height: 8),
                TextField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration:
                        const InputDecoration(labelText: 'Description')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: category,
                        decoration:
                            const InputDecoration(labelText: 'Category'),
                        items: const [
                          'Electrical',
                          'Plumbing',
                          'Wi-Fi',
                          'Cleaning',
                          'Food',
                          'Furniture',
                          'Security',
                          'Other'
                        ]
                            .map((e) =>
                                DropdownMenuItem(value: e, child: Text(e)))
                            .toList(),
                        onChanged: (v) => setS(() => category = v ?? category),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: priority,
                        decoration:
                            const InputDecoration(labelText: 'Priority'),
                        items: const ['low', 'medium', 'high', 'urgent']
                            .map((e) =>
                                DropdownMenuItem(value: e, child: Text(e)))
                            .toList(),
                        onChanged: (v) => setS(() => priority = v ?? priority),
                      ),
                    ),
                  ],
                ),
                if (rooms.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    initialValue: rooms.any((r) => r.id == roomId)
                        ? roomId
                        : rooms.first.id,
                    decoration: const InputDecoration(labelText: 'Room'),
                    items: [
                      for (final r in rooms)
                        DropdownMenuItem(
                            value: r.id, child: Text('Rm ${r.roomNumber}'))
                    ],
                    onChanged: (v) => setS(() => roomId = v),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty) return;
                store.addComplaint(Complaint(
                  id: newId('cmp'),
                  propertyId: propId,
                  roomId: roomId,
                  tenantId: preselectedTenantId,
                  title: titleCtrl.text.trim(),
                  description: descCtrl.text.trim(),
                  category: category,
                  priority: priority,
                  createdAt: nowTimestamp(),
                ));
                Navigator.pop(ctx);
                showSnack(context, 'Complaint ticket logged');
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    ),
  );
}
