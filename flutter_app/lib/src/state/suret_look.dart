import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How the surahs are shown: which of the three texts, how large, with or without the tajweed colours. Kept.
class SuretLook extends ChangeNotifier {
  SuretLook(this._prefs)
    : letters = _prefs.getBool('suretLetters') ?? true,
      arabic = _prefs.getBool('suretArabic') ?? false,
      albanian = _prefs.getBool('suretAlbanian') ?? false,
      tajweed = _prefs.getBool('suretTajweed') ?? true,
      verses = _prefs.getBool('suretVerses') ?? false,
      size = (_prefs.getDouble('suretSize') ?? 24).clamp(minSize, maxSize) {
    if (!letters && !arabic && !albanian) letters = true;
  }

  static const double minSize = 16, maxSize = 44;

  final SharedPreferences _prefs;

  bool letters, arabic, albanian, tajweed;

  /// Chosen verses in place of short surahs.
  bool verses;
  double size;

  void show({bool? letters, bool? arabic, bool? albanian}) {
    final l = letters ?? this.letters, a = arabic ?? this.arabic, s = albanian ?? this.albanian;
    // one of them has to stay
    if (!l && !a && !s) return;
    this.letters = l;
    this.arabic = a;
    this.albanian = s;
    _prefs
      ..setBool('suretLetters', l)
      ..setBool('suretArabic', a)
      ..setBool('suretAlbanian', s);
    notifyListeners();
  }

  void setTajweed(bool on) {
    tajweed = on;
    _prefs.setBool('suretTajweed', on);
    notifyListeners();
  }

  void setVerses(bool on) {
    verses = on;
    _prefs.setBool('suretVerses', on);
    notifyListeners();
  }

  void setSize(double v) {
    size = v.clamp(minSize, maxSize);
    _prefs.setDouble('suretSize', size);
    notifyListeners();
  }
}
