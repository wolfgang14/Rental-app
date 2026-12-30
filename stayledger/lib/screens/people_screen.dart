import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/app_store.dart';
import '../services/local_io.dart';
import '../widgets/common.dart';

class PeopleScreen extends StatefulWidget {
  final AppStore store;
  final void Function(Tenant tenant) onOpenTenant;

  const PeopleScreen({
    super.key,
    required this.store,
    required this.onOpenTenant,
  });

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 5, vsync: this);
  final _searchCtrl = TextEditingController();
  String _filter = 'all';

  @override
  void dispose() {
    _tabs.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final q = _searchCtrl.text.trim().toLowerCase();

    List<Tenant> filterTenants(String status) {
      return store.visibleTenants.where((t) {
        if (t.status != status) return false;
        if (q.isNotEmpty) {
          final hay =
              '${t.fullName} ${t.phone} ${store.roomLabel(t.roomId)}'
                  .toLowerCase();
          if (!hay.contains(q)) return false;
        }
        if (_filter == 'kyc_pending' && t.overallKycStatus == 'verified') {
          return false;
        }
        if (_filter == 'police_pending' &&
            t.policeVerificationStatus == 'verified') {
          return false;
        }
        if (_filter == 'dues' && store.pendingForTenant(t.id) <= 0.01) {
          return false;
        }
        if (_filter == 'veg' && t.foodPref != 'Veg' && t.foodPref != 'Jain') {
          return false;
        }
        return true;
      }).toList();
    }

    final bookings = store.visibleBookings
        .where((b) => b.status == 'reserved')
        .toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          Container(
            color: Theme.of(context).colorScheme.surface,
            child: Column(
              children: [
                TabBar(
                  controller: _tabs,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: [
                    Tab(
                        text:
                            'Active (${store.visibleTenants.where((t) => t.status == 'active').length})'),
                    Tab(
                        text:
                            'Notice (${store.visibleTenants.where((t) => t.status == 'notice').length})'),
                    Tab(text: 'Bookings (${bookings.length})'),
                    Tab(
                        text:
                            'Old (${store.visibleTenants.where((t) => t.status == 'old').length})'),
                    Tab(
                        text:
                            'Blacklist (${store.visibleTenants.where((t) => t.status == 'blacklisted').length})'),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: Column(
                    children: [
                      TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Search name, phone, or room...',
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
                            for (final f in [
                              ('all', 'All'),
                              ('dues', 'Has Dues'),
                              ('kyc_pending', 'KYC Pending'),
                              ('police_pending', 'Police Pending'),
                              ('veg', 'Veg/Jain'),
                            ])
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ChoiceChip(
                                  label: Text(f.$2,
                                      style: const TextStyle(fontSize: 11.5)),
                                  selected: _filter == f.$1,
                                  onSelected: (_) =>
                                      setState(() => _filter = f.$1),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                _tenantList(filterTenants('active'),
                    'No active tenants match.'),
                _tenantList(filterTenants('notice'),
                    'No tenants under notice.'),
                _bookingsList(bookings),
                _tenantList(filterTenants('old'), 'No old tenants yet.'),
                _tenantList(filterTenants('blacklisted'),
                    'No blacklisted tenants.'),
              ],
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_tenant_fab',
        onPressed: () => showTenantOnboardingSheet(context, store),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add Tenant'),
      ),
    );
  }

  Widget _tenantList(List<Tenant> list, String emptyMsg) {
    if (list.isEmpty) {
      return EmptyState(
        icon: Icons.people_outline,
        title: emptyMsg,
        subtitle: 'Tap Add Tenant to onboard someone to a room.',
      );
    }
    final store = widget.store;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 88),
      itemCount: list.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final t = list[i];
        final pending = store.pendingForTenant(t.id);
        final nextDue = store.nextDueDateForTenant(t);
        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => widget.onOpenTenant(t),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor:
                        statusColor(t.status).withValues(alpha: 0.14),
                    child: Text(
                      t.fullName.isNotEmpty
                          ? t.fullName.substring(0, 1).toUpperCase()
                          : '?',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: statusColor(t.status),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.fullName,
                            style: const TextStyle(
                                fontSize: 14.5, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(
                          '${store.propertyName(t.propertyId)} • ${store.roomLabel(t.roomId)} • ${fmtMoney(t.monthlyRent)}/mo',
                          style: const TextStyle(
                              fontSize: 12, color: AppTheme.slate),
                        ),
                        Text(
                          'Move-in: ${shortDate(t.joinDate)} • Next due: ${shortDate(nextDue)}',
                          style: const TextStyle(
                              fontSize: 11.2, color: AppTheme.slate),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            StatusBadge(
                              label: 'KYC: ${t.overallKycStatus}',
                              color: statusColor(t.overallKycStatus),
                            ),
                            StatusBadge(
                              label: t.foodPref,
                              color: t.foodPref == 'Veg' || t.foodPref == 'Jain'
                                  ? AppTheme.success
                                  : AppTheme.warning,
                            ),
                            if (pending > 0.01)
                              StatusBadge(
                                label: 'Due ${fmtMoney(pending)}',
                                color: AppTheme.danger,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: AppTheme.slate),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _bookingsList(List<Booking> bookings) {
    if (bookings.isEmpty) {
      return const EmptyState(
        icon: Icons.bookmark_border,
        title: 'No active bookings',
        subtitle: 'Reserve a vacant room from the Floor Plan tab.',
      );
    }
    final store = widget.store;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 88),
      itemCount: bookings.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final b = bookings[i];
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(b.prospectName,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700)),
                    ),
                    StatusBadge(
                        label: 'Token ${fmtMoney(b.tokenAmount)}',
                        color: AppTheme.reserved),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${store.propertyName(b.propertyId)} • ${store.roomLabel(b.roomId)} • ${b.phone}',
                  style: const TextStyle(fontSize: 12, color: AppTheme.slate),
                ),
                Text(
                  'Expected move-in: ${shortDate(b.expectedMoveInDate)}',
                  style: const TextStyle(fontSize: 12, color: AppTheme.slate),
                ),
                if (b.notes.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(b.notes, style: const TextStyle(fontSize: 12)),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    OutlinedButton(
                      onPressed: () {
                        store.cancelBooking(b.id);
                        showSnack(context, 'Booking cancelled');
                      },
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: () => showTenantOnboardingSheet(
                        context,
                        store,
                        preselectedRoomId: b.roomId,
                        preselectedBedId: b.bedId.isEmpty ? null : b.bedId,
                        fromBooking: b,
                      ),
                      icon: const Icon(Icons.check),
                      label: const Text('Convert to Tenant'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

void showTenantOnboardingSheet(
  BuildContext context,
  AppStore store, {
  String? preselectedRoomId,
  String? preselectedBedId,
  Booking? fromBooking,
  Lead? fromLead,
}) {
  final allRooms = store.data.rooms.toList()
    ..sort((a, b) {
      final pCmp = a.propertyId.compareTo(b.propertyId);
      if (pCmp != 0) return pCmp;
      final fCmp = a.floor.compareTo(b.floor);
      if (fCmp != 0) return fCmp;
      return a.roomNumber.compareTo(b.roomNumber);
    });

  if (allRooms.isEmpty) {
    showSnack(context, 'No rooms available. Add a room first.', isError: true);
    return;
  }

  String? initialRoomId = preselectedRoomId ?? fromBooking?.roomId;
  if (initialRoomId == null && preselectedBedId != null) {
    initialRoomId = store.bedById(preselectedBedId)?.roomId;
  }
  Room selectedRoom = allRooms.firstWhere(
    (r) => r.id == initialRoomId,
    orElse: () => allRooms.firstWhere(
      (r) => store.roomOccupancyStatus(r.id) == 'vacant',
      orElse: () => allRooms.first,
    ),
  );

  final nameCtrl = TextEditingController(
      text: fromBooking?.prospectName ?? fromLead?.name ?? '');
  final phoneCtrl = TextEditingController(
      text: fromBooking?.phone ?? fromLead?.phone ?? '');
  final emailCtrl = TextEditingController();
  final orgCtrl = TextEditingController();
  final guardianNameCtrl = TextEditingController();
  final guardianPhoneCtrl = TextEditingController();
  final addrCtrl = TextEditingController();
  final rentCtrl = TextEditingController(
      text: (fromBooking?.agreedRent ?? selectedRoom.defaultRent)
          .toStringAsFixed(0));
  final depCtrl = TextEditingController(
      text: (fromBooking?.agreedDeposit ?? selectedRoom.defaultDeposit)
          .toStringAsFixed(0));
  final kycNoCtrl = TextEditingController();
  final initialJoin = (fromBooking != null &&
          fromBooking.expectedMoveInDate.isNotEmpty)
      ? fromBooking.expectedMoveInDate
      : todayIso();
  final joinCtrl = TextEditingController(text: initialJoin);
  final dueDayCtrl = TextEditingController(
      text: '${dayOfMonthFromIso(initialJoin)}');
  bool dueDayOverridden = false;
  String gender = 'Male';
  String occupation = 'Working';
  String foodPref = 'Veg';
  String kycType = 'Aadhaar (Last 4/Ref)';
  bool genFirstRent = true;
  bool foodIncluded = true;

  void syncDueDayFromJoinDate() {
    if (dueDayOverridden) return;
    final dt = DateTime.tryParse(joinCtrl.text.trim());
    if (dt != null) {
      dueDayCtrl.text = '${dt.day}';
    }
  }

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final previewJoin =
            joinCtrl.text.trim().isEmpty ? todayIso() : joinCtrl.text.trim();
        final previewDueDay = (int.tryParse(dueDayCtrl.text.trim()) ??
                dayOfMonthFromIso(previewJoin))
            .clamp(1, 31);
        final firstDuePreview =
            firstDueDateAfterMoveIn(previewJoin, previewDueDay);
        final roomCount = store.tenantsInRoom(selectedRoom.id).length;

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
                Text(
                  fromBooking != null
                      ? 'Check-In Booking: ${fromBooking.prospectName}'
                      : (roomCount > 0
                          ? 'Add Co-Tenant to Rm ${selectedRoom.roomNumber}'
                          : 'Add New Tenant'),
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedRoom.id,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Select Room'),
                  items: [
                    for (final r in allRooms)
                      DropdownMenuItem(
                        value: r.id,
                        child: Text(
                          '${store.propertyName(r.propertyId)} • ${store.floorLabelFor(r.propertyId, r.floor)} • Rm ${r.roomNumber} (${bedStatusLabel(store.roomOccupancyStatus(r.id))})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setS(() {
                      selectedRoom = allRooms.firstWhere((e) => e.id == v);
                      rentCtrl.text =
                          selectedRoom.defaultRent.toStringAsFixed(0);
                      depCtrl.text =
                          selectedRoom.defaultDeposit.toStringAsFixed(0);
                    });
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: nameCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Full Name *'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      key: const Key('load_contact_tenant_btn'),
                      onPressed: () async {
                        final picked = await LocalIo.pickPhoneContact();
                        if (picked == null || !ctx.mounted) return;
                        setS(() {
                          if (picked.name.isNotEmpty) {
                            nameCtrl.text = picked.name;
                          }
                          if (picked.phone.isNotEmpty) {
                            phoneCtrl.text = picked.phone;
                          }
                        });
                      },
                      icon: const Icon(Icons.contacts_outlined, size: 17),
                      label: const Text('Load from Contacts'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone *'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: joinCtrl,
                        onChanged: (_) => setS(syncDueDayFromJoinDate),
                        decoration: InputDecoration(
                          labelText: 'Move-In Date (YYYY-MM-DD)',
                          suffixIcon: IconButton(
                            tooltip: 'Pick Move-In Date',
                            icon: const Icon(Icons.calendar_today, size: 17),
                            onPressed: () async {
                              final initial = DateTime.tryParse(
                                      joinCtrl.text.trim()) ??
                                  DateTime.now();
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: initial,
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2035),
                              );
                              if (picked == null || !ctx.mounted) return;
                              setS(() {
                                joinCtrl.text = formatIsoDate(picked);
                                syncDueDayFromJoinDate();
                              });
                            },
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: dueDayCtrl,
                        keyboardType: TextInputType.number,
                        onChanged: (_) => setS(() => dueDayOverridden = true),
                        decoration: const InputDecoration(
                          labelText: 'Due Day (1-31)',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'First rent cycle due: ${shortDate(firstDuePreview)} (repeats on ${ordinalDay(previewDueDay)} monthly, clamps for short months)',
                  style: const TextStyle(fontSize: 11, color: AppTheme.slate),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: gender,
                        decoration:
                            const InputDecoration(labelText: 'Gender'),
                        items: const ['Male', 'Female', 'Other']
                            .map((e) =>
                                DropdownMenuItem(value: e, child: Text(e)))
                            .toList(),
                        onChanged: (v) => setS(() => gender = v ?? gender),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: foodPref,
                        decoration: const InputDecoration(labelText: 'Food'),
                        items: const ['Veg', 'Non-Veg', 'Jain', 'Eggetarian']
                            .map((e) =>
                                DropdownMenuItem(value: e, child: Text(e)))
                            .toList(),
                        onChanged: (v) =>
                            setS(() => foodPref = v ?? foodPref),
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
                            labelText: 'Monthly Rent (₹)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: depCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Security Deposit (₹)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: occupation,
                        decoration:
                            const InputDecoration(labelText: 'Occupation'),
                        items: const ['Working', 'Student', 'Other']
                            .map((e) =>
                                DropdownMenuItem(value: e, child: Text(e)))
                            .toList(),
                        onChanged: (v) =>
                            setS(() => occupation = v ?? occupation),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: orgCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Company / College'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: guardianNameCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Guardian Name'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: guardianPhoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration: const InputDecoration(
                            labelText: 'Guardian Phone'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: addrCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Permanent Address'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: kycType,
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'ID Type (Local)'),
                        items: const [
                          'Aadhaar (Last 4/Ref)',
                          'PAN',
                          'Voter ID',
                          'Passport',
                          'College/Office ID'
                        ]
                            .map((e) => DropdownMenuItem(
                                value: e,
                                child: Text(e,
                                    overflow: TextOverflow.ellipsis)))
                            .toList(),
                        onChanged: (v) => setS(() => kycType = v ?? kycType),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: kycNoCtrl,
                        decoration: const InputDecoration(
                            labelText: 'ID Ref / Last 4'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Food included in rent'),
                  value: foodIncluded,
                  onChanged: (v) => setS(() => foodIncluded = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                      'Create first rent cycle due (${shortDate(firstDuePreview)})'),
                  value: genFirstRent,
                  onChanged: (v) => setS(() => genFirstRent = v),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      if (nameCtrl.text.trim().isEmpty ||
                          phoneCtrl.text.trim().isEmpty) {
                        return;
                      }
                      final prop =
                          store.propertyById(selectedRoom.propertyId);
                      final join = joinCtrl.text.trim().isEmpty
                          ? todayIso()
                          : joinCtrl.text.trim();
                      final dueDay = (int.tryParse(dueDayCtrl.text.trim()) ??
                              dayOfMonthFromIso(join))
                          .clamp(1, 31);
                      final endDt =
                          (DateTime.tryParse(join) ?? DateTime.now())
                              .add(const Duration(days: 330));
                      final endIso = formatIsoDate(endDt);

                      final tenant = Tenant(
                        id: newId('ten'),
                        propertyId: selectedRoom.propertyId,
                        roomId: selectedRoom.id,
                        bedId: (preselectedBedId != null &&
                                store.bedById(preselectedBedId)?.roomId ==
                                    selectedRoom.id)
                            ? preselectedBedId
                            : '',
                        fullName: nameCtrl.text.trim(),
                        phone: phoneCtrl.text.trim(),
                        email: emailCtrl.text.trim(),
                        gender: gender,
                        occupation: occupation,
                        organization: orgCtrl.text.trim(),
                        foodPref: foodPref,
                        guardianName: guardianNameCtrl.text.trim(),
                        guardianPhone: guardianPhoneCtrl.text.trim(),
                        permanentAddress: addrCtrl.text.trim(),
                        joinDate: join,
                        rentCycleDay: dueDay,
                        monthlyRent: double.tryParse(rentCtrl.text) ??
                            selectedRoom.defaultRent,
                        securityDeposit: double.tryParse(depCtrl.text) ??
                            selectedRoom.defaultDeposit,
                        foodIncluded: foodIncluded,
                        lockInMonths: prop?.defaultLockInMonths ?? 3,
                        noticeDays: prop?.defaultNoticeDays ?? 30,
                        agreementStartDate: join,
                        agreementEndDate: endIso,
                        kycDocs: kycNoCtrl.text.trim().isEmpty
                            ? []
                            : [
                                KycDocument(
                                  id: newId('kyc'),
                                  docType: kycType,
                                  docNumber: kycNoCtrl.text.trim(),
                                  status: 'pending',
                                )
                              ],
                      );

                      store.addTenant(
                        tenant,
                        generateFirstMonthRent: genFirstRent,
                        tokenPaid: fromBooking?.tokenAmount ?? 0,
                        convertBookingId: fromBooking?.id,
                        convertLeadId: fromLead?.id,
                      );
                      Navigator.pop(ctx);
                      showSnack(context, '${tenant.fullName} checked in!');
                    },
                    icon: const Icon(Icons.check),
                    label: const Text('Complete Check-In'),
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
