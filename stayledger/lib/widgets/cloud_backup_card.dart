import 'package:material_ui/material_ui.dart';

import '../services/app_store.dart';
import 'common.dart';

class CloudBackupCard extends StatelessWidget {
  final AppStore store;
  const CloudBackupCard({super.key, required this.store});

  String _formatSyncTime(String iso) {
    if (iso.isEmpty) return 'Never';
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    final local = dt.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final mon = months[(local.month - 1).clamp(0, 11)];
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final min = local.minute.toString().padLeft(2, '0');
    final ampm = local.hour >= 12 ? 'PM' : 'AM';
    return '$day $mon ${local.year}, $hour12:$min $ampm';
  }

  (String label, Color color) _statusBadge() {
    if (store.isCloudSyncing) {
      return ('Syncing...', AppTheme.primary);
    }
    switch (store.data.lastCloudBackupStatus) {
      case 'synced':
        return ('Synced', AppTheme.success);
      case 'pending':
        return ('Pending', AppTheme.warning);
      case 'offline':
        return ('Offline', AppTheme.slate);
      case 'error':
        return ('Sync Error', AppTheme.danger);
      case 'disabled':
        return ('Paused', AppTheme.slate);
      default:
        return (
          store.data.cloudBackupUri.isNotEmpty ? 'Linked' : 'Not Linked',
          AppTheme.slate,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = store.data;
    final hasLink = data.cloudBackupUri.isNotEmpty;
    final badge = _statusBadge();
    final sizeLabel = data.lastCloudBackupBytes > 0
        ? ' • ${(data.lastCloudBackupBytes / 1024).toStringAsFixed(1)} KB'
        : '';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.cloud_sync_outlined, color: AppTheme.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Google Drive Backup & Sync',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: badge.$2.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    badge.$1,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: badge.$2,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Fast local-first storage in stayledger_db.json with optional Google Drive sync via Android Storage Access Framework.',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHighest
                    .withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.insert_drive_file_outlined,
                          size: 15, color: AppTheme.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          hasLink
                              ? data.cloudBackupFileName
                              : 'No Google Drive file linked yet',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Last synced: ${_formatSyncTime(data.lastCloudBackupAt)}$sizeLabel',
                    style: const TextStyle(fontSize: 11.5),
                  ),
                  if (data.lastCloudBackupMessage.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      data.lastCloudBackupMessage,
                      style: TextStyle(
                        fontSize: 11,
                        color: data.lastCloudBackupStatus == 'error'
                            ? AppTheme.danger
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(
                'Automatic Google Drive Backup',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Syncs automatically on data changes and when app pauses',
                style: TextStyle(fontSize: 11.5),
              ),
              value: data.autoCloudBackupEnabled,
              onChanged: (enabled) async {
                if (!enabled) {
                  store.setAutoCloudBackup(false);
                  return;
                }
                if (!hasLink) {
                  final target = await store.linkCloudBackupTarget(
                    includeAttachments: data.cloudBackupIncludeAttachments,
                  );
                  if (!context.mounted) return;
                  if (target == null) {
                    showSnack(
                      context,
                      'Select a Google Drive file to enable Automatic Backup',
                    );
                    return;
                  }
                }
                store.setAutoCloudBackup(true);
                if (context.mounted) {
                  showSnack(context, 'Automatic Google Drive Backup enabled');
                }
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text(
                'Include Attachments (ZIP)',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
              subtitle: const Text(
                'Bundles attachments/ with stayledger_db.json (excludes .tmp)',
                style: TextStyle(fontSize: 11.5),
              ),
              value: data.cloudBackupIncludeAttachments,
              onChanged: (include) async {
                store.setCloudBackupIncludeAttachments(include);
                if (!hasLink) return;
                final isZipName =
                    data.cloudBackupFileName.toLowerCase().endsWith('.zip');
                if (include != isZipName) {
                  final target = await store.linkCloudBackupTarget(
                    includeAttachments: include,
                  );
                  if (!context.mounted) return;
                  if (target != null) {
                    showSnack(
                      context,
                      'Updated Google Drive target to ${target.name}',
                    );
                  } else {
                    showSnack(
                      context,
                      'Tap "Change Drive File" to pick a ${include ? '.zip' : '.json'} target',
                    );
                  }
                }
              },
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: store.isCloudSyncing
                    ? null
                    : () async {
                        final res = await store.backupToCloudNow(
                          interactiveIfUnlinked: true,
                        );
                        if (!context.mounted || res.cancelled) return;
                        showSnack(
                          context,
                          res.ok
                              ? (res.isZip
                                  ? 'Backed up DB + ${res.attachmentsCount} attachment(s) to Google Drive'
                                  : 'Backed up to Google Drive (${res.name})')
                              : (res.error ?? 'Google Drive backup failed'),
                          isError: !res.ok,
                        );
                      },
                icon: store.isCloudSyncing
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.cloud_upload_outlined, size: 18),
                label: Text(
                  store.isCloudSyncing
                      ? 'Backing up...'
                      : 'Backup Now to Google Drive',
                ),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: store.isCloudSyncing
                    ? null
                    : () async {
                        final ok = await showConfirmDialog(
                          context,
                          title: 'Restore from Google Drive?',
                          message:
                              'Choose a StayLedger JSON or ZIP backup from Google Drive. This replaces current local data on this device.',
                          confirmLabel: 'Choose Backup',
                        );
                        if (!ok) return;
                        final res =
                            await store.restoreFromCloud(pickFile: true);
                        if (!context.mounted || res.cancelled) return;
                        showSnack(
                          context,
                          res.ok
                              ? (res.isZip
                                  ? 'Restored DB + ${res.restoredAttachments} attachment(s) from Google Drive'
                                  : 'Restored backup from Google Drive!')
                              : (res.error ?? 'Failed to restore backup'),
                          isError: !res.ok,
                        );
                      },
                icon: const Icon(Icons.cloud_download_outlined, size: 18),
                label: const Text('Restore from Google Drive'),
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: () async {
                    final target = await store.linkCloudBackupTarget(
                      includeAttachments: data.cloudBackupIncludeAttachments,
                    );
                    if (!context.mounted || target == null) return;
                    showSnack(context, 'Linked ${target.name}');
                  },
                  icon: const Icon(Icons.link, size: 16),
                  label: Text(hasLink ? 'Change Drive File' : 'Link Drive File'),
                ),
                if (hasLink)
                  TextButton.icon(
                    onPressed: () async {
                      await store.unlinkCloudBackupTarget();
                      if (!context.mounted) return;
                      showSnack(context, 'Google Drive backup unlinked');
                    },
                    icon: const Icon(Icons.link_off,
                        size: 16, color: AppTheme.danger),
                    label: const Text(
                      'Unlink',
                      style: TextStyle(color: AppTheme.danger),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              'Android Auto Backup is also enabled for stayledger_db.json and attachments/ (excluding .tmp files).',
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
