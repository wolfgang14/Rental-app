import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/app_store.dart';
import '../widgets/common.dart';
import 'money_screen.dart';

/// Offline Tenant Self-View Mode (replaces companion cloud Tenant app).
class TenantModeScreen extends StatelessWidget {
  final AppStore store;
  final Tenant tenant;
  const TenantModeScreen({super.key, required this.store, required this.tenant});

  @override
  Widget build(BuildContext context) {
    final pending = store.pendingForTenant(tenant.id);
    final dues = store.data.dues.where((d) => d.tenantId == tenant.id).toList();
    final payments =
        store.data.payments.where((p) => p.tenantId == tenant.id).toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: AppTheme.secondary,
        foregroundColor: Colors.white,
        title: Text('Tenant View: ${tenant.fullName}'),
        actions: [
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            onPressed: store.exitTenantMode,
            icon: const Icon(Icons.admin_panel_settings_outlined, size: 18),
            label: const Text('Manager'),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
            14, 12, 14, MediaQuery.paddingOf(context).bottom + 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(store.propertyName(tenant.propertyId),
                      style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.secondary)),
                  Text(
                    'Room: ${store.roomLabel(tenant.roomId)}',
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      StatusBadge(
                        label: pending > 0
                            ? 'Due ${fmtMoney(pending)}'
                            : 'All Dues Paid',
                        color:
                            pending > 0 ? AppTheme.danger : AppTheme.success,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SectionHeader(title: 'My Dues & Receipts'),
          Card(
            child: Column(
              children: [
                if (dues.isEmpty && payments.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(14),
                    child: Text('No dues or payment receipts yet.'),
                  ),
                for (var i = 0; i < dues.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    dense: true,
                    title: Text(dues[i].title,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('Due ${shortDate(dues[i].dueDate)}'),
                    trailing: Text(
                      dues[i].balance > 0
                          ? fmtMoney(dues[i].balance)
                          : 'PAID',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        color: dues[i].balance > 0
                            ? AppTheme.danger
                            : AppTheme.success,
                      ),
                    ),
                  ),
                ],
                for (final p in payments) ...[
                  const Divider(height: 1),
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.receipt, color: AppTheme.success),
                    title: Text('${p.receiptNo} — ${fmtMoney(p.amount)}'),
                    subtitle: Text('${shortDate(p.paidDate)} • ${p.mode}'),
                    trailing: IconButton(
                      icon: const Icon(Icons.print_outlined, size: 19),
                      onPressed: () => showReceiptDialog(
                          context, p.receiptNo, store.buildReceiptText(p)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
