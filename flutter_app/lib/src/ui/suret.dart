import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/suret_data.dart';
import '../logic/prayer.dart';
import '../logic/suret.dart';
import '../state/app_controller.dart';
import '../state/suret_look.dart';
import 'glass.dart';
import 'sheet.dart';
import 'svg_icon.dart';
import 'text.dart';
import 'widgets.dart';

export '../logic/suret.dart' show hasSuret;

const Color _white = Color(0xFFFFFFFF);
const Color _gold = Color(0xFFFFE6A8);
const Color _soft = Color(0xB3FFFFFF);

/// The surahs of one prayer: what is read in each rekat, and the text to read from.
void showSuret(BuildContext context, AppController c, PrayerKey key) =>
    showGlassSheet<void>(context, (_) => suretSheet(c, key));

Widget suretSheet(AppController c, PrayerKey key) => _SuretSheet(controller: c, prayer: key);

class _SuretSheet extends StatefulWidget {
  const _SuretSheet({required this.controller, required this.prayer});

  final AppController controller;
  final PrayerKey prayer;

  @override
  State<_SuretSheet> createState() => _SuretSheetState();
}

class _SuretSheetState extends State<_SuretSheet> {
  static const _phone = MethodChannel('com.vaktet.vaktet/notifications');

  late final bool _friday = widget.controller.selected.weekday == 5;

  /// On a Friday: Dreka in place of Xhumaja, for who prays at home.
  bool _dreka = false;

  /// The part and the rekat that are read; null on the list.
  (int, int)? _at;
  bool _fatiha = false, _kunut = false, _look = false;

  SuretLook get _s => widget.controller.suret;

  PrayerPlan get _plan =>
      suretFor(widget.prayer, verses: _s.verses, friday: _friday && !_dreka, umrah: widget.controller.city.isUmrah);

  void _go((int, int)? at) {
    if ((at == null) != (_at == null)) _awake(at != null);
    setState(() {
      _at = at;
      _fatiha = _kunut = false;
      if (at == null) _look = false;
    });
  }

  Future<void> _awake(bool on) async {
    try {
      await _phone.invokeMethod<bool>('keepAwake', {'on': on});
    } on MissingPluginException {
      // not on this system
    } on PlatformException {
      // only a wish
    }
  }

  @override
  void dispose() {
    if (_at != null) _awake(false);
    super.dispose();
  }

  /// The rekat after [at]: the next one, or the first of the next part with something to read.
  (int, int)? _next(PrayerPlan plan, (int, int) at) {
    final (p, r) = at;
    if (r + 1 < plan.parts[p].rekats.length) return (p, r + 1);
    for (var q = p + 1; q < plan.parts.length; q++) {
      if (plan.parts[q].rekats.isNotEmpty) return (q, 0);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // back goes from the text to the list first
    canPop: _at == null,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _go(null);
    },
    child: ListenableBuilder(
      listenable: _s,
      builder: (context, _) {
        final plan = _plan, at = _at;
        return GlassSheet(
          title: plan.name,
          subtitle: at == null ? plan.subtitle : plan.parts[at.$1].title,
          fill: true,
          child: at == null ? _list(context, plan) : _reader(context, plan, at),
        );
      },
    ),
  );

  Widget _list(BuildContext context, PrayerPlan plan) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: _Choice(label: 'Sure të shkurtra', selected: !_s.verses, onTap: () => _s.setVerses(false)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _Choice(label: 'Ajete të zgjedhura', selected: _s.verses, onTap: () => _s.setVerses(true)),
              ),
            ],
          ),
        ),
        Expanded(
          child: SheetList(
            key: ValueKey(('list', _s.verses, _dreka)),
            padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottom),
            children: [
              for (var p = 0; p < plan.parts.length; p++)
                _PartCard(part: plan.parts[p], tajweed: _s.tajweed, onTap: (r) => _go((p, r))),
              if (_friday && (widget.prayer == PrayerKey.dhuhr || widget.prayer == PrayerKey.dreka))
                Center(
                  child: PillButton(
                    label: _dreka ? 'Shfaq Xhumanë' : 'E fal Drekën në vend të Xhumasë',
                    onSky: true,
                    fontSize: 13,
                    onTap: () => setState(() => _dreka = !_dreka),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _reader(BuildContext context, PrayerPlan plan, (int, int) at) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final part = plan.parts[at.$1], rekat = part.rekats[at.$2], text = rekat.text;
    final next = _next(plan, at);
    final fatiha = surahs['1']!;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 16, 8),
          child: Row(
            children: [
              Tap(
                onTap: () => _go(null),
                label: 'Kthehu te rekatet',
                child: SizedBox(
                  width: 40,
                  height: 44,
                  child: Center(child: SvgIcon(VIcon.stepPrev, size: 18, color: _white)),
                ),
              ),
              for (var r = 0; r < part.rekats.length; r++) ...[
                Expanded(
                  child: _Choice(
                    label: '${r + 1}',
                    semantics: 'Rekati ${r + 1}',
                    selected: r == at.$2,
                    onTap: () => _go((at.$1, r)),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              _Choice(
                label: 'Aa',
                semantics: 'Pamja e tekstit',
                selected: _look,
                wide: 46,
                onTap: () => setState(() => _look = !_look),
              ),
            ],
          ),
        ),
        Reveal(
          visible: _look,
          child: _LookPanel(look: _s),
        ),
        Expanded(
          child: GestureDetector(
            // to the left the next rekat, to the right the one before
            onHorizontalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (v < -350 && next != null) _go(next);
              if (v > 350 && at.$2 > 0) _go((at.$1, at.$2 - 1));
            },
            child: SheetList(
              key: ValueKey((at, _s.verses)),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              children: [
                if (text == null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                    child: Text(
                      'Në këtë rekat lexohet vetëm El-Fatiha.',
                      style: vt(14, 600, color: _soft, height: 1.4),
                    ),
                  ),
                _Fold(
                  title: 'El-Fatiha',
                  note: text == null ? null : (text.excerpt ? 'para ajeteve' : 'para sures'),
                  open: _fatiha || text == null,
                  onTap: text == null ? null : () => setState(() => _fatiha = !_fatiha),
                  child: _Verses(text: fatiha, look: _s),
                ),
                if (text != null) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(text.name, style: _letters(23, 850, _gold, 1.3)),
                        Text(
                          '${text.meaning} · ${text.letters.length == 1 ? '1 ajet' : '${text.letters.length} ajete'}',
                          style: _letters(13.5, 600, _soft, 1.4),
                        ),
                      ],
                    ),
                  ),
                  if (!text.excerpt) _Verses(text: bismillah, look: _s, marks: false, dim: true),
                  _Verses(text: text, look: _s),
                  if (rekat.kunutAfter)
                    _Fold(
                      title: 'Duaja e Kunutit',
                      note: 'pas tekbirit, para rukusë',
                      open: _kunut,
                      onTap: () => setState(() => _kunut = !_kunut),
                      child: _Verses(text: kunut, look: _s, marks: false),
                    ),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 12 + bottom),
          child: Tap(
            onTap: () => _go(next),
            label: next == null ? 'Përfundo' : 'Vazhdo',
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0x30F5D27E),
                borderRadius: BorderRadius.circular(Shape.card),
                border: Border.all(color: const Color(0x99F5D27E)),
              ),
              child: Text(
                _nextLabel(plan, at, next),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _letters(15.5, 800, _gold, 1.3),
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _nextLabel(PrayerPlan plan, (int, int) at, (int, int)? next) {
    if (next == null) return 'Përfundo';
    if (next.$1 != at.$1) return 'Vazhdo: ${plan.parts[next.$1].title}';
    return 'Rekati ${next.$2 + 1}: ${plan.parts[next.$1].rekats[next.$2].text?.short ?? 'vetëm El-Fatiha'}';
  }
}

TextStyle _letters(double size, double weight, Color color, double height) =>
    vt(size, weight, color: color, height: height).copyWith(fontFamily: 'VaktetSuret');

const _rules = {
  'h': Color(0xFF8CC8FF),
  'q': Color(0xFFFF9A94),
  'g': Color(0xFF7FE8A8),
  'm': Color(0xFFE0B0FF),
  's': Color(0x80FFFFFF),
};
final _rule = RegExp(r'\{([hqgms])\|([^}]*)\}');

/// Text with its tajweed letters in colour. Only the colour changes, so Arabic letters stay joined.
List<InlineSpan> tajweedSpans(String text, {required bool colours}) {
  if (!colours) return [TextSpan(text: text.replaceAllMapped(_rule, (m) => m[2]!))];
  final out = <InlineSpan>[];
  var from = 0;
  for (final m in _rule.allMatches(text)) {
    if (m.start > from) out.add(TextSpan(text: text.substring(from, m.start)));
    out.add(
      TextSpan(
        text: m[2],
        style: TextStyle(color: _rules[m[1]]),
      ),
    );
    from = m.end;
  }
  if (from < text.length) out.add(TextSpan(text: text.substring(from)));
  return out;
}

/// The verses, each in the texts that are turned on.
class _Verses extends StatelessWidget {
  const _Verses({required this.text, required this.look, this.marks = true, this.dim = false});

  final Surah text;
  final SuretLook look;
  final bool marks, dim;

  @override
  Widget build(BuildContext context) {
    final size = look.size * (dim ? .82 : 1);
    final ink = dim ? const Color(0xC7FFFFFF) : _white;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < text.letters.length; i++)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (look.arabic)
                  Text.rich(
                    TextSpan(children: tajweedSpans(text.arabic[i], colours: look.tajweed)),
                    textDirection: TextDirection.rtl,
                    textAlign: TextAlign.right,
                    style: TextStyle(fontFamily: 'VaktetAmiri', fontSize: size * 1.3, height: 1.95, color: ink),
                  ),
                if (look.letters)
                  Text.rich(
                    TextSpan(
                      children: [
                        ...tajweedSpans(text.letters[i], colours: look.tajweed),
                        if (marks) _mark(i, size),
                      ],
                    ),
                    style: _letters(size, 650, ink, 1.42),
                  ),
                if (look.albanian)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: text.albanian[i]),
                          if (marks && !look.letters) _mark(i, size),
                        ],
                      ),
                      style: _letters(size * .68, 550, _soft, 1.42),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  TextSpan _mark(int i, double size) => TextSpan(
    text: '  ${text.number(i)}',
    style: TextStyle(fontSize: size * .58, color: const Color(0xB3F5D27E)),
  );
}

/// A part of the prayer in the list: its rekats, each with its surah and how it begins.
class _PartCard extends StatelessWidget {
  const _PartCard({required this.part, required this.tajweed, required this.onTap});

  final PrayerPart part;
  final bool tajweed;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final alone = [
      for (var r = 0; r < part.rekats.length; r++)
        if (part.rekats[r].surah == null) r + 1,
    ];
    final note =
        part.note ??
        (alone.isEmpty ? null : '${alone.length == 1 ? 'Rekati' : 'Rekatet'} ${alone.join(' dhe ')}: vetëm El-Fatiha');
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(part.title, style: vt(15.5, 800, color: _white, height: 1.3)),
                ),
                Text(part.badge, style: vt(12.5, 650, color: _gold, height: 1.3)),
              ],
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0x14FFFFFF),
              borderRadius: BorderRadius.circular(Shape.card),
              border: Border.all(color: const Color(0x24FFFFFF)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var r = 0; r < part.rekats.length; r++)
                  if (part.rekats[r].text case final s?) ...[
                    if (r > 0) Container(height: 1, color: const Color(0x1FFFFFFF)),
                    Tap(
                      onTap: () => onTap(r),
                      label: 'Rekati ${r + 1}, ${s.name}',
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 11, 14, 11),
                        child: Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              alignment: Alignment.center,
                              decoration: const BoxDecoration(color: Color(0x2BF5D27E), shape: BoxShape.circle),
                              child: Text('${r + 1}', style: vt(14, 850, color: _gold, height: 1.2)),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(text: s.name),
                                        TextSpan(text: '  ${s.meaning}', style: _letters(12.5, 550, _soft, 1.35)),
                                        if (part.rekats[r].kunutAfter)
                                          TextSpan(text: '  + Kunuti', style: _letters(12.5, 700, _gold, 1.35)),
                                      ],
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: _letters(16.5, 800, _white, 1.35),
                                  ),
                                  Text.rich(
                                    TextSpan(children: tajweedSpans(s.letters.join('  '), colours: tajweed)),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: _letters(13.5, 600, const Color(0xD9FFFFFF), 1.45),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            SvgIcon(VIcon.stepNext, size: 14, color: const Color(0x99FFFFFF)),
                          ],
                        ),
                      ),
                    ),
                  ],
                if (note != null) ...[
                  if (part.rekats.isNotEmpty) Container(height: 1, color: const Color(0x1FFFFFFF)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
                    child: Text(note, style: vt(13.5, 600, color: _soft, height: 1.4)),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A text that opens under its title.
class _Fold extends StatelessWidget {
  const _Fold({required this.title, required this.open, required this.child, this.note, this.onTap});

  final String title;
  final String? note;
  final bool open;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final head = Padding(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      child: Row(
        children: [
          Text(title, style: vt(15, 800, color: _gold, height: 1.3)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(note ?? '', style: vt(12.5, 550, color: _soft, height: 1.3)),
          ),
          if (onTap != null) SvgIcon(open ? VIcon.chevUp : VIcon.chevDown, size: 16, color: _soft),
        ],
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(Shape.card),
        border: Border.all(color: const Color(0x24FFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          onTap == null ? head : Tap(onTap: onTap!, label: title, child: head),
          Reveal(
            visible: open,
            child: Padding(padding: const EdgeInsets.fromLTRB(10, 2, 10, 0), child: child),
          ),
        ],
      ),
    );
  }
}

/// The texts, the colours and the size.
class _LookPanel extends StatelessWidget {
  const _LookPanel({required this.look});

  final SuretLook look;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _Choice(
                label: 'Shqiptimi',
                selected: look.letters,
                onTap: () => look.show(letters: !look.letters),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _Choice(
                label: 'Arabisht',
                selected: look.arabic,
                onTap: () => look.show(arabic: !look.arabic),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _Choice(
                label: 'Shqip',
                selected: look.albanian,
                onTap: () => look.show(albanian: !look.albanian),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: _Choice(
                label: 'Ngjyrat e texhvidit',
                selected: look.tajweed,
                onTap: () => look.setTajweed(!look.tajweed),
              ),
            ),
            const SizedBox(width: 6),
            _Choice(
              label: 'A−',
              semantics: 'Shkronja më të vogla',
              selected: false,
              wide: 52,
              onTap: () => look.setSize(look.size - 2),
            ),
            const SizedBox(width: 6),
            _Choice(
              label: 'A+',
              semantics: 'Shkronja më të mëdha',
              selected: false,
              wide: 52,
              onTap: () => look.setSize(look.size + 2),
            ),
          ],
        ),
      ],
    ),
  );
}

class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.selected, required this.onTap, this.semantics, this.wide});

  final String label;
  final String? semantics;
  final bool selected;
  final double? wide;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    child: Tap(
      onTap: onTap,
      label: semantics ?? label,
      child: Container(
        width: wide,
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
        alignment: wide == null ? Alignment.center : null,
        decoration: BoxDecoration(
          color: selected ? const Color(0x30F5D27E) : const Color(0x16FFFFFF),
          borderRadius: BorderRadius.circular(Shape.inner),
          border: Border.all(color: selected ? const Color(0x99F5D27E) : const Color(0x28FFFFFF)),
        ),
        child: Text(
          label,
          maxLines: 1,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: vt(13.5, selected ? 800 : 650, color: selected ? _gold : const Color(0xC7FFFFFF), height: 1.2),
        ),
      ),
    ),
  );
}
