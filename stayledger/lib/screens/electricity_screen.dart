import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/app_store.dart';
import '../widgets/common.dart';

/// Standalone top-level Electricity tab mirroring the Money/Rent workflow,
/// completely decoupled from rental dues, overdue counts, and collections.
class ElectricityScreen extends StatefulWidget {
  final AppStore store;
  const ElectricityScreen({super.key, required this.store});

  @override
  State<ElectricityScreen> createState() => _ElectricityScreenState();
}

class _ElectricityScreenState extends State<ElectricityScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this);
  int _tabIndex = 0; // 0 = Unpaid/Partial, 1 = Paid, 2 = All Bills

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() {
      if (_tabs.index != _tabIndex && mounted) {
        setState(() => _tabIndex = _tabs.index);
      }
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  List<ElectricityBill> _filteredBills(AppStore store, int tabIdx) {
    final all = store.visibleElectricityBills;
    if (tabIdx == 0) {
      return all.where((b) => b.status != 'paid').toList();
    }
    if (tabIdx == 1) {
      return all.where((b) => b.status == 'paid').toList();
    }
    return all;
  }

  ElectricityBill? _firstPendingBill(AppStore store) {
    final active = _filteredBills(store, _tabIndex);
    final inActive = active.where((b) => b.balance > 0.01).firstOrNull;
    if (inActive != null) return inActive;
    return store.visibleElectricityBills
        .where((b) => b.balance > 0.01)
        .firstOrNull;
  }

  Widget _chargeColumn(String label, double amount) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(fontSize: 10.5, color: AppTheme.slate)),
            Text(fmtMoney(amount),
                style:
                    const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final totalBilled = store.totalElectricityBilled;
    final totalCollected = store.totalElectricityCollected;
    final totalPending = store.totalPendingElectricityDues;
    final unpaidCount =
        store.visibleElectricityBills.where((b) => b.status != 'paid').length;
    final paidCount =
        store.visibleElectricityBills.where((b) => b.status == 'paid').length;
    final allCount = store.visibleElectricityBills.length;

    return SafeArea(
      top: false,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          children: [
            // Summary Header (filterable by Property via AppBar switcher or chips)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _summaryTile(
                          'Billed',
                          fmtMoney(totalBilled),
                          AppTheme.primary,
                          Icons.electric_meter_outlined,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _summaryTile(
                          'Collected',
                          fmtMoney(totalCollected),
                          AppTheme.success,
                          Icons.check_circle_outline,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _summaryTile(
                          'Pending',
                          fmtMoney(totalPending),
                          totalPending > 0 ? AppTheme.warning : AppTheme.slate,
                          Icons.pending_actions_outlined,
                        ),
                      ),
                    ],
                  ),
                  if (store.totalElectricityCredit > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Advance held: ${fmtMoney(store.totalElectricityCredit)}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, color: AppTheme.success),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () =>
                              showRecordElectricityBillSheet(context, store),
                          icon: const Icon(Icons.electric_bolt, size: 17),
                          label: const Text(
                            'Record Reading',
                            style: TextStyle(fontSize: 12.5),
                          ),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        onPressed: () {
                          final target = _firstPendingBill(store);
                          if (target == null) {
                            showSnack(context, 'No pending electricity bills');
                            return;
                          }
                          showCollectElectricitySheet(
                            context,
                            store,
                            initialBill: target,
                          );
                        },
                        icon: const Icon(Icons.payments_outlined, size: 17),
                        label: const Text(
                          'Collect',
                          style: TextStyle(fontSize: 12.5),
                        ),
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Filter Tabs
            Container(
              color: Theme.of(context).colorScheme.surface,
              child: TabBar(
                controller: _tabs,
                tabs: [
                  Tab(text: 'Unpaid / Partial ($unpaidCount)'),
                  Tab(text: 'Paid ($paidCount)'),
                  Tab(text: 'All Bills ($allCount)'),
                ],
              ),
            ),

            // Tab Views
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _billsList(store, _filteredBills(store, 0), 0),
                  _billsList(store, _filteredBills(store, 1), 1),
                  _billsList(store, _filteredBills(store, 2), 2),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryTile(
      String label, String value, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }

  Widget _billsList(
      AppStore store, List<ElectricityBill> bills, int tabIdx) {
    if (bills.isEmpty) {
      return EmptyState(
        icon: Icons.electric_bolt_outlined,
        title: tabIdx == 0
            ? 'No pending electricity bills'
            : (tabIdx == 1 ? 'No paid bills yet' : 'No electricity bills'),
        subtitle:
            'Record a sub-meter reading to generate a standalone electricity bill separate from rent.',
        buttonLabel: 'Record Reading / Create Bill',
        onPressed: () => showRecordElectricityBillSheet(context, store),
      );
    }

    return ListView.separated(
      padding: EdgeInsets.fromLTRB(
          14, 10, 14, MediaQuery.paddingOf(context).bottom + 24),
      itemCount: bills.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final bill = bills[i];
        final room = store.roomById(bill.roomId);
        final tenant =
            bill.tenantId.isEmpty ? null : store.tenantById(bill.tenantId);
        final statusColor = switch (bill.status) {
          'paid' => AppTheme.success,
          'partial' => AppTheme.warning,
          _ => AppTheme.danger,
        };
        final statusLabel = switch (bill.status) {
          'paid' => 'Paid',
          'partial' => 'Partial',
          _ => 'Unpaid',
        };

        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => showElectricityReceiptSheet(context, store, bill),
            child: Padding(
              padding: const EdgeInsets.all(13),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: statusColor.withValues(alpha: 0.14),
                        child: Icon(Icons.electric_meter_outlined,
                            color: statusColor, size: 19),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Rm ${room?.roomNumber ?? '—'}${tenant != null ? ' • ${tenant.fullName}' : ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              '${store.propertyName(bill.propertyId)} • ${shortDate(bill.billingDate)}',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: AppTheme.slate,
                              ),
                            ),
                          ],
                        ),
                      ),
                      StatusBadge(label: statusLabel, color: statusColor),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${bill.previousReading.toStringAsFixed(0)} → ${bill.currentReading.toStringAsFixed(0)} (${bill.unitsConsumed.toStringAsFixed(1)} kWh @ ₹${bill.ratePerUnit.toStringAsFixed(2)})',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.slate,
                          ),
                        ),
                      ),
                      Text(
                        fmtMoney(bill.totalAmount),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _chargeColumn('Electricity', bill.electricityCharge),
                      _chargeColumn('Water', bill.waterCharge),
                      _chargeColumn('Total Due', bill.balance),
                    ],
                  ),
                  if (store.electricityCreditFor(bill) > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Advance ${fmtMoney(store.electricityCreditFor(bill))} will be set off against the next bill',
                      style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.success),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          bill.balance > 0.01
                              ? 'Paid ${fmtMoney(bill.amountPaid)} • Bal ${fmtMoney(bill.balance)} • Due ${shortDate(bill.dueDate)}'
                              : 'Paid in full (${fmtMoney(bill.amountPaid)})',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: bill.balance > 0.01
                                ? statusColor
                                : AppTheme.success,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'View Receipt',
                        icon: const Icon(Icons.receipt_long_outlined, size: 18),
                        onPressed: () =>
                            showElectricityReceiptSheet(context, store, bill),
                      ),
                      if (bill.balance > 0.01)
                        FilledButton.tonal(
                          onPressed: () => showCollectElectricitySheet(
                            context,
                            store,
                            initialBill: bill,
                          ),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          child: const Text('Collect',
                              style: TextStyle(fontSize: 11.5)),
                        ),
                      IconButton(
                        tooltip: 'Delete Bill',
                        icon: const Icon(Icons.delete_outline,
                            size: 18, color: AppTheme.slate),
                        onPressed: () async {
                          final ok = await showConfirmDialog(
                            context,
                            title: 'Delete Electricity Bill?',
                            message:
                                'Remove bill for Rm ${room?.roomNumber ?? ''} (${fmtMoney(bill.totalAmount)}) and its linked electricity payments?',
                            confirmLabel: 'Delete',
                            destructive: true,
                          );
                          if (ok) store.deleteElectricityBill(bill.id);
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Bottom sheet to record a meter reading & create a standalone ElectricityBill.
void showRecordElectricityBillSheet(BuildContext context, AppStore store) {
  if (store.data.properties.isEmpty || store.data.rooms.isEmpty) {
    showSnack(context, 'Add a property and room first', isError: true);
    return;
  }

  String propertyId = store.selectedPropertyId ?? store.data.properties.first.id;
  List<Room> roomsFor(String pid) =>
      store.data.rooms.where((r) => r.propertyId == pid).toList();

  var propRooms = roomsFor(propertyId);
  if (propRooms.isEmpty) {
    propertyId = store.data.rooms.first.propertyId;
    propRooms = roomsFor(propertyId);
  }

  String roomId = propRooms.first.id;
  String tenantId = store.tenantsInRoom(roomId).firstOrNull?.id ?? '';
  final prevCtrl = TextEditingController(
    text: store.lastClosingReadingForRoom(roomId).toStringAsFixed(0),
  );
  final currCtrl = TextEditingController(
    text: store.lastClosingReadingForRoom(roomId).toStringAsFixed(0),
  );
  final rateCtrl = TextEditingController(
    text: '${store.propertyById(propertyId)?.electricityRate ?? 0}',
  );
  final billDateCtrl = TextEditingController(text: todayIso());
  final dueDateCtrl = TextEditingController(
    text: formatIsoDate(DateTime.now().add(const Duration(days: 7))),
  );
  final notesCtrl = TextEditingController();
  final waterCtrl = TextEditingController(text: '0');
  String? validationError;

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final curRooms = roomsFor(propertyId);
        final roomTenants = store.tenantsInRoom(roomId);
        final prevVal = double.tryParse(prevCtrl.text.trim()) ?? 0;
        final currVal = double.tryParse(currCtrl.text.trim()) ?? 0;
        final rateVal = double.tryParse(rateCtrl.text.trim()) ?? 0;
        final isValidReading = currVal >= prevVal;
        final units = isValidReading ? (currVal - prevVal) : 0.0;
        final waterVal = double.tryParse(waterCtrl.text.trim()) ?? 0;
        final totalAmt = units * rateVal + waterVal;

        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              4,
              16,
              MediaQuery.viewInsetsOf(ctx).bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Record Reading / Create Bill',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: propertyId,
                    decoration: const InputDecoration(labelText: 'Property'),
                    items: [
                      for (final p in store.data.properties)
                        DropdownMenuItem(value: p.id, child: Text(p.name)),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      final nextRooms = roomsFor(v);
                      setS(() {
                        propertyId = v;
                        if (nextRooms.isNotEmpty) {
                          roomId = nextRooms.first.id;
                          tenantId =
                              store.tenantsInRoom(roomId).firstOrNull?.id ?? '';
                          final last = store.lastClosingReadingForRoom(roomId);
                          prevCtrl.text = last.toStringAsFixed(0);
                          currCtrl.text = last.toStringAsFixed(0);
                        }
                        rateCtrl.text =
                            '${store.propertyById(v)?.electricityRate ?? 0}';
                        validationError = null;
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  if (curRooms.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue: curRooms.any((r) => r.id == roomId)
                          ? roomId
                          : curRooms.first.id,
                      decoration: const InputDecoration(labelText: 'Room'),
                      items: [
                        for (final rm in curRooms)
                          DropdownMenuItem(
                            value: rm.id,
                            child: Text('Rm ${rm.roomNumber}'),
                          ),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        final last = store.lastClosingReadingForRoom(v);
                        setS(() {
                          roomId = v;
                          tenantId =
                              store.tenantsInRoom(v).firstOrNull?.id ?? '';
                          prevCtrl.text = last.toStringAsFixed(0);
                          currCtrl.text = last.toStringAsFixed(0);
                          validationError = null;
                        });
                      },
                    ),
                  if (roomTenants.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: roomTenants.any((t) => t.id == tenantId)
                          ? tenantId
                          : '',
                      decoration:
                          const InputDecoration(labelText: 'Tenant (Optional)'),
                      items: [
                        const DropdownMenuItem(
                            value: '', child: Text('Room-wide / Shared')),
                        for (final t in roomTenants)
                          DropdownMenuItem(
                              value: t.id, child: Text(t.fullName)),
                      ],
                      onChanged: (v) => setS(() => tenantId = v ?? ''),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: prevCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          onChanged: (_) =>
                              setS(() => validationError = null),
                          decoration: const InputDecoration(
                              labelText: 'Previous Reading'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: currCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          onChanged: (_) =>
                              setS(() => validationError = null),
                          decoration: const InputDecoration(
                              labelText: 'Current Reading'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: rateCtrl,
                    onTap: () => selectIfZero(rateCtrl),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setS(() {}),
                    decoration:
                        const InputDecoration(labelText: 'Rate per Unit (₹)'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: waterCtrl,
                    onTap: () => selectIfZero(waterCtrl),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setS(() => validationError = null),
                    decoration:
                        const InputDecoration(labelText: 'Water Charges (₹)'),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: billDateCtrl,
                          readOnly: true,
                          decoration: InputDecoration(
                            labelText: 'Bill Date',
                            suffixIcon: IconButton(
                              icon:
                                  const Icon(Icons.calendar_today, size: 17),
                              onPressed: () async {
                                final picked = await showDatePicker(
                                  context: ctx,
                                  initialDate:
                                      DateTime.tryParse(billDateCtrl.text) ??
                                          DateTime.now(),
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2035),
                                );
                                if (picked == null || !ctx.mounted) return;
                                setS(() =>
                                    billDateCtrl.text = formatIsoDate(picked));
                              },
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: dueDateCtrl,
                          readOnly: true,
                          decoration: InputDecoration(
                            labelText: 'Due Date',
                            suffixIcon: IconButton(
                              icon:
                                  const Icon(Icons.calendar_today, size: 17),
                              onPressed: () async {
                                final picked = await showDatePicker(
                                  context: ctx,
                                  initialDate:
                                      DateTime.tryParse(dueDateCtrl.text) ??
                                          DateTime.now(),
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2035),
                                );
                                if (picked == null || !ctx.mounted) return;
                                setS(() =>
                                    dueDateCtrl.text = formatIsoDate(picked));
                              },
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Notes (Optional)'),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: (isValidReading
                              ? AppTheme.primary
                              : AppTheme.danger)
                          .withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      isValidReading
                          ? 'Units: ${units.toStringAsFixed(1)} kWh  ×  ₹${rateVal.toStringAsFixed(2)}  +  Water ${fmtMoney(waterVal)}  =  ${fmtMoney(totalAmt)}'
                          : 'Current reading must be ≥ Previous reading',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: isValidReading
                            ? AppTheme.primary
                            : AppTheme.danger,
                      ),
                    ),
                  ),
                  if (validationError != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      validationError!,
                      style: const TextStyle(
                          color: AppTheme.danger, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        if (!isValidReading) {
                          setS(() => validationError =
                              'Current reading cannot be less than previous reading.');
                          return;
                        }
                        if (waterVal < 0) {
                          setS(() => validationError =
                              'Water charges cannot be negative.');
                          return;
                        }
                        if (rateVal <= 0 && (units > 0 || waterVal <= 0)) {
                          setS(() =>
                              validationError = 'Enter a positive rate per unit.');
                          return;
                        }
                        store.addElectricityBill(
                          propertyId: propertyId,
                          roomId: roomId,
                          tenantId: tenantId,
                          previousReading: prevVal,
                          currentReading: currVal,
                          ratePerUnit: rateVal,
                          waterCharge: waterVal,
                          billingDate: billDateCtrl.text.trim(),
                          dueDate: dueDateCtrl.text.trim(),
                          notes: notesCtrl.text.trim(),
                        );
                        Navigator.pop(ctx);
                        showSnack(
                          context,
                          'Bill saved (${fmtMoney(totalAmt)})',
                        );
                      },
                      child: const Text('Save Standalone Electricity Bill'),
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

/// Smart Collect bottom sheet for Electricity Bills with partial/full amount & date picker.
void showCollectElectricitySheet(
  BuildContext context,
  AppStore store, {
  ElectricityBill? initialBill,
}) {
  final pending = store.visibleElectricityBills
      .where((b) => b.balance > 0.01)
      .toList();
  if (pending.isEmpty) {
    showSnack(context, 'No pending electricity bills');
    return;
  }

  String selectedBillId =
      (initialBill != null && pending.any((b) => b.id == initialBill.id))
          ? initialBill.id
          : pending.first.id;
  ElectricityBill currentBill() =>
      pending.firstWhere((b) => b.id == selectedBillId, orElse: () => pending.first);

  final amountCtrl = TextEditingController(
    text: currentBill().balance.toStringAsFixed(0),
  );
  final dateCtrl = TextEditingController(text: todayIso());
  final noteCtrl = TextEditingController();
  String mode = 'UPI (Manual)';

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final bill = currentBill();
        return SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              4,
              16,
              MediaQuery.viewInsetsOf(ctx).bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Collect Electricity Payment',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedBillId,
                    decoration:
                        const InputDecoration(labelText: 'Electricity Bill'),
                    items: [
                      for (final b in pending)
                        DropdownMenuItem(
                          value: b.id,
                          child: Text(
                            'Rm ${store.roomById(b.roomId)?.roomNumber ?? '—'} • Bal ${fmtMoney(b.balance)}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setS(() {
                        selectedBillId = v;
                        amountCtrl.text =
                            currentBill().balance.toStringAsFixed(0);
                      });
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText:
                          'Collection Amount (₹) • Bal ${fmtMoney(bill.balance)}',
                      helperText: 'Any extra is credited to the next bill',
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: dateCtrl,
                          readOnly: true,
                          decoration: InputDecoration(
                            labelText: 'Collection Date',
                            suffixIcon: IconButton(
                              icon:
                                  const Icon(Icons.calendar_today, size: 17),
                              onPressed: () async {
                                final picked = await showDatePicker(
                                  context: ctx,
                                  initialDate:
                                      DateTime.tryParse(dateCtrl.text) ??
                                          DateTime.now(),
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2035),
                                );
                                if (picked == null || !ctx.mounted) return;
                                setS(() =>
                                    dateCtrl.text = formatIsoDate(picked));
                              },
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: mode,
                          decoration: const InputDecoration(labelText: 'Mode'),
                          items: const [
                            DropdownMenuItem(
                                value: 'UPI (Manual)', child: Text('UPI')),
                            DropdownMenuItem(
                                value: 'Cash', child: Text('Cash')),
                            DropdownMenuItem(
                                value: 'Bank/NEFT', child: Text('Bank/NEFT')),
                          ],
                          onChanged: (v) =>
                              setS(() => mode = v ?? 'UPI (Manual)'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Note (Optional)'),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        final amt = double.tryParse(amountCtrl.text.trim()) ?? 0;
                        if (amt <= 0) return;
                        final pay = store.recordElectricityPayment(
                          billId: bill.id,
                          amount: amt,
                          paymentDate: dateCtrl.text.trim(),
                          mode: mode,
                          note: noteCtrl.text.trim(),
                        );
                        Navigator.pop(ctx);
                        if (pay != null) {
                          final advance = store.electricityCreditFor(bill);
                          showSnack(
                            context,
                            advance > 0
                                ? 'Collected ${fmtMoney(amt)} • ${fmtMoney(advance)} held as advance'
                                : 'Collected ${fmtMoney(amt)}',
                          );
                        }
                      },
                      child: const Text('Save Electricity Payment'),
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

/// Modal bottom sheet showing a shareable Electricity Bill / Payment Receipt.
void showElectricityReceiptSheet(
  BuildContext context,
  AppStore store,
  ElectricityBill bill,
) {
  final receiptText = store.buildElectricityReceiptText(bill);
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Electricity Bill / Receipt',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(ctx).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SelectableText(
                  receiptText,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11.5),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: receiptText));
                        Navigator.pop(ctx);
                        showSnack(context, 'Electricity receipt copied');
                      },
                      icon: const Icon(Icons.copy, size: 17),
                      label: const Text('Copy / Share'),
                    ),
                  ),
                  if (bill.balance > 0.01) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () {
                          Navigator.pop(ctx);
                          showCollectElectricitySheet(
                            context,
                            store,
                            initialBill: bill,
                          );
                        },
                        icon: const Icon(Icons.payments_outlined, size: 17),
                        label: const Text('Collect'),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
