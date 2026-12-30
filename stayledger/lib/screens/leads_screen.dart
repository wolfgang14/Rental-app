import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/app_store.dart';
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

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final leads = store.visibleLeads
            .where((l) => _stage == 'all' || l.status == _stage)
            .toList();
        return Scaffold(
          appBar: AppBar(title: const Text('Leads & Enquiries')),
          body: Column(
            children: [
              Container(
                color: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: SingleChildScrollView(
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
                            label: Text(s.$2, style: const TextStyle(fontSize: 12)),
                            selected: _stage == s.$1,
                            onSelected: (_) => setState(() => _stage = s.$1),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: leads.isEmpty
                    ? EmptyState(
                        icon: Icons.person_search_outlined,
                        title: 'No leads in this stage',
                        subtitle:
                            'Capture walk-in or call enquiries to fill vacant beds.',
                        buttonLabel: 'Add Lead',
                        onPressed: () => _showAddLeadDialog(context, store),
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
                                  if (l.status != 'converted' &&
                                      l.status != 'lost') ...[
                                    const SizedBox(height: 8),
                                    FilledButton.tonalIcon(
                                      onPressed: () =>
                                          showTenantOnboardingSheet(
                                        context,
                                        store,
                                        fromLead: l,
                                      ),
                                      icon: const Icon(Icons.person_add, size: 16),
                                      label: const Text('Convert to Tenant'),
                                    ),
                                  ],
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
            onPressed: () => _showAddLeadDialog(context, store),
            icon: const Icon(Icons.add),
            label: const Text('Add Lead'),
          ),
        );
      },
    );
  }

  void _showAddLeadDialog(BuildContext context, AppStore store) {
    if (store.data.properties.isEmpty) {
      showSnack(context, 'Add a property first', isError: true);
      return;
    }
    String propId = store.selectedPropertyId ?? store.data.properties.first.id;
    String source = 'Walk-in';
    String sharing = 'Double';
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final budgetCtrl = TextEditingController(text: '8500');
    final followCtrl = TextEditingController(text: todayIso());
    final notesCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('New Enquiry / Lead'),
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
                  initialValue: propId,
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
                        initialValue: sharing,
                        decoration: const InputDecoration(labelText: 'Sharing'),
                        items: const ['Single', 'Double', 'Triple', 'Quad', 'Flat']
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
                  id: newId('ld'),
                  propertyId: propId,
                  name: nameCtrl.text.trim(),
                  phone: phoneCtrl.text.trim(),
                  source: source,
                  sharingPref: sharing,
                  budget: double.tryParse(budgetCtrl.text) ?? 0,
                  followUpDate: followCtrl.text.trim(),
                  notes: notesCtrl.text.trim(),
                  createdAt: todayIso(),
                ));
                Navigator.pop(ctx);
                showSnack(context, 'Lead saved');
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
