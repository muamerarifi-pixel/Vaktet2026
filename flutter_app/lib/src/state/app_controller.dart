import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/cities.dart';
import '../logic/day.dart';
import '../logic/prayer.dart';
import '../ui/dhikr.dart';
import 'notification_service.dart';

enum ThemeChoice { auto, light, dark }

enum HomeView { today, month }

/// The font of the whole app. All four are bundled (variable fonts, subset to Latin), so they work offline.
enum FontChoice {
  figtree('Figtree', 'Moderne'),
  manrope('Manrope', 'E lehtë'),
  nunito('Nunito', 'E butë'),
  lora('Lora', 'Klasike'),
  mono('JetBrainsMono', 'Digjitale');

  const FontChoice(this.family, this.label);

  /// The family name in pubspec.yaml.
  final String family;
  final String label;
}

/// The parts of the app that can be switched on and off in the settings: (title, hint, on by default).
enum Feature {
  fridayLook(
    'Pamja e xhumasë',
    'Të premteve koha e mbetur shkëlqen në ar, dhe natën e xhumasë qielli mbushet me yje.',
    true,
  ),
  landscape(
    'Malet dhe liqeni',
    'Male në largësi e kodra me pyje në mjegull, në dritën e orës, dhe një liqen që i pasqyron.',
    true,
  ),
  skyLife(
    'Qiell i gjallë',
    'Yjet vezullojnë, retë lundrojnë, kalojnë zogj e avionë.',
    true,
  ),
  hijri('Shfaq datën hixhri', 'Data hixhri nën datën e sotme dhe në muaj.', true),
  national('Ditët kombëtare të Kosovës', 'Festat zyrtare dhe ditët përkujtimore në ekranin kryesor.', true),
  islamic('Netët dhe ditët e mëdha islame', 'Kadri, Miraxhi, Berati, Bajramet, Ashura … në ekranin kryesor.', true),
  takvim('Shënimet e Takvimit të BIK', 'Hëna e re dhe e plotë, stinët, xhemret, ora verore …', true),
  homeAlarm('Alarmi për sabah në ekran', 'Pas jacisë e deri në imsak, alarmi shihet pa rrëshqitur lart.', true),
  nafile('Sugjerime për namaze nafile', 'Duha, Evvabini dhe Tehexhudi, me shkronja të vogla kur u vjen koha.', true),
  tips('Këshillat e ditës', 'Dy këshilla për çdo ditë, nën vaktet.', true),
  hints('Udhëzimi i rrëshqitjes', '„Rrëshqit lart për vaktet“ në fund të ekranit.', true),
  pulse('Drita kur hyn vakti', 'Një valë e butë drite kur vjen koha e namazit.', true),
  dhikrTap(
    'Dhikër me prekje',
    'Prekni hapësirën boshe në ekran për të numëruar tesbihun (33×3); prekni shiritin për ta ndërruar, mbani shtypur për zero.',
    true,
  ),
  haptics('Dridhja e lehtë', 'Një dridhje e vogël kur ndryshon dita.', true);

  const Feature(this.title, this.hint, this.byDefault);

  final String title;
  final String hint;
  final bool byDefault;

  String get _key => 'f_$name';
}

/// The font of the big countdown. The four bundled faces carry only the digits and the colon, so they weigh
/// a few kilobytes each.
enum CountdownFont {
  text(null, 'Si teksti'),
  manrope('VaktetManrope', 'E lehtë'),
  cormorant('VaktetCormorant', 'Elegante'),
  playfair('VaktetPlayfair', 'Fisnike'),
  cinzel('VaktetCinzel', 'Romake'),
  outfit('VaktetOutfit', 'E pastër'),
  unbounded('VaktetUnbounded', 'E gjerë');

  const CountdownFont(this.family, this.label);

  /// The family in pubspec.yaml; null for the font of the rest of the app.
  final String? family;
  final String label;
}

/// What the app shell rebuilds from: the theme and the text look (not every tick).
typedef Look = ({ThemeChoice theme, FontChoice font, double fontScale});

/// Everything the screens show: the settings (kept on the phone), the selected day, and the ticking clock.
class AppController extends ChangeNotifier with WidgetsBindingObserver {
  AppController({required SharedPreferences prefs, int Function()? clock})
    : _prefs = prefs,
      _clock = clock ?? _systemClock {
    city = cityById(prefs.getString(_kCity));
    theme = ThemeChoice.dark;
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    font = FontChoice.values.firstWhere(
      (f) => f.name == prefs.getString(_kFont),
      orElse: () => isAndroid ? FontChoice.nunito : FontChoice.figtree,
    );
    final defaultScale = isAndroid ? .9 : 1.0;
    final scale = prefs.getDouble(_kFontScale) ?? defaultScale;
    fontScale = fontScales.contains(scale) ? scale : defaultScale;
    countdownFont = CountdownFont.values.firstWhere(
      (f) => f.name == prefs.getString(_kCountFont),
      orElse: () => CountdownFont.text,
    );
    final defaultWeight = isAndroid ? 300 : 900;
    final weight = prefs.getInt(_kCountWeight) ?? defaultWeight;
    countdownWeight = countdownWeights.contains(weight) ? weight : defaultWeight;
    final defaultCountSize = isAndroid ? 1.15 : 1.0;
    final countSize = prefs.getDouble(_kCountSize) ?? defaultCountSize;
    countdownSize = countdownSizes.contains(countSize) ? countSize : defaultCountSize;
    lookNotifier = ValueNotifier<Look>(_look);
    final adj = prefs.getInt(_kHijri) ?? 0;
    hijriAdj = adj.clamp(-2, 2);
    final alarm = prefs.getInt(_kAlarm) ?? 30;
    alarmOffset = alarmChoices.contains(alarm) ? alarm : 30;
    for (final f in Feature.values) {
      _features[f] = prefs.getBool(f._key) ?? f.byDefault;
    }
    notificationsEnabled = prefs.getBool(_kNotifEnabled) ?? false;
    final before = prefs.getInt(_kNotifBefore) ?? 0;
    notifyBeforeMin = notifyBeforeChoices.contains(before) ? before : 0;
    for (final p in NotifyPrayer.values) {
      _notifyPrayers[p] = prefs.getBool(p.prefKey) ?? p.byDefault;
    }
    now = _clock();
    today = kosovoToday(now);
    selected = today;
    cursorY = today.y;
    cursorM = today.m;
    final savedMode = DhikrMode.values.firstWhere(
      (m) => m.name == prefs.getString(_kDhikrMode),
      orElse: () => DhikrMode.tesbih,
    );
    final savedDay = prefs.getInt(_kDhikrDay);
    final savedCount = (prefs.getInt(_kDhikrCount) ?? 0).clamp(0, 999999);
    final savedDaily = savedDay == today.epochDay ? (prefs.getInt(_kDhikrDaily) ?? 0).clamp(0, 999999) : 0;
    dhikr = ValueNotifier<DhikrSnapshot>(
      DhikrSnapshot(
        mode: savedMode,
        count: savedCount,
        dailyTotal: savedDaily,
        revision: 0,
        milestone: DhikrMilestone.none,
      ),
    );
    _recompute();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.syncWidgetSchedule(city: city, nowUtcMs: now);
    if (notificationsEnabled) {
      syncNotifications();
    }
  }

  static int _systemClock() {
    final now = DateTime.now();
    final utcMs = now.millisecondsSinceEpoch;
    final deviceOffsetMin = now.timeZoneOffset.inMinutes;
    final kosovoOff = kosovoOffsetAt(utcMs);
    return utcMs + (deviceOffsetMin - kosovoOff) * msPerMinute;
  }

  static const _kCity = 'city';
  static const _kTheme = 'theme';
  static const _kHijri = 'hijri';
  static const _kAlarm = 'alarm';
  static const _kFont = 'font';
  static const _kFontScale = 'fontScale';
  static const _kCountWeight = 'countdownWeight';
  static const _kCountFont = 'countdownFont';
  static const _kCountSize = 'countdownSize';
  static const _kNotifEnabled = 'notif_enabled';
  static const _kNotifBefore = 'notif_before_min';
  static const _kDhikrMode = 'dhikr_mode';
  static const _kDhikrCount = 'dhikr_count';
  static const _kDhikrDaily = 'dhikr_daily';
  static const _kDhikrDay = 'dhikr_day';

  static const List<int> alarmChoices = [15, 30, 45, 60];
  static const List<int> notifyBeforeChoices = [0, 5, 10, 15, 30];

  /// Text size, on top of the phone's own setting.
  static const List<double> fontScales = [.9, 1.0, 1.12, 1.25];

  /// Thickness of the big countdown digits.
  static const List<int> countdownWeights = [300, 500, 700, 900];

  /// Size of the big countdown (1 = normal).
  static const List<double> countdownSizes = [.8, 1.0, 1.15, 1.3];

  final SharedPreferences _prefs;
  final int Function() _clock;
  Timer? _timer;

  late City city;
  late ThemeChoice theme;

  late FontChoice font;
  late double fontScale;
  late int countdownWeight;
  late CountdownFont countdownFont;
  late double countdownSize;

  /// Changes only when the theme or the text look does (the app rebuilds from this, not from every tick).
  late final ValueNotifier<Look> lookNotifier;

  Look get _look => (theme: theme, font: font, fontScale: fontScale);
  late int hijriAdj;
  late int alarmOffset;

  final Map<Feature, bool> _features = {};

  /// Whether a part of the app is switched on.
  bool on(Feature f) => _features[f] ?? f.byDefault;

  late bool notificationsEnabled;
  late int notifyBeforeMin;
  final Map<NotifyPrayer, bool> _notifyPrayers = {};

  /// Whether notifications are enabled for a specific prayer time.
  bool notifyOn(NotifyPrayer p) => _notifyPrayers[p] ?? p.byDefault;

  /// Bumped on every change of the settings (not on the ticks), for the screens that only show settings.
  final ValueNotifier<int> settingsVersion = ValueNotifier<int>(0);

  HomeView view = HomeView.today;

  /// Epoch milliseconds of the last tick.
  late int now;
  late Day today;
  late Day selected;

  /// The month shown in the Month tab.
  late int cursorY;
  late int cursorM;

  /// Everything the screens show except the running seconds. It changes only on whole minutes (every prayer
  /// time, forbidden time and day starts on one), so the screens are built again once a minute, not every second.
  late TodayModel model;

  /// The moment shown ([viewNow]), every second: only the countdowns listen to it.
  ValueListenable<int> get time => _time;
  late final ValueNotifier<int> _time = ValueNotifier<int>(viewNow);

  /// Home-screen tap dhikr state (listened to only by [DhikrPill], never rebuilds the sky).
  late final ValueNotifier<DhikrSnapshot> dhikr;

  /// The minute the model was made for.
  int _minute = -1;

  bool get isToday => selected == today;

  /// The moment shown: now, or — while another day is shown — the same time of day on that day, so its sky,
  /// sun, moon and season can be seen as they will be (or were) at this hour.
  int get viewNow =>
      now +
      (selected.epochDay - today.epochDay) * msPerDay +
      (kosovoOffsetForDay(today) - kosovoOffsetForDay(selected)) * msPerMinute;

  void _recompute() {
    final at = viewNow;
    _minute = now ~/ msPerMinute;
    model = computeToday(
      now: at,
      today: selected,
      selected: selected,
      city: city,
      alarmOffset: alarmOffset,
      hijriAdj: hijriAdj,
    );
  }

  // ---------- Clock ----------

  /// Starts ticking on whole seconds.
  void start() {
    _timer?.cancel();
    tick();
    _schedule();
  }

  void _schedule() {
    final msIntoSecond = _clock() % 1000;
    _timer = Timer(Duration(milliseconds: 1000 - msIntoSecond + 15), () {
      tick();
      _schedule();
    });
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  void tick() {
    now = _clock();
    final t = kosovoToday(now);
    if (t != today) {
      final wasToday = selected == today;
      today = t;
      // Reset daily dhikr total cleanly at Kosovo midnight
      final cur = dhikr.value;
      if (cur.dailyTotal != 0) {
        dhikr.value = DhikrSnapshot(
          mode: cur.mode,
          count: cur.count,
          dailyTotal: 0,
          revision: cur.revision,
          milestone: DhikrMilestone.none,
        );
        _prefs.setInt(_kDhikrDaily, 0);
        _prefs.setInt(_kDhikrDay, today.epochDay);
      }
      if (wasToday) {
        selected = t;
        cursorY = t.y;
        cursorM = t.m;
      }
    }
    // the screens are built again only when a new minute starts (midnight is one too); the seconds go to [time]
    if (now ~/ msPerMinute != _minute) {
      _recompute();
      notifyListeners();
    }
    _time.value = viewNow;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      tick();
      _recompute();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    stop();
    lookNotifier.dispose();
    settingsVersion.dispose();
    _time.dispose();
    dhikr.dispose();
    super.dispose();
  }

  // ---------- Actions ----------

  void _changed() {
    _recompute();
    notifyListeners();
    _time.value = viewNow;
  }

  void _settingChanged() {
    settingsVersion.value++;
    _changed();
  }

  void setCity(City c) {
    city = c;
    _prefs.setString(_kCity, c.id);
    _settingChanged();
    NotificationService.syncWidgetSchedule(city: city, nowUtcMs: _clock());
    if (notificationsEnabled) {
      syncNotifications();
    }
  }

  /// Toggles master prayer notifications (Android only). Requests Android 13+ permission when turning on.
  Future<bool> setNotificationsEnabled(bool on) async {
    if (on) {
      final granted = await NotificationService.requestPermission();
      if (!granted) {
        notificationsEnabled = false;
        await _prefs.setBool(_kNotifEnabled, false);
        settingsVersion.value++;
        return false;
      }
      notificationsEnabled = true;
      await _prefs.setBool(_kNotifEnabled, true);
      settingsVersion.value++;
      await syncNotifications();
      return true;
    } else {
      notificationsEnabled = false;
      await _prefs.setBool(_kNotifEnabled, false);
      settingsVersion.value++;
      await NotificationService.cancelAll();
      return true;
    }
  }

  void setNotifyBeforeMin(int min) {
    notifyBeforeMin = min;
    _prefs.setInt(_kNotifBefore, min);
    settingsVersion.value++;
    if (notificationsEnabled) {
      syncNotifications();
    }
  }

  void setNotifyPrayer(NotifyPrayer p, bool on) {
    _notifyPrayers[p] = on;
    _prefs.setBool(p.prefKey, on);
    settingsVersion.value++;
    if (notificationsEnabled) {
      syncNotifications();
    }
  }

  Future<void> syncNotifications() async {
    if (!notificationsEnabled) {
      await NotificationService.cancelAll();
      return;
    }
    await NotificationService.scheduleUpcoming(
      city: city,
      enabled: _notifyPrayers,
      beforeMin: notifyBeforeMin,
      nowUtcMs: _clock(),
    );
  }

  Future<void> sendTestNotification() => NotificationService.showTest(city);

  void setTheme(ThemeChoice t) {
    theme = t;
    lookNotifier.value = _look;
    _prefs.setString(_kTheme, t.name);
    _settingChanged();
  }

  void setFont(FontChoice f) {
    font = f;
    lookNotifier.value = _look;
    _prefs.setString(_kFont, f.name);
    _settingChanged();
  }

  void setFontScale(double v) {
    fontScale = v;
    lookNotifier.value = _look;
    _prefs.setDouble(_kFontScale, v);
    _settingChanged();
  }

  void setCountdownWeight(int w) {
    countdownWeight = w;
    _prefs.setInt(_kCountWeight, w);
    _settingChanged();
  }

  void setCountdownFont(CountdownFont f) {
    countdownFont = f;
    _prefs.setString(_kCountFont, f.name);
    _settingChanged();
  }

  void setCountdownSize(double v) {
    countdownSize = v;
    _prefs.setDouble(_kCountSize, v);
    _settingChanged();
  }

  void setHijriAdj(int v) {
    hijriAdj = v.clamp(-2, 2);
    _prefs.setInt(_kHijri, hijriAdj);
    _settingChanged();
  }

  void setAlarmOffset(int v) {
    alarmOffset = v;
    _prefs.setInt(_kAlarm, v);
    _settingChanged();
  }

  void setFeature(Feature f, bool value) {
    _features[f] = value;
    _prefs.setBool(f._key, value);
    _settingChanged();
  }

  void setView(HomeView v) {
    view = v;
    _changed();
  }

  /// Show a day (and the month it is in).
  void select(Day day) {
    selected = day;
    cursorY = day.y;
    cursorM = day.m;
    _changed();
  }

  void stepDay(int n) => select(selected.addDays(n));

  void selectToday() => select(today);

  void stepMonth(int n) {
    final index = cursorY * 12 + (cursorM - 1) + n;
    cursorY = index ~/ 12;
    cursorM = index % 12 + 1;
    notifyListeners();
  }

  /// Counts +1 dhikr tap, persists state, and returns whether a 33/100 milestone was reached.
  DhikrMilestone tapDhikr() {
    final next = dhikr.value.incremented();
    dhikr.value = next;
    _persistDhikr(next);
    return next.milestone;
  }

  /// Cycles to the next dhikr mode (Tesbih → Estagfirullah → Salavat → Dhikër), preserving today's total.
  void nextDhikrMode() {
    final cur = dhikr.value;
    final next = DhikrSnapshot(
      mode: cur.mode.next,
      count: 0,
      dailyTotal: cur.dailyTotal,
      revision: cur.revision + 1,
      milestone: DhikrMilestone.none,
    );
    dhikr.value = next;
    _persistDhikr(next);
  }

  /// Resets the active dhikr cycle count to 0, preserving today's cumulative total.
  void resetDhikr() {
    final cur = dhikr.value;
    final next = DhikrSnapshot(
      mode: cur.mode,
      count: 0,
      dailyTotal: cur.dailyTotal,
      revision: cur.revision + 1,
      milestone: DhikrMilestone.none,
      wasReset: true,
    );
    dhikr.value = next;
    _persistDhikr(next);
  }

  void _persistDhikr(DhikrSnapshot s) {
    _prefs.setString(_kDhikrMode, s.mode.name);
    _prefs.setInt(_kDhikrCount, s.count);
    _prefs.setInt(_kDhikrDaily, s.dailyTotal);
    _prefs.setInt(_kDhikrDay, today.epochDay);
  }
}
