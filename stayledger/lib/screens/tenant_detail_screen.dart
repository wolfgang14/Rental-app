import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/app_store.dart';
import '../services/local_io.dart';
import '../widgets/common.dart';
import 'money_screen.dart';

class TenantDetailScreen extends StatelessWidget {
  final AppStore store;
  final String tenantId;

  const TenantDetailScreen({
    super.key,
    required this.store,
    required this.tenantId,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final t = store.tenantById(tenantId);
        if (t == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Tenant')),
            body: const Center(child: Text('Tenant not found.')),
          );
        }
        final pending = store.pendingForTenant(t.id);
        final dues = store.data.dues.where((d) => d.tenantId == t.id).toList();
        final payments =
            store.data.payments.where((p) => p.tenantId == t.id).toList();

        return Scaffold(
          appBar: AppBar(
            title: Text(t.fullName),
            actions: [
              IconButton(
                tooltip: 'Edit Profile',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => _showEditProfileDialog(context, t),
              ),
              IconButton(
                tooltip: 'Preview Tenant Self-View Mode',
                icon: const Icon(Icons.smartphone_outlined),
                onPressed: () {
                  store.enterTenantMode(t.id);
                  Navigator.pop(context);
                },
              ),
              IconButton(
                tooltip: 'Copy Payment Reminder',
                icon: const Icon(Icons.copy_all_outlined),
                onPressed: () {
                  final text = store.buildReminderText(t);
                  Clipboard.setData(ClipboardData(text: text));
                  showSnack(context,
                      'Reminder copied! Share manually (no auto online send).');
                },
              ),
              IconButton(
                tooltip: 'Delete Tenant',
                icon: const Icon(Icons.delete_outline, color: AppTheme.danger),
                onPressed: () async {
                  final ok = await showConfirmDialog(
                    context,
                    title: 'Delete ${t.fullName}?',
                    message:
                        'Releases their room and deletes their dues, receipts, attendance, gate logs, and vehicles.',
                    confirmLabel: 'Delete',
                    destructive: true,
                  );
                  if (ok) {
                    store.deleteTenant(t.id);
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 28),
            children: [
              // Profile Summary Card
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 26,
                            backgroundColor:
                                statusColor(t.status).withValues(alpha: 0.14),
                            child: Text(
                              t.fullName.substring(0, 1).toUpperCase(),
                              style: TextStyle(
                                fontSize: 20,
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
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800)),
                                Text(
                                    '${store.propertyName(t.propertyId)} • ${store.roomLabel(t.roomId)}',
                                    style: const TextStyle(
                                        fontSize: 13, color: AppTheme.slate)),
                                Text('${t.phone} • ${t.occupation}',
                                    style: const TextStyle(
                                        fontSize: 12, color: AppTheme.slate)),
                              ],
                            ),
                          ),
                          StatusBadge(
                            label: t.status.toUpperCase(),
                            color: statusColor(t.status),
                          ),
                        ],
                      ),
                      const Divider(height: 22),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _statCol('Monthly Rent', fmtMoney(t.monthlyRent),
                              AppTheme.primary),
                          _statCol('Deposit Held', fmtMoney(t.securityDeposit),
                              AppTheme.secondary),
                          _statCol(
                            'Pending Dues',
                            fmtMoney(pending),
                            pending > 0 ? AppTheme.danger : AppTheme.success,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _statCol('Move-In', shortDate(t.joinDate),
                              AppTheme.slate),
                          _statCol('Due Day', ordinalDay(t.effectiveDueDay),
                              AppTheme.primary),
                          _statCol(
                            'Next Due',
                            shortDate(store.nextDueDateForTenant(t)),
                            AppTheme.warning,
                          ),
                        ],
                      ),
                      if (t.status == 'notice') ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.warning.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Under Notice since ${shortDate(t.noticeDate ?? '')} • '
                            'Expected Exit: ${shortDate(t.expectedMoveOutDate ?? '')}\n'
                            'Local Key Handover PIN: ${t.keyHandoverPin}',
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),

              // Quick Lifecycle Actions
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (t.status == 'active' || t.status == 'notice') ...[
                    FilledButton.icon(
                      onPressed: () => showCollectPaymentSheet(context, store,
                          preselectedTenantId: t.id),
                      icon: const Icon(Icons.currency_rupee, size: 17),
                      label: const Text('Collect Rent'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _showTransferBedDialog(context, t),
                      icon: const Icon(Icons.swap_horiz, size: 17),
                      label: const Text('Transfer Room'),
                    ),
                    if (t.status == 'active')
                      OutlinedButton.icon(
                        onPressed: () => _showNoticeDialog(context, t),
                        icon: const Icon(Icons.logout, size: 17),
                        label: const Text('Raise Notice'),
                      ),
                    if (t.status == 'notice')
                      OutlinedButton.icon(
                        onPressed: () {
                          store.extendTenantStay(
                              t.id,
                              DateTime.now()
                                  .add(const Duration(days: 180))
                                  .toIso8601String()
                                  .substring(0, 10));
                          showSnack(context, 'Stay extended; room back to Occupied');
                        },
                        icon: const Icon(Icons.event_repeat, size: 17),
                        label: const Text('Extend Stay'),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => _showMoveOutDialog(context, t, pending),
                      icon: const Icon(Icons.calculate_outlined, size: 17),
                      label: const Text('Move-Out & Settle'),
                    ),
                  ],
                  OutlinedButton.icon(
                    onPressed: () => _showAgreementSheet(context, t),
                    icon: const Icon(Icons.description_outlined, size: 17),
                    label: const Text('Agreement'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      store.toggleBlacklist(t.id,
                          reason: 'Manually toggled from profile');
                      showSnack(context, 'Blacklist status updated');
                    },
                    icon: Icon(
                      t.status == 'blacklisted'
                          ? Icons.check_circle_outline
                          : Icons.block,
                      size: 17,
                      color: AppTheme.danger,
                    ),
                    label: Text(t.status == 'blacklisted'
                        ? 'Remove Blacklist'
                        : 'Blacklist'),
                  ),
                ],
              ),

              // KYC & Police Verification Vault (Strictly Local)
              SectionHeader(
                title: 'Offline KYC & Police Verification',
                actionLabel: 'Add Doc',
                onAction: () => _showAddKycDialog(context, t),
              ),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text('Police Verification',
                                style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                          DropdownButton<String>(
                            value: t.policeVerificationStatus,
                            underline: const SizedBox.shrink(),
                            items: const [
                              DropdownMenuItem(
                                  value: 'not_started',
                                  child: Text('Not Started')),
                              DropdownMenuItem(
                                  value: 'submitted', child: Text('Submitted')),
                              DropdownMenuItem(
                                  value: 'verified', child: Text('Verified')),
                            ],
                            onChanged: (v) {
                              if (v == null) return;
                              t.policeVerificationStatus = v;
                              store.updateTenant(t);
                            },
                          ),
                        ],
                      ),
                      const Divider(),
                      if (t.kycDocs.isEmpty)
                        const Text(
                          'No ID documents recorded yet. Stored strictly on this device.',
                          style:
                              TextStyle(fontSize: 12.5, color: AppTheme.slate),
                        )
                      else
                        for (final doc in t.kycDocs)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.badge_outlined,
                                color: statusColor(doc.status)),
                            title: Text('${doc.docType}: ${doc.docNumber}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            subtitle: Text(doc.fileName.isNotEmpty
                                ? 'Local file: ${doc.fileName}'
                                : 'No file attached (tap to verify)'),
                            trailing: PopupMenuButton<String>(
                              onSelected: (v) {
                                doc.status = v;
                                if (v == 'verified') doc.verifiedAt = todayIso();
                                store.updateTenant(t);
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                    value: 'verified',
                                    child: Text('Mark Verified')),
                                PopupMenuItem(
                                    value: 'pending',
                                    child: Text('Mark Pending')),
                                PopupMenuItem(
                                    value: 'rejected',
                                    child: Text('Mark Rejected')),
                              ],
                              child: StatusBadge(
                                  label: doc.status,
                                  color: statusColor(doc.status)),
                            ),
                          ),
                    ],
                  ),
                ),
              ),

              // Personal & Guardian Info
              const SectionHeader(title: 'Personal & Guardian Details'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      _infoRow('Organization', t.organization),
                      _infoRow('Food Pref',
                          '${t.foodPref} (${t.foodIncluded ? 'Included' : 'Excluded'})'),
                      _infoRow('Move-In Date', shortDate(t.joinDate)),
                      _infoRow('Monthly Due Day',
                          '${ordinalDay(t.effectiveDueDay)} of every month'),
                      _infoRow('Agreement End', shortDate(t.agreementEndDate)),
                      _infoRow('Guardian',
                          '${t.guardianName} ${t.guardianPhone.isNotEmpty ? '(${t.guardianPhone})' : ''}'),
                      _infoRow('Address', t.permanentAddress),
                      if (t.transferHistory.isNotEmpty)
                        _infoRow('Transfers', t.transferHistory.join('\n')),
                    ],
                  ),
                ),
              ),

              // Dues
              const SectionHeader(title: 'Dues Ledger'),
              if (dues.isEmpty)
                const Card(
                    child: Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('No dues recorded.')))
              else
                Card(
                  child: Column(
                    children: [
                      for (var i = 0; i < dues.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        ListTile(
                          dense: true,
                          title: Text(dues[i].title,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                              'Due ${shortDate(dues[i].dueDate)} • Paid ${fmtMoney(dues[i].paidAmount)}'),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(fmtMoney(dues[i].balance),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800)),
                              StatusBadge(
                                label: dues[i].statusAt(todayIso()),
                                color:
                                    statusColor(dues[i].statusAt(todayIso())),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

              // Payments
              const SectionHeader(title: 'Payment Receipts'),
              if (payments.isEmpty)
                const Card(
                    child: Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('No payments recorded yet.')))
              else
                Card(
                  child: Column(
                    children: [
                      for (var i = 0; i < payments.length; i++) ...[
                        if (i > 0) const Divider(height: 1),
                        ListTile(
                          dense: true,
                          title: Text(
                              '${payments[i].receiptNo} — ${fmtMoney(payments[i].amount)}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(
                              '${shortDate(payments[i].paidDate)} • ${payments[i].mode}'
                              '${payments[i].utrRef.isNotEmpty ? ' • ${payments[i].utrRef}' : ''}'),
                          trailing: IconButton(
                            icon: const Icon(Icons.print_outlined),
                            onPressed: () {
                              final txt = store.buildReceiptText(payments[i]);
                              showReceiptDialog(context, payments[i].receiptNo, txt);
                            },
                          ),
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

  Widget _statCol(String label, String value, Color color) => Column(
        children: [
          Text(value,
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800, color: color)),
          const SizedBox(height: 2),
          Text(label,
              style: const TextStyle(fontSize: 11, color: AppTheme.slate)),
        ],
      );

  Widget _infoRow(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
                width: 110,
                child: Text(k,
                    style: const TextStyle(
                        fontSize: 12.5, color: AppTheme.slate))),
            Expanded(
                child: Text(v.isEmpty ? '—' : v,
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w600))),
          ],
        ),
      );

  void _showAddKycDialog(BuildContext context, Tenant t) {
    String docType = 'Aadhaar (Last 4/Ref)';
    final numCtrl = TextEditingController();
    String localPath = '';
    String fileName = '';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Offline KYC Document'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: docType,
                decoration: const InputDecoration(labelText: 'Document Type'),
                items: const [
                  'Aadhaar (Last 4/Ref)',
                  'PAN',
                  'Voter ID',
                  'Passport',
                  'College/Office ID',
                ]
                    .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                    .toList(),
                onChanged: (v) => setS(() => docType = v ?? docType),
              ),
              const SizedBox(height: 8),
              TextField(
                  controller: numCtrl,
                  decoration: const InputDecoration(
                      labelText: 'ID Reference / Last 4 Digits')),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await LocalIo.pickAttachment('kyc_${t.id}');
                  if (picked != null) {
                    setS(() {
                      localPath = picked.path;
                      fileName = picked.name;
                    });
                  }
                },
                icon: const Icon(Icons.attach_file),
                label: Text(fileName.isEmpty
                    ? 'Attach Local Photo / PDF'
                    : fileName),
              ),
              const SizedBox(height: 4),
              const Text(
                'Copied only into private on-device storage.',
                style: TextStyle(fontSize: 11, color: AppTheme.slate),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (numCtrl.text.trim().isEmpty && fileName.isEmpty) return;
                t.kycDocs.add(KycDocument(
                  id: newId('kyc'),
                  docType: docType,
                  docNumber: numCtrl.text.trim(),
                  localPath: localPath,
                  fileName: fileName,
                ));
                store.updateTenant(t);
                Navigator.pop(ctx);
                showSnack(context, 'KYC document saved locally');
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  void _showTransferBedDialog(BuildContext context, Tenant t) {
    final targetRooms = store.data.rooms.where((r) => r.id != t.roomId).toList()
      ..sort((a, b) {
        final p = a.propertyId.compareTo(b.propertyId);
        if (p != 0) return p;
        final f = a.floor.compareTo(b.floor);
        if (f != 0) return f;
        return a.roomNumber.compareTo(b.roomNumber);
      });
    if (targetRooms.isEmpty) {
      showSnack(context, 'No other rooms available to transfer into',
          isError: true);
      return;
    }
    String selected = targetRooms.first.id;
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Transfer Room'),
          content: DropdownButtonFormField<String>(
            initialValue: selected,
            items: [
              for (final r in targetRooms)
                DropdownMenuItem(
                  value: r.id,
                  child: Text(
                      '${store.propertyName(r.propertyId)} • Rm ${r.roomNumber} (${bedStatusLabel(store.roomOccupancyStatus(r.id))})'),
                )
            ],
            onChanged: (v) => setS(() => selected = v ?? selected),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                store.transferTenantRoom(t.id, selected);
                Navigator.pop(ctx);
                showSnack(context, 'Tenant transferred successfully');
              },
              child: const Text('Transfer'),
            ),
          ],
        ),
      ),
    );
  }

  void _showNoticeDialog(BuildContext context, Tenant t) {
    final defaultExit = DateTime.now()
        .add(Duration(days: t.noticeDays))
        .toIso8601String()
        .substring(0, 10);
    final dateCtrl = TextEditingController(text: defaultExit);
    final reasonCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Raise Notice / Move-Out'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: dateCtrl,
                decoration: const InputDecoration(
                    labelText: 'Expected Move-Out (YYYY-MM-DD)')),
            const SizedBox(height: 8),
            TextField(
                controller: reasonCtrl,
                decoration: const InputDecoration(labelText: 'Reason')),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              store.putTenantOnNotice(t.id,
                  expectedMoveOutDate: dateCtrl.text.trim(),
                  reason: reasonCtrl.text.trim());
              Navigator.pop(ctx);
              showSnack(context, 'Tenant marked under notice');
            },
            child: const Text('Confirm Notice'),
          ),
        ],
      ),
    );
  }

  void _showMoveOutDialog(BuildContext context, Tenant t, double pendingDues) {
    final rentCtrl =
        TextEditingController(text: pendingDues.toStringAsFixed(0));
    final utilCtrl = TextEditingController(text: '0');
    final dmgCtrl = TextEditingController(text: '0');
    final noticeCtrl = TextEditingController(text: '0');
    final pinCtrl = TextEditingController(text: t.keyHandoverPin);
    final notesCtrl = TextEditingController();
    bool blacklist = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final unpaidRent = double.tryParse(rentCtrl.text) ?? 0;
          final unpaidUtil = double.tryParse(utilCtrl.text) ?? 0;
          final damage = double.tryParse(dmgCtrl.text) ?? 0;
          final noticeShort = double.tryParse(noticeCtrl.text) ?? 0;
          final refund = t.securityDeposit -
              (unpaidRent + unpaidUtil + damage + noticeShort);

          return AlertDialog(
            title: const Text('Move-Out & Deposit Settlement'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Security Deposit Held: ${fmtMoney(t.securityDeposit)}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  TextField(
                      controller: rentCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setS(() {}),
                      decoration: const InputDecoration(
                          labelText: 'Less: Unpaid Rent/Dues (₹)')),
                  const SizedBox(height: 8),
                  TextField(
                      controller: utilCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setS(() {}),
                      decoration: const InputDecoration(
                          labelText: 'Less: Unpaid Electricity (₹)')),
                  const SizedBox(height: 8),
                  TextField(
                      controller: dmgCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setS(() {}),
                      decoration: const InputDecoration(
                          labelText: 'Less: Damages / Repairs (₹)')),
                  const SizedBox(height: 8),
                  TextField(
                      controller: noticeCtrl,
                      keyboardType: TextInputType.number,
                      onChanged: (_) => setS(() {}),
                      decoration: const InputDecoration(
                          labelText: 'Less: Notice Shortfall (₹)')),
                  const SizedBox(height: 8),
                  TextField(
                      controller: pinCtrl,
                      decoration: InputDecoration(
                          labelText:
                              'Key Handover PIN${t.keyHandoverPin.isNotEmpty ? ' (${t.keyHandoverPin})' : ''}')),
                  const SizedBox(height: 8),
                  TextField(
                      controller: notesCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Inspection / Settlement Notes')),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: blacklist,
                    onChanged: (v) => setS(() => blacklist = v ?? false),
                    title: const Text('Blacklist tenant',
                        style: TextStyle(fontSize: 13)),
                  ),
                  const Divider(),
                  Text(
                    refund >= 0
                        ? 'Refundable to Tenant: ${fmtMoney(refund)}'
                        : 'Balance Due from Tenant: ${fmtMoney(refund.abs())}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: refund >= 0 ? AppTheme.success : AppTheme.danger,
                    ),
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
                  store.completeMoveOut(
                    tenantId: t.id,
                    unpaidRent: unpaidRent,
                    unpaidUtility: unpaidUtil,
                    damageCharge: damage,
                    noticeShortfall: noticeShort,
                    otherDeduction: 0,
                    keyHandoverVerified: t.keyHandoverPin.isEmpty ||
                        pinCtrl.text.trim() == t.keyHandoverPin,
                    blacklist: blacklist,
                    notes: notesCtrl.text.trim(),
                  );
                  Navigator.pop(ctx);
                  showSnack(context, 'Move-out completed; room released');
                },
                child: const Text('Complete Move-Out'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showAgreementSheet(BuildContext context, Tenant t) {
    final text = store.buildAgreementText(t);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave & License Summary'),
        content: SingleChildScrollView(
          child: SelectableText(
            text,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              t.agreementSigned = !t.agreementSigned;
              store.updateTenant(t);
              Navigator.pop(ctx);
              showSnack(
                  context,
                  t.agreementSigned
                      ? 'Agreement marked signed'
                      : 'Marked unsigned');
            },
            child: Text(t.agreementSigned ? 'Mark Unsigned' : 'Mark Signed'),
          ),
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: text));
              showSnack(context, 'Agreement copied to clipboard');
            },
            child: const Text('Copy'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await LocalIo.printDocument(
                title: 'Agreement - ${t.fullName}',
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

  void _showEditProfileDialog(BuildContext context, Tenant t) {
    final nameCtrl = TextEditingController(text: t.fullName);
    final phoneCtrl = TextEditingController(text: t.phone);
    final emailCtrl = TextEditingController(text: t.email);
    final orgCtrl = TextEditingController(text: t.organization);
    final guardianNameCtrl = TextEditingController(text: t.guardianName);
    final guardianPhoneCtrl = TextEditingController(text: t.guardianPhone);
    final addrCtrl = TextEditingController(text: t.permanentAddress);
    final joinCtrl = TextEditingController(text: t.joinDate);
    final dueDayCtrl = TextEditingController(text: '${t.effectiveDueDay}');
    final rentCtrl =
        TextEditingController(text: t.monthlyRent.toStringAsFixed(0));
    final depCtrl =
        TextEditingController(text: t.securityDeposit.toStringAsFixed(0));
    String foodPref = t.foodPref;
    bool foodIncluded = t.foodIncluded;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Edit Tenant Profile'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Full Name')),
                const SizedBox(height: 8),
                TextField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Phone')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: joinCtrl,
                        decoration: const InputDecoration(
                            labelText: 'Move-In Date'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: dueDayCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Due Day (1-31)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                    controller: emailCtrl,
                    decoration: const InputDecoration(labelText: 'Email')),
                const SizedBox(height: 8),
                TextField(
                    controller: orgCtrl,
                    decoration: const InputDecoration(
                        labelText: 'Company / College')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                          controller: rentCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'Monthly Rent (₹)')),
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
                DropdownButtonFormField<String>(
                  initialValue: foodPref,
                  decoration:
                      const InputDecoration(labelText: 'Food Preference'),
                  items: const ['Veg', 'Non-Veg', 'Jain', 'Eggetarian']
                      .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                      .toList(),
                  onChanged: (v) => setS(() => foodPref = v ?? foodPref),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Food included in rent'),
                  value: foodIncluded,
                  onChanged: (v) => setS(() => foodIncluded = v),
                ),
                TextField(
                    controller: guardianNameCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Guardian Name')),
                const SizedBox(height: 8),
                TextField(
                    controller: guardianPhoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration:
                        const InputDecoration(labelText: 'Guardian Phone')),
                const SizedBox(height: 8),
                TextField(
                    controller: addrCtrl,
                    maxLines: 2,
                    decoration:
                        const InputDecoration(labelText: 'Permanent Address')),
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
                t.fullName = nameCtrl.text.trim();
                t.phone = phoneCtrl.text.trim();
                t.email = emailCtrl.text.trim();
                t.organization = orgCtrl.text.trim();
                final nextJoin = joinCtrl.text.trim();
                if (DateTime.tryParse(nextJoin) != null) {
                  t.joinDate = nextJoin;
                }
                t.rentCycleDay = (int.tryParse(dueDayCtrl.text.trim()) ??
                        t.effectiveDueDay)
                    .clamp(1, 31);
                t.monthlyRent =
                    double.tryParse(rentCtrl.text) ?? t.monthlyRent;
                t.securityDeposit =
                    double.tryParse(depCtrl.text) ?? t.securityDeposit;
                t.foodPref = foodPref;
                t.foodIncluded = foodIncluded;
                t.guardianName = guardianNameCtrl.text.trim();
                t.guardianPhone = guardianPhoneCtrl.text.trim();
                t.permanentAddress = addrCtrl.text.trim();
                store.updateTenant(t);
                Navigator.pop(ctx);
                showSnack(context, 'Tenant profile updated');
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
