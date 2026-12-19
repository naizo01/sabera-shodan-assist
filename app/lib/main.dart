import 'package:material_ui/material_ui.dart';

import 'deal_store.dart';
import 'glasses.dart';
import 'home_screen.dart';
import 'theme.dart';

// キーは起動時に渡す: flutter run --dart-define-from-file=keys.json
const _sonioxKey = String.fromEnvironment('SONIOX_API_KEY');
const _anthropicKey = String.fromEnvironment('ANTHROPIC_API_KEY');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(App(store: DealStore.onDevice()..load(), glasses: Glasses()));
}

class App extends StatelessWidget {
  const App({super.key, required this.store, required this.glasses});

  final DealStore store;
  final Glasses glasses;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '商談アシスト',
      theme: buildTheme(),
      home: HomeScreen(
        store: store,
        glasses: glasses,
        sonioxKey: _sonioxKey,
        anthropicKey: _anthropicKey,
      ),
    );
  }
}
