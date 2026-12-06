// App start. Sets up theme + language and shows the home screen.
import 'package:flutter/material.dart';
import 'home_screen.dart';
import 'native.dart';
import 'settings.dart';
import 'strings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await settings.load();
  Native.init();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    // Rebuild everything when language or theme changes.
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => MaterialApp(
        key: ValueKey(settings.lang),
        title: tr('app'),
        debugShowCheckedModeBanner: false,
        themeMode: settings.dark ? ThemeMode.dark : ThemeMode.light,
        theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
        darkTheme: ThemeData(
            colorSchemeSeed: Colors.indigo,
            brightness: Brightness.dark,
            useMaterial3: true),
        home: const HomeScreen(),
      ),
    );
  }
}
