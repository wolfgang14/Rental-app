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
    final hasActiveFilter = q.isNotEmpty || _acOnly || _statusFilter != 'all';
    final visibleProps = store.visibleProperties;

    bool roomMatches(Room r) {
      if (_acOnly && !r.isAc) return false;
      final roomBeds = store.data.beds.where((b) => b.roomId == r.id);
      if (_statusFilter != 'all' &&
          !roomBeds.any((b) => b.status == _statusFilter)) {
        return false;
      }
      if (q.isNotEmpty) {
        final tenantNames = roomBeds
            .map((b) => store.tenantById(b.tenantId)?.fullName ?? '')
            .join(' ');
        final fLabel = store.floorLabelFor(r.propertyId, r.floor);
        final hay =
            '${r.roomNumber} ${r.sharingType} ${r.meterId} $fLabel $tenantNames'
                .toLowerCase();
        if (!hay.contains(q)) return false;
      }
      return true;
    }

    final matchingRoomsCount = store.visibleRooms.where(roomMatches).length;
    final floorSections = <Widget>[];

    for (final p in visibleProps) {
      final propFloors = store.floorsForProperty(p.id);
      for (final f in propFloors) {
        final floorRooms = store.data.rooms
            .where((r) => r.propertyId == p.id && r.floor == f.number)
            .where(roomMatches)
            .toList();
        if (hasActiveFilter && floorRooms.isEmpty) continue;
        final totalOnFloor = store.roomCountOnFloor(p.id, f.number);
        floorSections.add(_floorSection(
          context,
          store,
          property: p,
          floor: f,
          rooms: floorRooms,
          totalRoomsOnFloor: totalOnFloor,
          showPropertyName: visibleProps.length > 1,
        ));
      }
    }

    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 96),
          children: [
            TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search room no., floor, sharing, meter, or tenant...',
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
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _showAddFloorDialog(context, store),
                  icon: const Icon(Icons.layers_outlined, size: 18),
                  label: const Text('Add Floor'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _showBulkAddRoomsDialog(context, store),
                  icon: const Icon(Icons.grid_view_rounded, size: 18),
                  label: const Text('Bulk Add Rooms'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (floorSections.isEmpty && matchingRoomsCount == 0)
              EmptyState(
                icon: Icons.meeting_room_outlined,
                title: hasActiveFilter ? 'No rooms match' : 'No floors or rooms yet',
                subtitle: hasActiveFilter
                    ? 'Add a room or adjust search/filter criteria.'
                    : 'Add a floor, then bulk-create rooms and beds in seconds.',
                buttonLabel: 'Add Room',
                onPressed: () => _showRoomSheet(context, store),
              )
            else
              ...floorSections,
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

  Widget _floorSection(
    BuildContext context,
    AppStore store, {
    required Property property,
    required FloorConfig floor,
    required List<Room> rooms,
    required int totalRoomsOnFloor,
    required bool showPropertyName,
  }) {
    final title =
        showPropertyName ? '${property.name} • ${floor.label}' : floor.label;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 6),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      totalRoomsOnFloor == 0
                          ? 'Empty floor'
                          : '$totalRoomsOnFloor room${totalRoomsOnFloor == 1 ? '' : 's'}',
                      style: const TextStyle(
                          fontSize: 11.5, color: AppTheme.slate),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => _showBulkAddRoomsDialog(
                  context,
                  store,
                  initialPropertyId: property.id,
                  initialFloor: floor.number,
                ),
                icon: const Icon(Icons.library_add_outlined, size: 16),
                label: const Text(
                  '+ Add Multiple Rooms',
                  style: TextStyle(fontSize: 11.5),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Floor options',
                padding: EdgeInsets.zero,
                onSelected: (v) async {
                  if (v == 'rename') {
                    _showRenameFloorDialog(context, store, property.id, floor);
                  } else if (v == 'remove') {
                    final roomCount =
                        store.roomCountOnFloor(property.id, floor.number);
                    if (roomCount > 0) {
                      showSnack(
                        context,
                        'Cannot remove ${floor.label}: $roomCount room(s) still exist on this floor.',
                        isError: true,
                      );
                      return;
                    }
                    final ok = await showConfirmDialog(
                      context,
                      title: 'Remove ${floor.label}?',
                      message:
                          'Remove empty floor "${floor.label}" from ${property.name}?',
                      confirmLabel: 'Remove',
                      destructive: true,
                    );
                    if (!ok || !context.mounted) return;
                    final removed =
                        store.removeFloor(property.id, floor.number);
                    showSnack(
                      context,
                      removed
                          ? '${floor.label} removed'
                          : 'Could not remove ${floor.label}',
                      isError: !removed,
                    );
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'rename', child: Text('Rename Floor')),
                  PopupMenuItem(value: 'remove', child: Text('Remove Floor')),
                ],
              ),
            ],
          ),
        ),
        if (rooms.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  const Icon(Icons.layers_clear_outlined,
                      size: 18, color: AppTheme.slate),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'No rooms on this floor yet.',
                      style: TextStyle(fontSize: 12.5, color: AppTheme.slate),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _showRoomSheet(
                      context,
                      store,
                      initialPropertyId: property.id,
                      initialFloor: floor.number,
                    ),
                    child: const Text('Add One'),
                  ),
                ],
              ),
            ),
          )
        else
          for (final r in rooms) ...[
            _roomCard(context, store, r),
            const SizedBox(height: 10),
          ],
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

  void _showAddFloorDialog(
    BuildContext context,
    AppStore store, {
    String? initialPropertyId,
  }) {
    if (store.data.properties.isEmpty) {
      showSnack(context, 'Add a property first', isError: true);
      showPropertyEditorSheet(context, store);
      return;
    }
    String propId = initialPropertyId ??
        store.selectedPropertyId ??
        store.data.properties.first.id;
    final numCtrl =
        TextEditingController(text: '${store.nextFloorNumber(propId)}');
    final labelCtrl = TextEditingController();
    String? errorText;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final parsedNum = int.tryParse(numCtrl.text.trim());
          final hint = parsedNum != null
              ? defaultFloorLabel(parsedNum)
              : 'e.g. Ground Floor, Floor 3';
          return AlertDialog(
            title: const Text('Add Floor'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (store.data.properties.length > 1) ...[
                    DropdownButtonFormField<String>(
                      initialValue: propId,
                      decoration:
                          const InputDecoration(labelText: 'Property'),
                      items: [
                        for (final p in store.data.properties)
                          DropdownMenuItem(value: p.id, child: Text(p.name)),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setS(() {
                          propId = v;
                          numCtrl.text = '${store.nextFloorNumber(propId)}';
                          errorText = null;
                        });
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                  TextField(
                    controller: numCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(signed: true),
                    onChanged: (_) => setS(() => errorText = null),
                    decoration: InputDecoration(
                      labelText: 'Floor Number (0=Ground, -1=Basement)',
                      errorText: errorText,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: labelCtrl,
                    decoration: InputDecoration(
                      labelText: 'Floor Label (optional)',
                      hintText: hint,
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final floorNum = int.tryParse(numCtrl.text.trim());
                  if (floorNum == null) {
                    setS(() => errorText = 'Enter a valid floor number');
                    return;
                  }
                  final ok = store.addFloor(
                    propId,
                    number: floorNum,
                    label: labelCtrl.text.trim(),
                  );
                  if (!ok) {
                    setS(() => errorText = 'Floor $floorNum already exists');
                    return;
                  }
                  final addedLabel = store.floorLabelFor(propId, floorNum);
                  Navigator.pop(ctx);
                  showSnack(context, '$addedLabel added');
                },
                child: const Text('Add Floor'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showRenameFloorDialog(
    BuildContext context,
    AppStore store,
    String propertyId,
    FloorConfig floor,
  ) {
    final labelCtrl = TextEditingController(text: floor.label);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Floor'),
        content: TextField(
          controller: labelCtrl,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Floor Label',
            hintText: defaultFloorLabel(floor.number),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final next = labelCtrl.text.trim();
              if (next.isEmpty) return;
              store.renameFloor(propertyId, floor.number, next);
              Navigator.pop(ctx);
              showSnack(context, 'Floor renamed to $next');
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showBulkAddRoomsDialog(
    BuildContext context,
    AppStore store, {
    String? initialPropertyId,
    int? initialFloor,
  }) {
    if (store.data.properties.isEmpty) {
      showSnack(context, 'Add a property first', isError: true);
      showPropertyEditorSheet(context, store);
      return;
    }

    String propId = initialPropertyId ??
        store.selectedPropertyId ??
        store.data.properties.first.id;
    List<FloorConfig> propFloors = store.floorsForProperty(propId);
    int selectedFloor = initialFloor ??
        (propFloors.isNotEmpty ? propFloors.first.number : 1);
    if (!propFloors.any((f) => f.number == selectedFloor)) {
      propFloors = [
        ...propFloors,
        FloorConfig(
          number: selectedFloor,
          label: defaultFloorLabel(selectedFloor),
        ),
      ]..sort((a, b) => a.number.compareTo(b.number));
    }

    String suggestPrefix(int floor) => floor == 0 ? 'G-' : '';
    String suggestStart(int floor) => floor == 0 ? '01' : '${floor > 0 ? floor : 1}01';

    bool editedNumbering = false;
    final prefixCtrl = TextEditingController(text: suggestPrefix(selectedFloor));
    final startCtrl = TextEditingController(text: suggestStart(selectedFloor));
    final countCtrl = TextEditingController(text: '4');
    String sharing = 'Double';
    final bedsCtrl = TextEditingController(text: '2');
    final rentCtrl = TextEditingController(text: '8500');
    final depCtrl = TextEditingController(text: '17000');
    final meterPrefixCtrl = TextEditingController();
    bool isAc = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final rawStart = startCtrl.text.trim();
          final parsedStart = int.tryParse(rawStart);
          final padWidth =
              rawStart.startsWith('0') && rawStart.length > 1 ? rawStart.length : 0;
          final rawCount = int.tryParse(countCtrl.text.trim()) ?? 0;
          final safeCount = rawCount.clamp(0, 50);
          final bedsPerRoom = (int.tryParse(bedsCtrl.text.trim()) ?? 1).clamp(1, 12);
          final prefix = prefixCtrl.text.trim();
          final existingNums = store.existingRoomNumbers(propId);

          final previewNums = parsedStart == null || safeCount <= 0
              ? <String>[]
              : AppStore.generateRoomNumbers(
                  prefix: prefix,
                  startNumber: parsedStart,
                  count: safeCount,
                  padWidth: padWidth,
                );
          final duplicateNums = previewNums
              .where((n) => existingNums.contains(n.trim().toLowerCase()))
              .toSet();
          final toCreateCount = previewNums.length - duplicateNums.length;
          final totalBeds = toCreateCount * bedsPerRoom;

          return AlertDialog(
            title: const Text('Bulk Add Rooms'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (store.data.properties.length > 1) ...[
                      DropdownButtonFormField<String>(
                        initialValue: propId,
                        decoration:
                            const InputDecoration(labelText: 'Property'),
                        items: [
                          for (final p in store.data.properties)
                            DropdownMenuItem(value: p.id, child: Text(p.name)),
                        ],
                        onChanged: (v) {
                          if (v == null) return;
                          setS(() {
                            propId = v;
                            propFloors = store.floorsForProperty(propId);
                            selectedFloor = propFloors.isNotEmpty
                                ? propFloors.first.number
                                : 1;
                            if (!editedNumbering) {
                              prefixCtrl.text = suggestPrefix(selectedFloor);
                              startCtrl.text = suggestStart(selectedFloor);
                            }
                          });
                        },
                      ),
                      const SizedBox(height: 8),
                    ],
                    DropdownButtonFormField<int>(
                      key: ValueKey('bulk_floor_${propId}_$selectedFloor'),
                      initialValue: selectedFloor,
                      decoration: const InputDecoration(labelText: 'Floor'),
                      items: [
                        for (final f in propFloors)
                          DropdownMenuItem(value: f.number, child: Text(f.label)),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        setS(() {
                          selectedFloor = v;
                          if (!editedNumbering) {
                            prefixCtrl.text = suggestPrefix(selectedFloor);
                            startCtrl.text = suggestStart(selectedFloor);
                          }
                        });
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: prefixCtrl,
                            onChanged: (_) {
                              editedNumbering = true;
                              setS(() {});
                            },
                            decoration: const InputDecoration(
                              labelText: 'Prefix (opt.)',
                              hintText: 'e.g. F2-',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: startCtrl,
                            keyboardType: TextInputType.number,
                            onChanged: (_) {
                              editedNumbering = true;
                              setS(() {});
                            },
                            decoration: const InputDecoration(
                              labelText: 'Start No.',
                              hintText: '101 or 01',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 78,
                          child: TextField(
                            controller: countCtrl,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setS(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Rooms',
                            ),
                          ),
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
                            items: const [
                              'Single',
                              'Double',
                              'Triple',
                              'Quad',
                              'Flat'
                            ]
                                .map((s) =>
                                    DropdownMenuItem(value: s, child: Text(s)))
                                .toList(),
                            onChanged: (v) {
                              if (v == null) return;
                              setS(() {
                                sharing = v;
                                bedsCtrl.text = switch (v) {
                                  'Single' => '1',
                                  'Double' => '2',
                                  'Triple' => '3',
                                  'Quad' => '4',
                                  _ => '1',
                                };
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: bedsCtrl,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => setS(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Beds/Room',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: rentCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Rent/Bed (₹)',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: depCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Deposit (₹)',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: meterPrefixCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Sub-Meter Prefix (optional)',
                        hintText: 'e.g. M-',
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text('AC Rooms'),
                      value: isAc,
                      onChanged: (v) => setS(() => isAc = v),
                    ),
                    const SizedBox(height: 4),
                    // Live preview panel
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Theme.of(ctx)
                            .colorScheme
                            .primaryContainer
                            .withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Theme.of(ctx)
                              .colorScheme
                              .primary
                              .withValues(alpha: 0.25),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            previewNums.isEmpty
                                ? 'Preview: Enter a valid start number and room count'
                                : 'Preview: $toCreateCount room${toCreateCount == 1 ? '' : 's'} • $totalBeds bed${totalBeds == 1 ? '' : 's'}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (duplicateNums.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              '${duplicateNums.length} existing room number(s) will be skipped.',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppTheme.warning,
                              ),
                            ),
                          ],
                          if (previewNums.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                for (final numStr in previewNums.take(12))
                                  _previewRoomChip(
                                    ctx,
                                    roomNumber: numStr,
                                    bedCount: bedsPerRoom,
                                    isDuplicate: duplicateNums.contains(numStr),
                                  ),
                                if (previewNums.length > 12)
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    label: Text(
                                      '+${previewNums.length - 12} more',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: toCreateCount <= 0
                    ? null
                    : () {
                        final created = store.bulkAddRooms(
                          propertyId: propId,
                          floor: selectedFloor,
                          count: safeCount,
                          prefix: prefix,
                          startNumber: parsedStart!,
                          padWidth: padWidth,
                          sharingType: sharing,
                          bedCount: bedsPerRoom,
                          defaultRent: double.tryParse(rentCtrl.text) ?? 8500,
                          defaultDeposit:
                              double.tryParse(depCtrl.text) ?? 17000,
                          isAc: isAc,
                          meterPrefix: meterPrefixCtrl.text.trim(),
                        );
                        Navigator.pop(ctx);
                        final skipped = previewNums.length - created.length;
                        final skipMsg =
                            skipped > 0 ? ' ($skipped skipped)' : '';
                        showSnack(
                          context,
                          'Added ${created.length} room(s) (${created.length * bedsPerRoom} beds)$skipMsg',
                        );
                      },
                child: Text(
                  toCreateCount <= 0
                      ? 'Add Rooms'
                      : 'Add $toCreateCount Room${toCreateCount == 1 ? '' : 's'}',
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _previewRoomChip(
    BuildContext context, {
    required String roomNumber,
    required int bedCount,
    required bool isDuplicate,
  }) {
    final fg = isDuplicate
        ? AppTheme.warning
        : Theme.of(context).colorScheme.onSurface;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isDuplicate
            ? AppTheme.warning.withValues(alpha: 0.14)
            : Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDuplicate
              ? AppTheme.warning.withValues(alpha: 0.5)
              : Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      child: Text(
        isDuplicate ? '$roomNumber (exists)' : '$roomNumber • ${bedCount}B',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: fg,
          decoration: isDuplicate ? TextDecoration.lineThrough : null,
        ),
      ),
    );
  }

  void _showRoomSheet(
    BuildContext context,
    AppStore store, {
    Room? existing,
    String? initialPropertyId,
    int? initialFloor,
  }) {
    if (store.data.properties.isEmpty) {
      showSnack(context, 'Add a property first', isError: true);
      showPropertyEditorSheet(context, store);
      return;
    }
    String propId = existing?.propertyId ??
        initialPropertyId ??
        store.selectedPropertyId ??
        store.data.properties.first.id;
    List<FloorConfig> propFloors = store.floorsForProperty(propId);
    int selectedFloor = existing?.floor ??
        initialFloor ??
        (propFloors.isNotEmpty ? propFloors.first.number : 1);
    if (!propFloors.any((f) => f.number == selectedFloor)) {
      propFloors = [
        ...propFloors,
        FloorConfig(
          number: selectedFloor,
          label: defaultFloorLabel(selectedFloor),
        ),
      ]..sort((a, b) => a.number.compareTo(b.number));
    }

    String sharing = existing?.sharingType ?? 'Double';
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
                    onChanged: (v) {
                      if (v == null) return;
                      setS(() {
                        propId = v;
                        propFloors = store.floorsForProperty(propId);
                        selectedFloor = propFloors.isNotEmpty
                            ? propFloors.first.number
                            : 1;
                      });
                    },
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
                      child: DropdownButtonFormField<int>(
                        key: ValueKey('room_floor_${propId}_$selectedFloor'),
                        initialValue: selectedFloor,
                        decoration: const InputDecoration(labelText: 'Floor'),
                        items: [
                          for (final f in propFloors)
                            DropdownMenuItem(
                              value: f.number,
                              child: Text(f.label),
                            ),
                        ],
                        onChanged: (v) =>
                            setS(() => selectedFloor = v ?? selectedFloor),
                      ),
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
                          floor: selectedFloor,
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
                        existing.floor = selectedFloor;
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

  final floors = existing != null
      ? store.floorsForProperty(existing.id)
      : <FloorConfig>[
          FloorConfig(number: 0, label: 'Ground Floor'),
          FloorConfig(number: 1, label: 'Floor 1'),
          FloorConfig(number: 2, label: 'Floor 2'),
        ];
  final floorCtrls = <int, TextEditingController>{
    for (final f in floors) f.number: TextEditingController(text: f.label),
  };

  void addNextFloor() {
    final nextNum = floors.isEmpty
        ? 0
        : (floors.map((f) => f.number).reduce((a, b) => a > b ? a : b) + 1);
    final label = defaultFloorLabel(nextNum);
    floors.add(FloorConfig(number: nextNum, label: label));
    floors.sort((a, b) => a.number.compareTo(b.number));
    floorCtrls[nextNum] = TextEditingController(text: label);
  }

  String floorBadge(int number) {
    if (number == 0) return 'G';
    if (number < 0) return 'B${number.abs()}';
    return '$number';
  }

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
                      items: [
                        ...kPropertyTypes,
                        if (!kPropertyTypes.contains(type)) type,
                      ]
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
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    'Floors (${floors.length})',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Remove top floor',
                    visualDensity: VisualDensity.compact,
                    onPressed: floors.isEmpty
                        ? null
                        : () {
                            final last = floors.last;
                            if (existing != null &&
                                store.roomCountOnFloor(
                                        existing.id, last.number) >
                                    0) {
                              showSnack(
                                context,
                                'Cannot remove ${last.label}: rooms exist on this floor.',
                                isError: true,
                              );
                              return;
                            }
                            setS(() {
                              floors.removeLast();
                              floorCtrls.remove(last.number);
                            });
                          },
                    icon: const Icon(Icons.remove_circle_outline, size: 20),
                  ),
                  IconButton(
                    tooltip: 'Add floor',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setS(addNextFloor),
                    icon: const Icon(Icons.add_circle_outline, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              for (final f in floors) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppTheme.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          floorBadge(f.number),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: floorCtrls[f.number],
                          onChanged: (v) => f.label = v,
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: defaultFloorLabel(f.number),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Remove ${f.label}',
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          final roomCount = existing != null
                              ? store.roomCountOnFloor(existing.id, f.number)
                              : 0;
                          if (roomCount > 0) {
                            showSnack(
                              context,
                              'Cannot remove ${f.label}: $roomCount room(s) still exist.',
                              isError: true,
                            );
                            return;
                          }
                          setS(() {
                            floors.removeWhere((e) => e.number == f.number);
                            floorCtrls.remove(f.number);
                          });
                        },
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 18,
                          color: AppTheme.danger,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () {
                    if (nameCtrl.text.trim().isEmpty) return;
                    final cleanedFloors = [
                      for (final f in floors)
                        FloorConfig(
                          number: f.number,
                          label: f.label.trim().isEmpty
                              ? defaultFloorLabel(f.number)
                              : f.label.trim(),
                        ),
                    ]..sort((a, b) => a.number.compareTo(b.number));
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
                      defaultNoticeDays: existing?.defaultNoticeDays ?? 30,
                      defaultLockInMonths: existing?.defaultLockInMonths ?? 3,
                      curfewTime: curfewCtrl.text.trim(),
                      femaleCurfewTime: existing?.femaleCurfewTime ?? '22:00',
                      foodIncludedByDefault:
                          existing?.foodIncludedByDefault ?? true,
                      floors: cleanedFloors,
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
