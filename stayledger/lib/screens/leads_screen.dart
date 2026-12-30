import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/app_store.dart';
import '../services/local_io.dart';
import '../widgets/common.dart';
import 'people_screen.dart';

class LeadsScreen extends StatefulWidget {
  final AppStore store;
  const LeadsScreen({super.key, required this.store});

  @override
  State<LeadsScreen> createState() => _LeadsScreenState();
}

class _LeadsScreenState extends State<LeadsScreen> {
  String _stage = 'all';
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final q = _searchCtrl.text.trim().toLowerCase();
        final leads = store.visibleLeads.where((l) {
          if (_stage != 'all' && l.status != _stage) return false;
          if (q.isNotEmpty) {
            final hay = '${l.name} ${l.phone} ${l.source} ${l.notes}'.toLowerCase();
            if (!hay.contains(q)) return false;
          }
          return true;
        }).toList();
        return Scaffold(
          appBar: AppBar(title: const Text('Leads & Enquiries')),
          body: Column(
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
                        hintText: 'Search leads by name, phone, or notes...',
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
                            ('new', 'New'),
                            ('visited', 'Visited'),
                            ('follow_up', 'Follow-Up'),
                            ('booked', 'Booked'),
                            ('converted', 'Converted'),
                            ('lost', 'Lost'),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(s.$2,
                                    style: const TextStyle(fontSize: 12)),
                                selected: _stage == s.$1,
                                onSelected: (_) => setState(() => _stage = s.$1),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: leads.isEmpty
                    ? EmptyState(
                        icon: Icons.person_search_outlined,
                        title: 'No leads match',
                        subtitle:
                            'Capture walk-in or call enquiries to fill vacant rooms.',
                        buttonLabel: 'Add Lead',
                        onPressed: () => _showLeadDialog(context, store),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 88),
                        itemCount: leads.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (ctx, i) {
                          final l = leads[i];
                          return Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(l.name,
                                            style: const TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w700)),
                                      ),
                                      PopupMenuButton<String>(
                                        onSelected: (v) =>
                                            store.updateLeadStatus(l.id, v),
                                        itemBuilder: (_) => const [
                                          PopupMenuItem(
                                              value: 'new', child: Text('New')),
                                          PopupMenuItem(
                                              value: 'visited',
                                              child: Text('Visited')),
                                          PopupMenuItem(
                                              value: 'follow_up',
                                              child: Text('Follow-Up')),
                                          PopupMenuItem(
                                              value: 'booked',
                                              child: Text('Booked')),
                                          PopupMenuItem(
                                              value: 'lost',
                                              child: Text('Lost')),
                                        ],
                                        child: StatusBadge(
                                          label: l.status
                                              .replaceAll('_', ' ')
                                              .toUpperCase(),
                                          color: statusColor(l.status),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${l.phone} • ${l.source} • ${l.sharingPref} • Budget ${fmtMoney(l.budget)}',
                                    style: const TextStyle(
                                        fontSize: 12, color: AppTheme.slate),
                                  ),
                                  Text(
                                    '${store.propertyName(l.propertyId)}'
                                    '${l.followUpDate.isNotEmpty ? ' • Follow-up: ${shortDate(l.followUpDate)}' : ''}',
                                    style: const TextStyle(
                                        fontSize: 12, color: AppTheme.slate),
                                  ),
                                  if (l.notes.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(l.notes,
                                        style: const TextStyle(fontSize: 12)),
                                  ],
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      if (l.status != 'converted' &&
                                          l.status != 'lost')
                                        FilledButton.tonalIcon(
                                          onPressed: () =>
                                              showTenantOnboardingSheet(
                                            context,
                                            store,
                                            fromLead: l,
                                          ),
                                          icon: const Icon(Icons.person_add,
                                              size: 16),
                                          label:
                                              const Text('Convert to Tenant'),
                                        ),
                                      IconButton(
                                        tooltip: 'Edit Lead',
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(Icons.edit_outlined,
                                            size: 19),
                                        onPressed: () => _showLeadDialog(
                                            context, store,
                                            existing: l),
                                      ),
                                      IconButton(
                                        tooltip: 'Delete Lead',
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(Icons.delete_outline,
                                            size: 19, color: AppTheme.danger),
                                        onPressed: () async {
                                          final ok = await showConfirmDialog(
                                            context,
                                            title: 'Delete Lead?',
                                            message:
                                                'Remove enquiry for "${l.name}"?',
                                            confirmLabel: 'Delete',
                                            destructive: true,
                                          );
                                          if (ok) store.deleteLead(l.id);
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _showLeadDialog(context, store),
            icon: const Icon(Icons.add),
            label: const Text('Add Lead'),
          ),
        );
      },
    );
  }

  void _showLeadDialog(BuildContext context, AppStore store, {Lead? existing}) {
    if (store.data.properties.isEmpty) {
      showSnack(context, 'Add a property first', isError: true);
      return;
    }
    String propId = existing?.propertyId ??
        store.selectedPropertyId ??
        store.data.properties.first.id;
    String source = existing?.source ?? 'Walk-in';
    String sharing = existing?.sharingPref ?? 'Double';
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final phoneCtrl = TextEditingController(text: existing?.phone ?? '');
    final budgetCtrl = TextEditingController(
        text: (existing?.budget ?? 8500).toStringAsFixed(0));
    final followCtrl =
        TextEditingController(text: existing?.followUpDate ?? todayIso());
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title:
              Text(existing == null ? 'New Enquiry / Lead' : 'Edit Lead'),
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
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const Key('load_contact_lead_btn'),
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
                ),
                const SizedBox(height: 4),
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
                        initialValue: source,
                        decoration: const InputDecoration(labelText: 'Source'),
                        items: const [
                          'Walk-in',
                          'Call',
                          'Referral',
                          'Poster',
                          'Other'
                        ]
                            .map((e) =>
                                DropdownMenuItem(value: e, child: Text(e)))
                            .toList(),
                        onChanged: (v) => setS(() => source = v ?? source),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: kRoomTypes.contains(sharing)
                            ? sharing
                            : kRoomTypes.first,
                        decoration:
                            const InputDecoration(labelText: 'Room Type'),
                        items: kRoomTypes
                            .map((e) =>
                                DropdownMenuItem(value: e, child: Text(e)))
                            .toList(),
                        onChanged: (v) => setS(() => sharing = v ?? sharing),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                          controller: budgetCtrl,
                          keyboardType: TextInputType.number,
                          decoration:
                              const InputDecoration(labelText: 'Budget (₹)')),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                          controller: followCtrl,
                          decoration: const InputDecoration(
                              labelText: 'Follow-Up Date')),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(labelText: 'Notes')),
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
                store.saveLead(Lead(
                  id: existing?.id ?? newId('ld'),
                  propertyId: propId,
                  name: nameCtrl.text.trim(),
                  phone: phoneCtrl.text.trim(),
                  source: source,
                  sharingPref: sharing,
                  budget: double.tryParse(budgetCtrl.text) ?? 0,
                  status: existing?.status ?? 'new',
                  expectedMoveIn: existing?.expectedMoveIn ?? '',
                  assignedStaffId: existing?.assignedStaffId,
                  followUpDate: followCtrl.text.trim(),
                  notes: notesCtrl.text.trim(),
                  createdAt: existing?.createdAt ?? todayIso(),
                ));
                Navigator.pop(ctx);
                showSnack(context,
                    existing == null ? 'Lead saved' : 'Lead updated');
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
