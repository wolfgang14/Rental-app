import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/app_store.dart';
import '../widgets/common.dart';
import 'complaints_screen.dart';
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
    final notices = store.data.notices
        .where((n) => n.propertyId.isEmpty || n.propertyId == tenant.propertyId)
        .toList();
    final todayMenu = store.data.menuDays
        .where((m) =>
            m.propertyId == tenant.propertyId &&
            m.dayOfWeek == DateTime.now().weekday)
        .firstOrNull;
    final gateLogs = store.data.gateLogs
        .where((g) => g.tenantId == tenant.id)
        .toList();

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
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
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
                    'Room & Bed: ${store.bedFullLabel(tenant.roomId, tenant.bedId)}',
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      StatusBadge(
                        label: 'KYC: ${tenant.overallKycStatus}',
                        color: statusColor(tenant.overallKycStatus),
                      ),
                      const SizedBox(width: 8),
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
          const SectionHeader(title: "Today's Food Menu"),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: todayMenu == null
                  ? const Text('No menu posted for today.')
                  : Text(
                      'Breakfast: ${todayMenu.breakfast}\n'
                      'Lunch: ${todayMenu.lunch}\n'
                      'Snacks: ${todayMenu.snacks}\n'
                      'Dinner: ${todayMenu.dinner}',
                      style: const TextStyle(fontSize: 13, height: 1.5),
                    ),
            ),
          ),
          SectionHeader(
            title: 'My Dues & Receipts',
            actionLabel: 'Raise Complaint',
            onAction: () => showAddComplaintDialog(
              context,
              store,
              preselectedTenantId: tenant.id,
            ),
          ),
          Card(
            child: Column(
              children: [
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
          if (notices.isNotEmpty) ...[
            const SectionHeader(title: 'Notices'),
            for (final n in notices) ...[
              Card(
                child: ListTile(
                  dense: true,
                  title: Text(n.title,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(n.body),
                ),
              ),
              const SizedBox(height: 6),
            ],
          ],
          if (gateLogs.isNotEmpty) ...[
            const SectionHeader(title: 'My Entry/Exit Log'),
            for (final g in gateLogs)
              Card(
                child: ListTile(
                  dense: true,
                  title: Text(
                      '${g.direction.toUpperCase()} — ${g.timestamp}'),
                  subtitle: Text(g.purpose),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
