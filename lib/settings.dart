// App settings: language (English / Hindi) and dark theme.
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Settings extends ChangeNotifier {
  String lang = 'en';
  bool dark = false;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    lang = p.getString('lang') ?? 'en';
    dark = p.getBool('dark') ?? false;
  }

  Future<void> setLang(String l) async {
    lang = l;
    (await SharedPreferences.getInstance()).setString('lang', l);
    notifyListeners();
  }

  Future<void> setDark(bool d) async {
    dark = d;
    (await SharedPreferences.getInstance()).setBool('dark', d);
    notifyListeners();
  }
}

final settings = Settings();
