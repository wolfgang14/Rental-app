import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/app_store.dart';
import '../widgets/common.dart';

class StaffScreen extends StatefulWidget {
  final AppStore store;
  const StaffScreen({super.key, required this.store});

  @override
  State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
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
            title: const Text('Staff, Salaries & Tasks'),
            bottom: TabBar(
              controller: _tabs,
              tabs: const [
                Tab(text: 'Team'),
                Tab(text: 'Salaries'),
                Tab(text: 'Checklists'),
              ],
            ),
          ),
          body: TabBarView(
            controller: _tabs,
            children: [
              _teamTab(store),
              _salariesTab(store),
              _tasksTab(store),
            ],
          ),
        );
      },
    );
  }

  Widget _teamTab(AppStore store) {
    final today = todayIso();
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: store.data.staff.isEmpty
          ? const EmptyState(
              icon: Icons.badge_outlined,
              title: 'No staff added',
              subtitle: 'Manage wardens, caretakers, cooks, and permissions.',
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 88),
              itemCount: store.data.staff.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (ctx, i) {
                final s = store.data.staff[i];
                final att = store.staffAttendanceFor(s.id, today);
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
                                  Text('${s.name} • ${s.role}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14.5)),
                                  Text(
                                      '${s.phone} • ${fmtMoney(s.monthlySalary)}/mo',
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: AppTheme.slate)),
                                ],
                              ),
                            ),
                            SegmentedButton<String>(
                              segments: const [
                                ButtonSegment(value: 'present', label: Text('P')),
                                ButtonSegment(value: 'absent', label: Text('A')),
                                ButtonSegment(value: 'leave', label: Text('L')),
                              ],
                              selected: {att},
                              showSelectedIcon: false,
                              onSelectionChanged: (sel) => store
                                  .setStaffAttendance(s.id, today, sel.first),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final p in s.permissions)
                              StatusBadge(label: p, color: AppTheme.primary),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'staff_fab',
        onPressed: () => _showAddStaffDialog(context, store),
        icon: const Icon(Icons.add),
        label: const Text('Add Staff'),
      ),
    );
  }

  Widget _salariesTab(AppStore store) {
    final mk = currentMonthKey();
    final salaries = store.data.staffSalaries;
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        FilledButton.tonalIcon(
          onPressed: () {
            store.generateStaffSalaries(mk);
            showSnack(context, 'Generated salary sheet for ${monthLabel(mk)}');
          },
          icon: const Icon(Icons.autorenew),
          label: Text('Generate ${monthLabel(mk)} Salaries'),
        ),
        const SizedBox(height: 10),
        if (salaries.isEmpty)
          const EmptyState(
            icon: Icons.payments_outlined,
            title: 'No salary records',
            subtitle: 'Generate the monthly salary sheet above.',
          )
        else
          for (final r in salaries) ...[
            Card(
              child: ListTile(
                title: Text(
                  '${store.staffById(r.staffId)?.name ?? 'Staff'} — ${monthLabel(r.monthKey)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  'Base ${fmtMoney(r.baseSalary)} − Adv ${fmtMoney(r.advance)} − Ded ${fmtMoney(r.deduction)} = Net ${fmtMoney(r.netPayable)}',
                ),
                trailing: r.paid
                    ? const StatusBadge(label: 'PAID', color: AppTheme.success)
                    : FilledButton.tonal(
                        onPressed: () {
                          r.paid = true;
                          r.paidDate = todayIso();
                          store.updateSalary(r, markPaidLogExpense: true);
                          showSnack(
                              context, 'Salary marked paid & added to Expenses');
                        },
                        child: const Text('Pay'),
                      ),
              ),
            ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  Widget _tasksTab(AppStore store) {
    final tasks = store.visibleTasks;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: tasks.isEmpty
          ? const EmptyState(
              icon: Icons.checklist_outlined,
              title: 'No checklists yet',
              subtitle: 'Assign routine daily or weekly tasks to staff.',
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 88),
              itemCount: tasks.length,
              separatorBuilder: (_, _) => const SizedBox(height: 6),
              itemBuilder: (ctx, i) {
                final t = tasks[i];
                return Card(
                  child: CheckboxListTile(
                    value: t.done,
                    onChanged: (_) => store.toggleTask(t.id),
                    title: Text(
                      t.title,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        decoration: t.done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    subtitle: Text(
                      '${t.frequency} • ${store.staffById(t.assignedStaffId)?.name ?? 'Unassigned'}'
                      '${t.doneAt != null ? ' • Done ${t.doneAt}' : ''}',
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'task_fab',
        onPressed: () => _showAddTaskDialog(context, store),
        icon: const Icon(Icons.add_task),
        label: const Text('Add Task'),
      ),
    );
  }

  void _showAddStaffDialog(BuildContext context, AppStore store) {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final salCtrl = TextEditingController(text: '14000');
    String role = 'Caretaker';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Staff Member'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Name')),
              const SizedBox(height: 8),
              TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: role,
                decoration: const InputDecoration(labelText: 'Role'),
                items: const [
                  'Manager',
                  'Warden',
                  'Caretaker',
                  'Cook',
                  'Cleaner',
                  'Guard'
                ]
                    .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                    .toList(),
                onChanged: (v) => role = v ?? role,
              ),
              const SizedBox(height: 8),
              TextField(
                  controller: salCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Monthly Salary (₹)')),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (nameCtrl.text.trim().isEmpty) return;
              store.saveStaff(StaffMember(
                id: newId('st'),
                name: nameCtrl.text.trim(),
                phone: phoneCtrl.text.trim(),
                role: role,
                monthlySalary: double.tryParse(salCtrl.text) ?? 12000,
                assignedPropertyIds: store.selectedPropertyId != null
                    ? [store.selectedPropertyId!]
                    : store.data.properties.map((p) => p.id).toList(),
              ));
              Navigator.pop(ctx);
              showSnack(context, 'Staff member added');
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showAddTaskDialog(BuildContext context, AppStore store) {
    if (store.data.properties.isEmpty) return;
    final titleCtrl = TextEditingController();
    String freq = 'Daily';
    String? staffId = store.data.staff.firstOrNull?.id;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Staff Checklist Task'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Task')),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: freq,
              decoration: const InputDecoration(labelText: 'Frequency'),
              items: const ['Daily', 'Weekly', 'One-time']
                  .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                  .toList(),
              onChanged: (v) => freq = v ?? freq,
            ),
            if (store.data.staff.isNotEmpty) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                initialValue: staffId,
                decoration: const InputDecoration(labelText: 'Assign To'),
                items: [
                  for (final s in store.data.staff)
                    DropdownMenuItem(value: s.id, child: Text(s.name))
                ],
                onChanged: (v) => staffId = v,
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (titleCtrl.text.trim().isEmpty) return;
              store.addTask(StaffTask(
                id: newId('tsk'),
                propertyId:
                    store.selectedPropertyId ?? store.data.properties.first.id,
                title: titleCtrl.text.trim(),
                assignedStaffId: staffId,
                frequency: freq,
                dueDate: todayIso(),
              ));
              Navigator.pop(ctx);
              showSnack(context, 'Task added');
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }
}
