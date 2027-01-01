import '../data/suret_data.dart';
import 'prayer.dart';

/// A surah, or a few verses of one.
class Surah {
  const Surah({
    required this.name,
    required this.short,
    required this.meaning,
    required this.letters,
    required this.arabic,
    required this.albanian,
    this.excerpt = false,
    this.numbers,
  });

  final String name, short, meaning;

  /// Verse by verse: in Albanian letters, in Arabic, and the meaning.
  final List<String> letters, arabic, albanian;

  /// Verses out of a longer surah; they have no Bismilah before them.
  final bool excerpt;
  final List<int>? numbers;

  int number(int i) => numbers?[i] ?? i + 1;
}

/// What is read in a rekat after El-Fatiha; nothing when [surah] is null.
class Rekat {
  const Rekat([this.surah, this.kunutAfter = false]);

  final String? surah;
  final bool kunutAfter;

  Surah? get text => surah == null ? null : surahs[surah];
}

class PrayerPart {
  const PrayerPart(this.title, this.badge, this.rekats, {this.note});

  final String title, badge;
  final List<Rekat> rekats;

  /// Said in place of the rekats, when there is nothing to read.
  final String? note;
}

class PrayerPlan {
  const PrayerPlan(this.name, this.subtitle, this.parts);

  final String name, subtitle;
  final List<PrayerPart> parts;
}

/// Which plan belongs to a row of the prayer times; null for the rows that are not a prayer. In Mekë and Medinë the
/// first row is Sabahu itself.
int? _planOf(PrayerKey key, {required bool umrah}) => switch (key) {
  PrayerKey.imsak => umrah ? 0 : null,
  PrayerKey.sabah => 0,
  PrayerKey.sunrise => null,
  PrayerKey.dhuhr || PrayerKey.dreka => 1,
  PrayerKey.asr => 2,
  PrayerKey.maghrib => 3,
  PrayerKey.isha => 4,
};

bool hasSuret(PrayerKey key, {required bool umrah}) => _planOf(key, umrah: umrah) != null;

/// The surahs of a prayer. On a [friday] the midday prayer is Xhumaja: the farz is the imam's to read, and there are
/// four rekats of synet after it.
PrayerPlan suretFor(PrayerKey key, {required bool verses, bool friday = false, bool umrah = false}) {
  final i = _planOf(key, umrah: umrah)!;
  final plan = (verses ? versePlans : surahPlans)[i];
  if (i != 1 || !friday) return plan;
  final after = verses ? const ['p_2_201', 'p_25_74', 'p_55_1_4', 'p_67_1_2'] : const ['110', '111', '112', '113'];
  return PrayerPlan('Xhumaja', '10 rekate · 4 Synet + 2 Farz + 4 Synet', [
    PrayerPart('4 Rekate Synet (para)', plan.parts.first.badge, plan.parts.first.rekats),
    const PrayerPart('2 Rekate Farz', 'Me imamin', [], note: 'Lexon imami. Ti e dëgjon.'),
    PrayerPart('4 Rekate Synet (pas)', plan.parts.first.badge, [for (final s in after) Rekat(s)]),
  ]);
}
