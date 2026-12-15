import 'package:material_ui/material_ui.dart';

import 'app/app_state.dart';
import 'data/store.dart';
import 'ui/home_screen.dart';
import 'ui/market_screens.dart';
import 'ui/staff.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final (store, shop, settings) = await ShopStore.open();
  runApp(KafeelApp(state: AppState(store, shop, settings)));
}

class KafeelApp extends StatelessWidget {
  final AppState state;
  const KafeelApp({super.key, required this.state});

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) => MaterialApp(
          title: 'KAFEEL',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: kGreen,
              primary: kGreen,
            ),
            scaffoldBackgroundColor: kBg,
            visualDensity: VisualDensity.comfortable,
          ),
          // Urdu reads right to left.
          builder: (context, child) => Directionality(
            textDirection: state.urdu ? TextDirection.rtl : TextDirection.ltr,
            child: child!,
          ),
          // The shared market link (web) opens the rate list straight away.
          home: Uri.base.queryParameters.containsKey('market')
              ? const MarketScreen()
              : !state.isSetUp
              ? const SetupScreen()
              : state.locked
              ? const LockScreen()
              : const HomeScreen(),
        ),
      ),
    );
  }
}
