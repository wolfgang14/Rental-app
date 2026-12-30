import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/app_store.dart';
import '../widgets/common.dart';

class OperationsScreen extends StatefulWidget {
  final AppStore store;
  final int initialTab;
  const OperationsScreen({super.key, required this.store, this.initialTab = 0});

  @override
  State<OperationsScreen> createState() => _OperationsScreenState();
}

class _OperationsScreenState extends State<OperationsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs =
      TabController(length: 5, vsync: this, initialIndex: widget.initialTab);
  final String _attDate = todayIso();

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
            title: const Text('Daily Operations'),
            bottom: TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: const [
                Tab(text: 'Food Menu'),
                Tab(text: 'Gate / Curfew'),
                Tab(text: 'Attendance'),
                Tab(text: 'Notices'),
                Tab(text: 'Vehicles'),
              ],
            ),
          ),
          body: TabBarView(
            controller: _tabs,
            children: [
              _foodMenuTab(store),
              _gateLogTab(store),
              _attendanceTab(store),
              _noticesTab(store),
              _vehiclesTab(store),
            ],
          ),
        );
      },
    );
  }

  Widget _foodMenuTab(AppStore store) {
    if (store.data.properties.isEmpty) {
      return const EmptyState(
        icon: Icons.restaurant_menu,
        title: 'No property yet',
        subtitle: 'Add a property to configure its weekly food menu.',
      );
    }
    final propId = store.selectedPropertyId ?? store.data.properties.first.id;
    final active = store.data.tenants
        .where((t) =>
            t.propertyId == propId &&
            (t.status == 'active' || t.status == 'notice') &&
            t.foodIncluded)
        .toList();
    final veg =
        active.where((t) => t.foodPref == 'Veg' || t.foodPref == 'Jain').length;
    final nonVeg = active.where((t) => t.foodPref == 'Non-Veg').length;
    final egg = active.where((t) => t.foodPref == 'Eggetarian').length;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _mealCount('Veg / Jain', veg, AppTheme.success),
                _mealCount('Non-Veg', nonVeg, AppTheme.danger),
                _mealCount('Eggetarian', egg, AppTheme.warning),
                _mealCount('Total Meals', active.length, AppTheme.primary),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        for (var d = 1; d <= 7; d++) ...[
          _menuDayCard(context, store, propId, d),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _mealCount(String label, int n, Color c) => Column(
        children: [
          Text('$n',
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w800, color: c)),
          Text(label,
              style: const TextStyle(fontSize: 11, color: AppTheme.slate)),
        ],
      );

  Widget _menuDayCard(
      BuildContext context, AppStore store, String propId, int dow) {
    final m = store.data.menuDays
            .where((e) => e.propertyId == propId && e.dayOfWeek == dow)
            .firstOrNull ??
        MenuDay(id: newId('menu'), propertyId: propId, dayOfWeek: dow);
    final isToday = DateTime.now().weekday == dow;

    return Card(
      child: ListTile(
        title: Row(
          children: [
            Text(dayName(dow),
                style: const TextStyle(fontWeight: FontWeight.w800)),
            if (isToday) ...[
              const SizedBox(width: 8),
              const StatusBadge(label: 'TODAY', color: AppTheme.secondary),
            ],
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            'B: ${m.breakfast.isEmpty ? '—' : m.breakfast}\n'
            'L: ${m.lunch.isEmpty ? '—' : m.lunch}\n'
            'S: ${m.snacks.isEmpty ? '—' : m.snacks}\n'
            'D: ${m.dinner.isEmpty ? '—' : m.dinner}',
            style: const TextStyle(fontSize: 12),
          ),
        ),
        isThreeLine: true,
        trailing: IconButton(
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => _editMenuDay(context, store, m),
        ),
      ),
    );
  }

  void _editMenuDay(BuildContext context, AppStore store, MenuDay m) {
    final bCtrl = TextEditingController(text: m.breakfast);
    final lCtrl = TextEditingController(text: m.lunch);
    final sCtrl = TextEditingController(text: m.snacks);
    final dCtrl = TextEditingController(text: m.dinner);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Edit ${dayName(m.dayOfWeek)} Menu'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: bCtrl,
                  decoration: const InputDecoration(labelText: 'Breakfast')),
              const SizedBox(height: 8),
              TextField(
                  controller: lCtrl,
                  decoration: const InputDecoration(labelText: 'Lunch')),
              const SizedBox(height: 8),
              TextField(
                  controller: sCtrl,
                  decoration: const InputDecoration(labelText: 'Snacks')),
              const SizedBox(height: 8),
              TextField(
                  controller: dCtrl,
                  decoration: const InputDecoration(labelText: 'Dinner')),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              m.breakfast = bCtrl.text.trim();
              m.lunch = lCtrl.text.trim();
              m.snacks = sCtrl.text.trim();
              m.dinner = dCtrl.text.trim();
              store.saveMenuDay(m);
              Navigator.pop(ctx);
              showSnack(context, 'Menu updated');
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Widget _gateLogTab(AppStore store) {
    final logs = store.visibleGateLogs;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: logs.isEmpty
          ? const EmptyState(
              icon: Icons.door_front_door_outlined,
              title: 'No gate logs yet',
              subtitle:
                  'Digital replacement for paper entry/exit, visitor & delivery registers.',
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 88),
              itemCount: logs.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (ctx, i) {
                final g = logs[i];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            StatusBadge(
                              label: g.direction.toUpperCase(),
                              color: g.direction == 'in'
                                  ? AppTheme.success
                                  : AppTheme.warning,
                            ),
                            const SizedBox(width: 6),
                            StatusBadge(
                                label: g.entryType, color: AppTheme.primary),
                            if (g.lateFlag) ...[
                              const SizedBox(width: 6),
                              const StatusBadge(
                                  label: 'LATE', color: AppTheme.danger),
                            ],
                            const Spacer(),
                            Text(g.timestamp.split(' ').last,
                                style: const TextStyle(
                                    fontSize: 12, color: AppTheme.slate)),
                            IconButton(
                              tooltip: 'Delete Log',
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              icon: const Icon(Icons.delete_outline,
                                  size: 17, color: AppTheme.slate),
                              onPressed: () async {
                                final ok = await showConfirmDialog(
                                  context,
                                  title: 'Delete Gate Log?',
                                  message:
                                      'Remove log for "${g.personName}"?',
                                  confirmLabel: 'Delete',
                                  destructive: true,
                                );
                                if (ok) store.deleteGateLog(g.id);
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${g.personName}${g.roomNumber.isNotEmpty ? ' • Rm ${g.roomNumber}' : ''}',
                          style: const TextStyle(
                              fontSize: 14.5, fontWeight: FontWeight.w700),
                        ),
                        if (g.purpose.isNotEmpty)
                          Text(g.purpose,
                              style: const TextStyle(
                                  fontSize: 12, color: AppTheme.slate)),
                        if (g.lateFlag && g.approvalStatus == 'pending') ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              OutlinedButton(
                                onPressed: () => store.approveGateLog(
                                    g.id, 'rejected', 'Warden'),
                                child: const Text('Reject'),
                              ),
                              const SizedBox(width: 8),
                              FilledButton(
                                onPressed: () => store.approveGateLog(
                                    g.id, 'approved', 'Warden'),
                                child: const Text('Approve Late Entry'),
                              ),
                            ],
                          ),
                        ] else if (g.approvalStatus != 'none') ...[
                          const SizedBox(height: 4),
                          Text(
                            'Approval: ${g.approvalStatus} (${g.approvedBy})',
                            style: const TextStyle(
                                fontSize: 11.5, color: AppTheme.slate),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'gate_fab',
        onPressed: () => _showAddGateLogDialog(context, store),
        icon: const Icon(Icons.add),
        label: const Text('Log Entry/Exit'),
      ),
    );
  }

  void _showAddGateLogDialog(BuildContext context, AppStore store) {
    if (store.data.properties.isEmpty) return;
    String propId = store.selectedPropertyId ?? store.data.properties.first.id;
    String type = 'tenant';
    String dir = 'in';
    bool late = false;
    final nameCtrl = TextEditingController();
    final roomCtrl = TextEditingController();
    final purposeCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Log Gate Movement'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: type,
                        decoration: const InputDecoration(labelText: 'Type'),
                        items: const ['tenant', 'visitor', 'delivery']
                            .map((e) =>
                                DropdownMenuItem(value: e, child: Text(e)))
                            .toList(),
                        onChanged: (v) => setS(() => type = v ?? type),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: dir,
                        decoration:
                            const InputDecoration(labelText: 'Direction'),
                        items: const ['in', 'out']
                            .map((e) => DropdownMenuItem(
                                value: e, child: Text(e.toUpperCase())))
                            .toList(),
                        onChanged: (v) => setS(() => dir = v ?? dir),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                    controller: nameCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Person Name')),
                const SizedBox(height: 8),
                TextField(
                    controller: roomCtrl,
                    decoration: const InputDecoration(labelText: 'Room No')),
                const SizedBox(height: 8),
                TextField(
                    controller: purposeCtrl,
                    decoration: const InputDecoration(labelText: 'Purpose')),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: late,
                  onChanged: (v) => setS(() => late = v ?? false),
                  title: const Text('Flag as after-curfew / late'),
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
                if (nameCtrl.text.trim().isEmpty) return;
                store.addGateLog(GateLog(
                  id: newId('gt'),
                  propertyId: propId,
                  entryType: type,
                  personName: nameCtrl.text.trim(),
                  roomNumber: roomCtrl.text.trim(),
                  direction: dir,
                  timestamp: nowTimestamp(),
                  purpose: purposeCtrl.text.trim(),
                  lateFlag: late,
                  approvalStatus: late ? 'pending' : 'none',
                ));
                Navigator.pop(ctx);
                showSnack(context, 'Gate log recorded');
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _attendanceTab(AppStore store) {
    final active = store.visibleTenants
        .where((t) => t.status == 'active' || t.status == 'notice')
        .toList();
    if (active.isEmpty) {
      return const EmptyState(
        icon: Icons.fact_check_outlined,
        title: 'No active tenants',
        subtitle: 'Add tenants to mark daily roll-call attendance.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(14),
      itemCount: active.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        if (i == 0) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Daily Attendance — ${shortDate(_attDate)}',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          );
        }
        final t = active[i - 1];
        final st = store.tenantAttendanceFor(t.id, _attDate);
        return Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.fullName,
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(store.bedFullLabel(t.roomId, t.bedId),
                          style: const TextStyle(
                              fontSize: 12, color: AppTheme.slate)),
                    ],
                  ),
                ),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'present', label: Text('P')),
                    ButtonSegment(value: 'absent', label: Text('A')),
                    ButtonSegment(value: 'leave', label: Text('L')),
                  ],
                  selected: {st},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => store.setTenantAttendance(
                      t.propertyId, t.id, _attDate, s.first),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _noticesTab(AppStore store) {
    final notices = store.visibleNotices;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: notices.isEmpty
          ? const EmptyState(
              icon: Icons.campaign_outlined,
              title: 'No notices posted',
              subtitle: 'Share house rules or maintenance alerts locally.',
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 88),
              itemCount: notices.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (ctx, i) {
                final n = notices[i];
                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: n.priority == 'important'
                          ? const Color(0xFFFEF3C7)
                          : const Color(0xFFE0E7FF),
                      child: Icon(Icons.campaign_outlined,
                          color: n.priority == 'important'
                              ? AppTheme.warning
                              : AppTheme.primary),
                    ),
                    title: Text(n.title,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${n.body}\n${shortDate(n.createdAt)}'),
                    isThreeLine: true,
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, size: 19),
                      onPressed: () => store.deleteNotice(n.id),
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'notice_fab',
        onPressed: () => _showAddNoticeDialog(context, store),
        icon: const Icon(Icons.add),
        label: const Text('Post Notice'),
      ),
    );
  }

  void _showAddNoticeDialog(BuildContext context, AppStore store) {
    final titleCtrl = TextEditingController();
    final bodyCtrl = TextEditingController();
    String priority = 'normal';
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Notice'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Title')),
            const SizedBox(height: 8),
            TextField(
                controller: bodyCtrl,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Message')),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: priority,
              decoration: const InputDecoration(labelText: 'Priority'),
              items: const ['normal', 'important', 'urgent']
                  .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                  .toList(),
              onChanged: (v) => priority = v ?? priority,
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (titleCtrl.text.trim().isEmpty) return;
              store.addNotice(NoticeItem(
                id: newId('nt'),
                propertyId: store.selectedPropertyId ?? '',
                title: titleCtrl.text.trim(),
                body: bodyCtrl.text.trim(),
                priority: priority,
                createdAt: todayIso(),
              ));
              Navigator.pop(ctx);
              showSnack(context, 'Notice posted');
            },
            child: const Text('Post'),
          ),
        ],
      ),
    );
  }

  Widget _vehiclesTab(AppStore store) {
    final vehicles = store.visibleVehicles;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: vehicles.isEmpty
          ? const EmptyState(
              icon: Icons.two_wheeler_outlined,
              title: 'No vehicles registered',
              subtitle: 'Track tenant bikes, cars, and parking slots.',
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 88),
              itemCount: vehicles.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (ctx, i) {
                final v = vehicles[i];
                return Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                        child: Icon(Icons.two_wheeler_outlined)),
                    title: Text('${v.regNumber} • ${v.model}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                        '${store.tenantById(v.tenantId)?.fullName ?? ''} • ${v.type} • Slot ${v.parkingSlot}'),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, size: 19),
                      onPressed: () => store.deleteVehicle(v.id),
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'veh_fab',
        onPressed: () => _showAddVehicleDialog(context, store),
        icon: const Icon(Icons.add),
        label: const Text('Add Vehicle'),
      ),
    );
  }

  void _showAddVehicleDialog(BuildContext context, AppStore store) {
    final active = store.visibleTenants
        .where((t) => t.status == 'active' || t.status == 'notice')
        .toList();
    if (active.isEmpty) {
      showSnack(context, 'Add a tenant first', isError: true);
      return;
    }
    String tenantId = active.first.id;
    String type = '2-Wheeler';
    final regCtrl = TextEditingController();
    final modelCtrl = TextEditingController();
    final slotCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Register Vehicle'),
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
                onChanged: (v) => tenantId = v ?? tenantId,
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: type,
                decoration: const InputDecoration(labelText: 'Type'),
                items: const ['2-Wheeler', '4-Wheeler', 'Bicycle']
                    .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                    .toList(),
                onChanged: (v) => type = v ?? type,
              ),
              const SizedBox(height: 8),
              TextField(
                  controller: regCtrl,
                  decoration: const InputDecoration(labelText: 'Reg Number')),
              const SizedBox(height: 8),
              TextField(
                  controller: modelCtrl,
                  decoration: const InputDecoration(labelText: 'Model')),
              const SizedBox(height: 8),
              TextField(
                  controller: slotCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Parking Slot')),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (regCtrl.text.trim().isEmpty) return;
              final t = store.tenantById(tenantId)!;
              store.addVehicle(VehicleRecord(
                id: newId('vh'),
                propertyId: t.propertyId,
                tenantId: tenantId,
                type: type,
                regNumber: regCtrl.text.trim().toUpperCase(),
                model: modelCtrl.text.trim(),
                parkingSlot: slotCtrl.text.trim(),
              ));
              Navigator.pop(ctx);
              showSnack(context, 'Vehicle registered');
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
