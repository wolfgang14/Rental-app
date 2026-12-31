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
  List<String>? _permissions;

  @override
  void initState() {
    super.initState();
    _loadPerms();
  }

  Future<void> _loadPerms() async {
    final perms = await LocalIo.getRequestedPermissions();
    if (mounted) setState(() => _permissions = perms);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final store = widget.store;
        final perms = _permissions ?? const [];
        final hasInternet =
            perms.any((p) => p.toUpperCase().contains('INTERNET'));
        final autoBackup = store.data.autoCloudBackupEnabled;
        final isDark = Theme.of(context).brightness == Brightness.dark;

        return Scaffold(
          appBar: AppBar(title: const Text('Settings & Privacy Audit')),
          body: ListView(
            padding: EdgeInsets.fromLTRB(
                14, 10, 14, MediaQuery.paddingOf(context).bottom + 24),
            children: [
              // Live Privacy & Storage Audit Card
              Card(
                color: isDark
                    ? const Color(0xFF0F2E22)
                    : const Color(0xFFF0FDF4),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            hasInternet
                                ? Icons.cloud_done_outlined
                                : Icons.verified_user,
                            color: AppTheme.success,
                          ),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Local-First Storage • Optional Cloud Backup',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.success,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      _auditRow('Primary Storage', 'On-device (stayledger_db.json)'),
                      _auditRow(
                        'INTERNET Permission',
                        hasInternet
                            ? 'Enabled (Google Drive backup)'
                            : 'Not requested',
                      ),
                      _auditRow(
                        'Google Drive Sync',
                        autoBackup
                            ? 'Auto Backup Enabled'
                            : 'Manual / Off (OS Auto Backup ready)',
                      ),
                      _auditRow('Analytics / Telemetry SDKs', 'NONE'),
                      _auditRow('Ads / Tracking', 'NONE'),
                      _auditRow('Paid Features / Subscriptions', 'NONE (100% Free)'),
                      _auditRow('License', 'MIT Open Source'),
                      _auditRow(
                          'Local DB Size',
                          '${(store.dbSizeBytes / 1024).toStringAsFixed(1)} KB'),
                      _auditRow(
                          'All Requested Permissions',
                          perms.isEmpty ? 'None (0 permissions)' : perms.join(', ')),
                    ],
                  ),
                ),
              ),

              const SectionHeader(title: 'Cloud Backup'),
              CloudBackupCard(store: store),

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

              const SectionHeader(title: 'Open Source Notice'),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'StayLedger is an original, clean-room, open-source (MIT License) local-first building & rental property management app. '
                    'It contains no proprietary code, no third-party tracking plugins, no ads, and no paid tiers. '
                    'All core data stays fast and accessible offline on this device, with optional Google Drive cloud backup '
                    '(via in-app sync and Android Auto Backup) and manual local JSON/CSV export.',
                    style: TextStyle(
                        fontSize: 12.5,
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _auditRow(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 155,
              child: Text(k,
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600)),
            ),
            Expanded(
              child: Text(v, style: const TextStyle(fontSize: 12)),
            ),
          ],
        ),
      );
}
