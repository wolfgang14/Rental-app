import 'package:material_ui/material_ui.dart';

import '../services/app_store.dart';
import '../widgets/common.dart';
import 'reports_screen.dart';
import 'settings_privacy_screen.dart';
import 'staff_screen.dart';

class MoreScreen extends StatelessWidget {
  final AppStore store;
  const MoreScreen({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    void push(Widget page) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => page));

    final tiles = [
      _MoreItem(Icons.groups_outlined, 'Staff & Salaries',
          'Team, attendance, payroll, tasks', AppTheme.primary,
          () => push(StaffScreen(store: store))),
      _MoreItem(Icons.bar_chart_outlined, 'Reports',
          'Breakdowns & CSV exports', AppTheme.secondary,
          () => push(ReportsScreen(store: store))),
      _MoreItem(Icons.settings_outlined, 'Settings',
          'Properties, backup & appearance', AppTheme.success,
          () => push(SettingsPrivacyScreen(store: store))),
    ];

    return ListView.separated(
      padding: EdgeInsets.fromLTRB(
          14, 12, 14, MediaQuery.paddingOf(context).bottom + 24),
      itemCount: tiles.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final t = tiles[i];
        return Card(
          child: ListTile(
            leading: Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: t.color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(t.icon, color: t.color, size: 22),
            ),
            title: Text(t.title,
                style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(t.subtitle, style: const TextStyle(fontSize: 12)),
            trailing: const Icon(Icons.chevron_right),
            onTap: t.onTap,
          ),
        );
      },
    );
  }
}

class _MoreItem {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;
  const _MoreItem(this.icon, this.title, this.subtitle, this.color, this.onTap);
}
