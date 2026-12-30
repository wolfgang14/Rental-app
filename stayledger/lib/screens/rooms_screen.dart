import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/app_store.dart';
import '../widgets/common.dart';

class RoomsScreen extends StatefulWidget {
  final AppStore store;
  final void Function(String bedId) onAllotBed;
  final void Function(Tenant tenant) onOpenTenant;

  const RoomsScreen({
    super.key,
    required this.store,
    required this.onAllotBed,
    required this.onOpenTenant,
  });

  @override
  State<RoomsScreen> createState() => _RoomsScreenState();
}

class _RoomsScreenState extends State<RoomsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  String _statusFilter = 'all';
  bool _acOnly = false;
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _tabs.dispose();
    _searchCtrl.dispose();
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
            tabs: const [
              Tab(text: 'Floor Plan'),
              Tab(text: 'Occupancy Calendar'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _buildFloorPlan(store),
              _buildOccupancyCalendar(store),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFloorPlan(AppStore store) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final rooms = store.visibleRooms.where((r) {
      if (_acOnly && !r.isAc) return false;
      if (q.isNotEmpty) {
        final roomBeds = store.data.beds.where((b) => b.roomId == r.id);
        final tenantNames = roomBeds
            .map((b) => store.tenantById(b.tenantId)?.fullName ?? '')
            .join(' ');
        final hay =
            '${r.roomNumber} ${r.sharingType} ${r.meterId} $tenantNames'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }).toList();
    final floors = rooms.map((r) => r.floor).toSet().toList()..sort();

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 90),
          children: [
            TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search room no., sharing, meter, or tenant...',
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
            const SizedBox(height: 8),
            // Filter bar
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final item in [
                    ('all', 'All (${store.totalBeds})'),
                    ('vacant', 'Vacant (${store.vacantBeds})'),
                    ('occupied', 'Filled (${store.occupiedBeds})'),
                    ('notice', 'Notice (${store.noticeBeds})'),
                    ('reserved', 'Booked (${store.reservedBeds})'),
                    ('blocked', 'Blocked (${store.blockedBeds})'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(item.$2, style: const TextStyle(fontSize: 12)),
                        selected: _statusFilter == item.$1,
                        onSelected: (_) =>
                            setState(() => _statusFilter = item.$1),
                      ),
                    ),
                  FilterChip(
                    label: const Text('AC Only', style: TextStyle(fontSize: 12)),
                    selected: _acOnly,
                    onSelected: (v) => setState(() => _acOnly = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (rooms.isEmpty)
              EmptyState(
                icon: Icons.meeting_room_outlined,
                title: 'No rooms match',
                subtitle: 'Add a room or adjust search/filter criteria.',
                buttonLabel: 'Add Room',
                onPressed: () => _showRoomSheet(context, store),
              )
            else
              for (final f in floors) ...[
                SectionHeader(title: f == 0 ? 'Ground Floor' : 'Floor $f'),
                for (final r in rooms.where((e) => e.floor == f)) ...[
                  _roomCard(context, store, r),
                  const SizedBox(height: 10),
                ],
              ],
          ],
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              FloatingActionButton.small(
                heroTag: 'add_prop_fab',
                onPressed: () => showPropertyEditorSheet(context, store),
                tooltip: 'Add Property',
                backgroundColor: Theme.of(context).colorScheme.surface,
                foregroundColor: AppTheme.primary,
                child: const Icon(Icons.add_business_outlined),
              ),
              const SizedBox(height: 8),
              FloatingActionButton.extended(
                heroTag: 'add_room_fab',
                onPressed: () => _showRoomSheet(context, store),
                icon: const Icon(Icons.add),
                label: const Text('Add Room'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _roomCard(BuildContext context, AppStore store, Room room) {
    final allBeds = store.data.beds.where((b) => b.roomId == room.id).toList();
    final beds = _statusFilter == 'all'
        ? allBeds
        : allBeds.where((b) => b.status == _statusFilter).toList();
    if (_statusFilter != 'all' && beds.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Rm ${room.roomNumber}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppTheme.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${room.sharingType} • ${fmtMoney(room.defaultRent)}/bed',
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '${store.propertyName(room.propertyId)}'
                        '${room.isAc ? ' • AC' : ''}'
                        '${room.meterId.isNotEmpty ? ' • Meter ${room.meterId}' : ''}',
                        style: const TextStyle(
                            fontSize: 11, color: AppTheme.slate),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Add bed',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    store.addBedToRoom(room.id);
                    showSnack(context, 'Added bed to Room ${room.roomNumber}');
                  },
                  icon: const Icon(Icons.add_circle_outline, size: 20),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Room options',
                  onSelected: (v) async {
                    if (v == 'edit') {
                      _showRoomSheet(context, store, existing: room);
                    } else if (v == 'delete') {
                      final ok = await showConfirmDialog(
                        context,
                        title: 'Delete Room ${room.roomNumber}?',
                        message:
                            'Deletes this room and all its beds (only allowed if no beds are occupied or booked).',
                        confirmLabel: 'Delete',
                        destructive: true,
                      );
                      if (!ok || !context.mounted) return;
                      final deleted = store.deleteRoom(room.id);
                      showSnack(
                        context,
                        deleted
                            ? 'Room ${room.roomNumber} deleted'
                            : 'Move out tenants/cancel bookings before deleting',
                        isError: !deleted,
                      );
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit Room')),
                    PopupMenuItem(value: 'delete', child: Text('Delete Room')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final b in beds) _bedTile(context, store, room, b),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _bedTile(
      BuildContext context, AppStore store, Room room, Bed bed) {
    final c = bedStatusColor(bed.status);
    final tenant = store.tenantById(bed.tenantId);
    final booking = store.data.bookings
        .where((e) => e.id == bed.bookingId && e.status == 'reserved')
        .firstOrNull;
    final sub = tenant?.fullName.split(' ').first ??
        booking?.prospectName.split(' ').first ??
        (bed.status == 'blocked' ? bed.blockReason : bedStatusLabel(bed.status));

    return InkWell(
      onTap: () => _showBedActions(context, store, room, bed),
      borderRadius: BorderRadius.circular(11),
      child: Container(
        width: 102,
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: c.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.bed_outlined, size: 15, color: c),
                const SizedBox(width: 4),
                Text(
                  'Bed ${bed.label}',
                  style: TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w800, color: c),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              sub.isEmpty ? bedStatusLabel(bed.status) : sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface),
            ),
            Text(
              bedStatusLabel(bed.status),
              style: TextStyle(fontSize: 10, color: c),
            ),
          ],
        ),
      ),
    );
  }

  void _showBedActions(
      BuildContext context, AppStore store, Room room, Bed bed) {
    final tenant = store.tenantById(bed.tenantId);
    final booking = store.data.bookings
        .where((e) => e.id == bed.bookingId && e.status == 'reserved')
        .firstOrNull;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Room ${room.roomNumber} — Bed ${bed.label}',
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                ),
                StatusBadge(
                    label: bedStatusLabel(bed.status),
                    color: bedStatusColor(bed.status)),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${store.propertyName(room.propertyId)} • ${fmtMoney(room.defaultRent)}/mo',
              style: const TextStyle(fontSize: 13, color: AppTheme.slate),
            ),
            const SizedBox(height: 14),
            if (tenant != null) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(child: Icon(Icons.person)),
                title: Text(tenant.fullName,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(
                    'Pending: ${fmtMoney(store.pendingForTenant(tenant.id))} • ${tenant.phone}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(ctx);
                  widget.onOpenTenant(tenant);
                },
              ),
            ] else if (booking != null) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(child: Icon(Icons.bookmark)),
                title: Text('Reserved: ${booking.prospectName}'),
                subtitle: Text(
                    'Token ${fmtMoney(booking.tokenAmount)} • Move-in ${shortDate(booking.expectedMoveInDate)}'),
              ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        store.cancelBooking(booking.id);
                        Navigator.pop(ctx);
                        showSnack(context, 'Booking cancelled; bed is vacant');
                      },
                      child: const Text('Cancel Booking'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        widget.onAllotBed(bed.id);
                      },
                      child: const Text('Check-In'),
                    ),
                  ),
                ],
              ),
            ] else if (bed.status == 'vacant') ...[
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    widget.onAllotBed(bed.id);
                  },
                  icon: const Icon(Icons.person_add_alt_1),
                  label: const Text('Allot Tenant to Bed'),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _showReserveBedDialog(context, store, room, bed);
                      },
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: const Text('Reserve Token'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        store.toggleBlockBed(bed.id, reason: 'Maintenance');
                        Navigator.pop(ctx);
                        showSnack(context, 'Bed marked blocked');
                      },
                      icon: const Icon(Icons.block),
                      label: const Text('Block Bed'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: AppTheme.danger),
                  onPressed: () async {
                    final ok = await showConfirmDialog(
                      ctx,
                      title: 'Delete Bed ${bed.label}?',
                      message:
                          'Remove vacant Bed ${bed.label} from Room ${room.roomNumber}?',
                      confirmLabel: 'Delete',
                      destructive: true,
                    );
                    if (ok) {
                      store.deleteBed(bed.id);
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        showSnack(context, 'Bed ${bed.label} deleted');
                      }
                    }
                  },
                  icon: const Icon(Icons.delete_outline, size: 17),
                  label: const Text('Delete Bed'),
                ),
              ),
            ] else if (bed.status == 'blocked') ...[
              Text('Reason: ${bed.blockReason}'),
              const SizedBox(height: 10),
              Row(
                children: [
                  OutlinedButton.icon(
                    style:
                        OutlinedButton.styleFrom(foregroundColor: AppTheme.danger),
                    onPressed: () async {
                      final ok = await showConfirmDialog(
                        ctx,
                        title: 'Delete Bed ${bed.label}?',
                        message:
                            'Remove blocked Bed ${bed.label} from Room ${room.roomNumber}?',
                        confirmLabel: 'Delete',
                        destructive: true,
                      );
                      if (ok) {
                        store.deleteBed(bed.id);
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) {
                          showSnack(context, 'Bed ${bed.label} deleted');
                        }
                      }
                    },
                    icon: const Icon(Icons.delete_outline, size: 17),
                    label: const Text('Delete'),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        store.toggleBlockBed(bed.id);
                        Navigator.pop(ctx);
                        showSnack(context, 'Bed unblocked and ready');
                      },
                      icon: const Icon(Icons.check_circle_outline),
                      label: const Text('Unblock Bed'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildOccupancyCalendar(AppStore store) {
    final beds = store.visibleBeds;
    final bookings = store.visibleBookings
        .where((b) => b.status == 'reserved')
        .toList();
    final noticeTenants = store.visibleTenants
        .where((t) => t.status == 'notice')
        .toList();

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Bed Availability Forecast',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  '${store.vacantBeds} available immediately • '
                  '${noticeTenants.length} freeing up soon • '
                  '${bookings.length} upcoming check-in(s)',
                  style: const TextStyle(fontSize: 12.5, color: AppTheme.slate),
                ),
              ],
            ),
          ),
        ),
        const SectionHeader(title: 'Upcoming Move-Outs (Under Notice)'),
        if (noticeTenants.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text('No tenants currently on notice.',
                  style: TextStyle(color: AppTheme.slate)),
            ),
          )
        else
          for (final t in noticeTenants)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFFEF3C7),
                    child: Icon(Icons.event_busy, color: AppTheme.warning),
                  ),
                  title: Text(
                      '${store.bedFullLabel(t.roomId, t.bedId)} — ${t.fullName}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                      'Frees up: ${shortDate(t.expectedMoveOutDate ?? '')}\nReason: ${t.noticeReason}'),
                  isThreeLine: t.noticeReason.isNotEmpty,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => widget.onOpenTenant(t),
                ),
              ),
            ),
        const SectionHeader(title: 'Upcoming Check-Ins (Bookings)'),
        if (bookings.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text('No reserved bookings.',
                  style: TextStyle(color: AppTheme.slate)),
            ),
          )
        else
          for (final b in bookings)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFEDE9FE),
                    child: Icon(Icons.event_available, color: AppTheme.reserved),
                  ),
                  title: Text(
                      '${store.bedFullLabel(b.roomId, b.bedId)} — ${b.prospectName}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                      'Move-in: ${shortDate(b.expectedMoveInDate)} • Token ${fmtMoney(b.tokenAmount)}'),
                ),
              ),
            ),
        const SectionHeader(title: 'All Beds Timeline Snapshot'),
        for (final bed in beds)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Card(
              child: ListTile(
                dense: true,
                leading: StatusBadge(
                  label: bedStatusLabel(bed.status),
                  color: bedStatusColor(bed.status),
                ),
                title: Text(
                    '${store.propertyName(bed.propertyId)} • ${store.bedFullLabel(bed.roomId, bed.id)}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(_calendarDetail(store, bed),
                    style: const TextStyle(fontSize: 12)),
              ),
            ),
          ),
      ],
    );
  }

  String _calendarDetail(AppStore store, Bed bed) {
    final t = store.tenantById(bed.tenantId);
    if (t != null) {
      if (t.status == 'notice') {
        return '${t.fullName} • Exit ${shortDate(t.expectedMoveOutDate ?? '')}';
      }
      return '${t.fullName} • Since ${shortDate(t.joinDate)}';
    }
    if (bed.status == 'reserved') {
      final b = store.data.bookings
          .where((e) => e.id == bed.bookingId)
          .firstOrNull;
      return b == null
          ? 'Reserved'
          : '${b.prospectName} • Arriving ${shortDate(b.expectedMoveInDate)}';
    }
    if (bed.status == 'blocked') return 'Blocked: ${bed.blockReason}';
    return 'Available immediately';
  }

  void _showReserveBedDialog(
      BuildContext context, AppStore store, Room room, Bed bed) {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final tokenCtrl = TextEditingController(text: '2000');
    final dateCtrl = TextEditingController(text: todayIso());
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reserve Bed ${room.roomNumber}-${bed.label}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Prospect Name')),
              const SizedBox(height: 8),
              TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone')),
              const SizedBox(height: 8),
              TextField(
                  controller: tokenCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: 'Token Amount (₹)')),
              const SizedBox(height: 8),
              TextField(
                  controller: dateCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Expected Move-in (YYYY-MM-DD)')),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (nameCtrl.text.trim().isEmpty) return;
              store.addBooking(Booking(
                id: newId('bk'),
                propertyId: room.propertyId,
                roomId: room.id,
                bedId: bed.id,
                prospectName: nameCtrl.text.trim(),
                phone: phoneCtrl.text.trim(),
                tokenAmount: double.tryParse(tokenCtrl.text) ?? 0,
                agreedRent: room.defaultRent,
                agreedDeposit: room.defaultDeposit,
                expectedMoveInDate: dateCtrl.text.trim(),
                createdAt: todayIso(),
              ));
              Navigator.pop(ctx);
              showSnack(context, 'Bed reserved!');
            },
            child: const Text('Reserve'),
          ),
        ],
      ),
    );
  }

  void _showRoomSheet(BuildContext context, AppStore store, {Room? existing}) {
    if (store.data.properties.isEmpty) {
      showSnack(context, 'Add a property first', isError: true);
      showPropertyEditorSheet(context, store);
      return;
    }
    String propId = existing?.propertyId ??
        store.selectedPropertyId ??
        store.data.properties.first.id;
    String sharing = existing?.sharingType ?? 'Double';
    final floorCtrl =
        TextEditingController(text: (existing?.floor ?? 1).toString());
    final roomNoCtrl =
        TextEditingController(text: existing?.roomNumber ?? '');
    final bedsCtrl = TextEditingController(text: '2');
    final rentCtrl = TextEditingController(
        text: (existing?.defaultRent ?? 8500).toStringAsFixed(0));
    final depCtrl = TextEditingController(
        text: (existing?.defaultDeposit ?? 17000).toStringAsFixed(0));
    final meterCtrl = TextEditingController(text: existing?.meterId ?? '');
    final flatElecCtrl = TextEditingController(
        text: (existing?.flatElectricityPerBed ?? 0).toStringAsFixed(0));
    bool isAc = existing?.isAc ?? false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.fromLTRB(
              16, 0, 16, MediaQuery.of(ctx).viewInsets.bottom + 18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(existing == null ? 'Add Room & Beds' : 'Edit Room ${existing.roomNumber}',
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                if (existing == null) ...[
                  DropdownButtonFormField<String>(
                    initialValue: propId,
                    decoration: const InputDecoration(labelText: 'Property'),
                    items: [
                      for (final p in store.data.properties)
                        DropdownMenuItem(value: p.id, child: Text(p.name))
                    ],
                    onChanged: (v) => setS(() => propId = v ?? propId),
                  ),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                          controller: roomNoCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Room Number')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                          controller: floorCtrl,
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'Floor (0=G)')),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: sharing,
                        decoration:
                            const InputDecoration(labelText: 'Sharing'),
                        items: const ['Single', 'Double', 'Triple', 'Quad', 'Flat']
                            .map((s) =>
                                DropdownMenuItem(value: s, child: Text(s)))
                            .toList(),
                        onChanged: (v) {
                          if (v == null) return;
                          setS(() {
                            sharing = v;
                            if (existing == null) {
                              bedsCtrl.text = switch (v) {
                                'Single' => '1',
                                'Double' => '2',
                                'Triple' => '3',
                                'Quad' => '4',
                                _ => '1',
                              };
                            }
                          });
                        },
                      ),
                    ),
                    if (existing == null) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                            controller: bedsCtrl,
                            keyboardType: TextInputType.number,
                            decoration:
                                const InputDecoration(labelText: 'Bed Count')),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                          controller: rentCtrl,
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'Rent/Bed (₹)')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                          controller: depCtrl,
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'Deposit (₹)')),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                          controller: meterCtrl,
                          decoration:
                              const InputDecoration(labelText: 'Sub-Meter ID')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                          controller: flatElecCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'Flat Elec/Bed (0=meter)')),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('AC Room'),
                  value: isAc,
                  onChanged: (v) => setS(() => isAc = v),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () {
                      if (roomNoCtrl.text.trim().isEmpty) return;
                      if (existing == null) {
                        store.addRoomWithBeds(
                          propertyId: propId,
                          floor: int.tryParse(floorCtrl.text) ?? 1,
                          roomNumber: roomNoCtrl.text.trim(),
                          sharingType: sharing,
                          bedCount:
                              (int.tryParse(bedsCtrl.text) ?? 1).clamp(1, 12),
                          defaultRent: double.tryParse(rentCtrl.text) ?? 8000,
                          defaultDeposit:
                              double.tryParse(depCtrl.text) ?? 16000,
                          isAc: isAc,
                          meterId: meterCtrl.text.trim(),
                          flatElectricityPerBed:
                              double.tryParse(flatElecCtrl.text) ?? 0,
                        );
                        Navigator.pop(ctx);
                        showSnack(
                            context, 'Room ${roomNoCtrl.text.trim()} added');
                      } else {
                        existing.floor =
                            int.tryParse(floorCtrl.text) ?? existing.floor;
                        existing.roomNumber = roomNoCtrl.text.trim();
                        existing.sharingType = sharing;
                        existing.defaultRent = double.tryParse(rentCtrl.text) ??
                            existing.defaultRent;
                        existing.defaultDeposit =
                            double.tryParse(depCtrl.text) ??
                                existing.defaultDeposit;
                        existing.isAc = isAc;
                        existing.meterId = meterCtrl.text.trim();
                        existing.flatElectricityPerBed =
                            double.tryParse(flatElecCtrl.text) ?? 0;
                        store.updateRoom(existing);
                        Navigator.pop(ctx);
                        showSnack(
                            context, 'Room ${existing.roomNumber} updated');
                      }
                    },
                    child: const Text('Save Room'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

void showPropertyEditorSheet(BuildContext context, AppStore store,
    {Property? existing}) {
  final nameCtrl = TextEditingController(text: existing?.name ?? '');
  final addrCtrl = TextEditingController(text: existing?.address ?? '');
  final ownerCtrl = TextEditingController(text: existing?.ownerName ?? '');
  final phoneCtrl = TextEditingController(text: existing?.ownerPhone ?? '');
  final upiCtrl = TextEditingController(text: existing?.upiId ?? '');
  final dueDayCtrl =
      TextEditingController(text: '${existing?.defaultDueDay ?? 5}');
  final graceCtrl = TextEditingController(text: '${existing?.graceDays ?? 2}');
  final lateAmtCtrl =
      TextEditingController(text: '${existing?.lateFeeAmount.round() ?? 50}');
  final lateCapCtrl =
      TextEditingController(text: '${existing?.lateFeeCap.round() ?? 500}');
  final elecCtrl =
      TextEditingController(text: '${existing?.electricityRate ?? 9.0}');
  final curfewCtrl =
      TextEditingController(text: existing?.curfewTime ?? '23:00');
  String type = existing?.type ?? 'PG';
  String gender = existing?.genderType ?? 'Co-ed';
  String lateFeeType = existing?.lateFeeType ?? 'per_day_capped';

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Padding(
        padding: EdgeInsets.fromLTRB(
            16, 0, 16, MediaQuery.of(ctx).viewInsets.bottom + 18),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(existing == null ? 'Add Property' : 'Edit Property',
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              TextField(
                  controller: nameCtrl,
                  decoration:
                      const InputDecoration(labelText: 'Property Name')),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: type,
                      decoration: const InputDecoration(labelText: 'Type'),
                      items: const ['PG', 'Hostel', 'Co-Living', 'Flat', 'Studio']
                          .map((e) =>
                              DropdownMenuItem(value: e, child: Text(e)))
                          .toList(),
                      onChanged: (v) => setS(() => type = v ?? type),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: gender,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: const ['Co-ed', 'Boys', 'Girls']
                          .map((e) =>
                              DropdownMenuItem(value: e, child: Text(e)))
                          .toList(),
                      onChanged: (v) => setS(() => gender = v ?? gender),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                  controller: addrCtrl,
                  decoration: const InputDecoration(labelText: 'Address')),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                        controller: ownerCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Owner Name')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration:
                            const InputDecoration(labelText: 'Owner Phone')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                  controller: upiCtrl,
                  decoration: const InputDecoration(
                      labelText: 'UPI ID (displayed in offline reminders only)')),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                        controller: dueDayCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Due Day (1-28)')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                        controller: graceCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Grace Days')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                        controller: elecCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: '₹/kWh')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: lateFeeType,
                decoration:
                    const InputDecoration(labelText: 'Late Fee Policy'),
                items: const [
                  DropdownMenuItem(value: 'none', child: Text('No Late Fee')),
                  DropdownMenuItem(value: 'flat', child: Text('Flat Fee')),
                  DropdownMenuItem(value: 'per_day', child: Text('Per Day')),
                  DropdownMenuItem(
                      value: 'per_day_capped',
                      child: Text('Per Day (Capped)')),
                ],
                onChanged: (v) => setS(() => lateFeeType = v ?? lateFeeType),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                        controller: lateAmtCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Late Fee (₹)')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                        controller: lateCapCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Max Cap (₹)')),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                        controller: curfewCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Curfew')),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    if (nameCtrl.text.trim().isEmpty) return;
                    store.saveProperty(Property(
                      id: existing?.id ?? newId('prop'),
                      name: nameCtrl.text.trim(),
                      type: type,
                      genderType: gender,
                      address: addrCtrl.text.trim(),
                      ownerName: ownerCtrl.text.trim(),
                      ownerPhone: phoneCtrl.text.trim(),
                      upiId: upiCtrl.text.trim(),
                      defaultDueDay:
                          (int.tryParse(dueDayCtrl.text) ?? 5).clamp(1, 28),
                      graceDays: (int.tryParse(graceCtrl.text) ?? 2).clamp(0, 15),
                      lateFeeType: lateFeeType,
                      lateFeeAmount: double.tryParse(lateAmtCtrl.text) ?? 50,
                      lateFeeCap: double.tryParse(lateCapCtrl.text) ?? 500,
                      electricityRate: double.tryParse(elecCtrl.text) ?? 9.0,
                      curfewTime: curfewCtrl.text.trim(),
                    ));
                    Navigator.pop(ctx);
                    showSnack(context, 'Property saved');
                  },
                  child: const Text('Save Property'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
