import 'package:material_ui/material_ui.dart';

import 'screens/home_shell.dart';
import 'services/app_store.dart';
import 'widgets/common.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final store = AppStore();
  store.init();
  runApp(StayLedgerApp(store: store));
}

class StayLedgerApp extends StatelessWidget {
  final AppStore store;
  const StayLedgerApp({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) => MaterialApp(
        title: 'StayLedger',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: store.data.darkMode ? ThemeMode.dark : ThemeMode.light,
        home: HomeShell(store: store),
      ),
    );
  }
}
