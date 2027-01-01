import 'package:material_ui/material_ui.dart';

import '../services/app_store.dart';
import '../services/local_io.dart';
import '../widgets/cloud_backup_card.dart';
import '../widgets/common.dart';
import 'rooms_screen.dart';

class SettingsPrivacyScreen extends StatefulWidget {
  final AppStore store;
  const SettingsPrivacyScreen({super.key, required this.store});

  @override
  State<SettingsPrivacyScreen> createState() => _SettingsPrivacyScreenState();
}

class _SettingsPrivacyScreenState extends State<SettingsPrivacyScreen> {
  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final store = widget.store;
        return Scaffold(
          appBar: AppBar(title: const Text('Settings')),
          body: ListView(
            padding: EdgeInsets.fromLTRB(
                14, 10, 14, MediaQuery.paddingOf(context).bottom + 24),
            children: [
              const SectionHeader(title: 'Cloud Backup'),
              CloudBackupCard(store: store),
              const SizedBox(height: 10),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.download_outlined,
                          color: AppTheme.primary),
                      title: const Text('Export Backup File'),
                      subtitle: const Text('Save a JSON copy on this device'),
                      onTap: () async {
                        final saved = await LocalIo.exportFile(
                          fileName: 'stayledger_backup_${todayIso()}.json',
                          mimeType: 'application/json',
                          content: store.data.toPrettyJson(),
                        );
                        if (!context.mounted) return;
                        showSnack(
                          context,
                          saved != null
                              ? 'Backup saved: $saved'
                              : 'Backup cancelled',
                        );
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.upload_outlined,
                          color: AppTheme.primary),
                      title: const Text('Restore from File'),
                      subtitle: const Text('Replaces current records'),
                      onTap: () async {
                        final raw = await LocalIo.importFile();
                        if (raw == null || !context.mounted) return;
                        final ok = store.importFromJsonString(raw);
                        showSnack(
                          context,
                          ok ? 'Backup restored' : 'Invalid backup JSON file',
                          isError: !ok,
                        );
                      },
                    ),
                  ],
                ),
              ),

              const SectionHeader(title: 'Appearance'),
              Card(
                child: SwitchListTile(
                  secondary: Icon(
                    store.data.darkMode
                        ? Icons.dark_mode_outlined
                        : Icons.light_mode_outlined,
                    color: AppTheme.primary,
                  ),
                  title: const Text('Dark Mode',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Saved locally on this device'),
                  value: store.data.darkMode,
                  onChanged: (v) => store.toggleDarkMode(v),
                ),
              ),

              const SectionHeader(title: 'Properties'),
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < store.data.properties.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.apartment_outlined,
                            color: AppTheme.primary),
                        title: Text(store.data.properties[i].name,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          '${store.data.properties[i].type} • ${store.data.properties[i].genderType} • '
                          '₹${store.data.properties[i].electricityRate}/kWh',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Edit Property',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => showPropertyEditorSheet(
                                context,
                                store,
                                existing: store.data.properties[i],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Delete Property',
                              icon: const Icon(Icons.delete_outline,
                                  color: AppTheme.danger),
                              onPressed: () async {
                                final p = store.data.properties[i];
                                final ok = await showConfirmDialog(
                                  context,
                                  title: 'Delete ${p.name}?',
                                  message:
                                      'This deletes the property along with all its rooms, tenants, dues, payments, and logs.',
                                  confirmLabel: 'Delete',
                                  destructive: true,
                                );
                                if (ok) {
                                  store.deleteProperty(p.id);
                                  if (context.mounted) {
                                    showSnack(context, 'Deleted ${p.name}');
                                  }
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.add_business_outlined,
                          color: AppTheme.secondary),
                      title: const Text('Add New Property',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                      onTap: () => showPropertyEditorSheet(context, store),
                    ),
                  ],
                ),
              ),

              const SectionHeader(title: 'Data Management'),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.dataset_outlined,
                          color: AppTheme.primary),
                      title: const Text('Load Sample Demo Data'),
                      subtitle: const Text(
                          'Replaces current local records with demo building & hostel data'),
                      onTap: () async {
                        final ok = await showConfirmDialog(
                          context,
                          title: 'Load Demo Data?',
                          message:
                              'This will replace your current local records with sample data.',
                          confirmLabel: 'Load Demo',
                        );
                        if (ok) {
                          await store.loadDemoData();
                          if (context.mounted) {
                            showSnack(context, 'Sample data loaded');
                          }
                        }
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.delete_forever_outlined,
                          color: AppTheme.danger),
                      title: const Text('Clear All Local Data'),
                      subtitle:
                          const Text('Start completely fresh with an empty ledger'),
                      onTap: () async {
                        final ok = await showConfirmDialog(
                          context,
                          title: 'Clear All Data?',
                          message:
                              'Every local property, tenant, payment, and record will be permanently deleted.',
                          confirmLabel: 'Delete Everything',
                          destructive: true,
                        );
                        if (ok) {
                          await store.clearAllData();
                          if (context.mounted) {
                            showSnack(context, 'All local data cleared');
                          }
                        }
                      },
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),
              const Text(
                'StayLedger • Free and open source (MIT)\nNo ads or tracking',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AppTheme.slate),
              ),
            ],
          ),
        );
      },
    );
  }
}
