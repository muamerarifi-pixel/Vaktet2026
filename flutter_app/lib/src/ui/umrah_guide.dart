import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state/app_controller.dart';
import 'dhikr.dart';
import 'glass.dart';
import 'svg_icon.dart';
import 'text.dart';
import 'widgets.dart';

class _UmrahStep {
  const _UmrahStep({
    required this.id,
    required this.title,
    required this.detail,
    this.launchMode,
    this.launchLabel,
  });

  final String id;
  final String title;
  final String detail;
  final DhikrMode? launchMode;
  final String? launchLabel;
}

class _UmrahDua {
  const _UmrahDua({
    required this.title,
    required this.context,
    required this.arabic,
    required this.translit,
    required this.meaning,
  });

  final String title;
  final String context;
  final String arabic;
  final String translit;
  final String meaning;
}

const List<_UmrahStep> _umrahSteps = [
  _UmrahStep(
    id: 'ihram',
    title: '1. Ihrami dhe Nijeti (në Mikat)',
    detail: 'Pastroheni, vishni ihramin dhe bëni nijetin e Umres: „LebbejkAllahumme Umreten“.',
  ),
  _UmrahStep(
    id: 'telbije',
    title: '2. Këndimi i Telbijes',
    detail: 'Këndoni Telbijen gjatë rrugës për në Mekë deri në momentin që filloni Tavafin.',
  ),
  _UmrahStep(
    id: 'haram',
    title: '3. Hyrja në Mesxhidi Haram',
    detail: 'Hyni me këmbën e djathtë duke thënë duanë e hyrjes në xhami, me qetësi e përulësi.',
  ),
  _UmrahStep(
    id: 'tawaf',
    title: '4. Tavafi — 7 rrethe rreth Qabes',
    detail: 'Filloni te vija e Haxherul Esvedit (drita e gjelbër), duke e mbajtur Qaben në krahun e majtë.',
    launchMode: DhikrMode.tawaf,
    launchLabel: 'Hap numëruesin e Tavafit (1–7)',
  ),
  _UmrahStep(
    id: 'zemzem',
    title: '5. 2 Rekate dhe Uji Zemzem',
    detail: 'Falni 2 rekate pas Mekamit të Ibrahimit (ose kudo në Haram) dhe pini ujë Zemzem me dua.',
  ),
  _UmrahStep(
    id: 'sai',
    title: '6. Saji — 7 xhiro mes Safasë dhe Merves',
    detail: 'Filloni te Safaja dhe përfundoni te Merveja (numrat tek: Safa → Merve, numrat çift: Merve → Safa).',
    launchMode: DhikrMode.sai,
    launchLabel: 'Hap numëruesin e Sajit (1–7)',
  ),
  _UmrahStep(
    id: 'halk',
    title: '7. Qethja ose Shkurtimi (Halk / Taksir)',
    detail: 'Burrat qethen ose i shkurtojnë flokët njëtrajtësisht; gratë shkurtojnë rreth 1–2 cm. Umreja u plotësua!',
  ),
];

const List<_UmrahDua> _umrahDuas = [
  _UmrahDua(
    title: 'Nijeti i Umres',
    context: 'Në Mikat',
    arabic: 'لَبَّيْكَ اللَّهُمَّ عُمْرَةً',
    translit: 'LebbejkAllahumme Umreten.',
    meaning: 'Të përgjigjem o Allah, duke bërë Umre.',
  ),
  _UmrahDua(
    title: 'Telbija',
    context: 'Nga Mikati deri në fillim të Tavafit',
    arabic: 'لَبَّيْكَ اللَّهُمَّ لَبَّيْكَ، لَبَّيْكَ لَا شَرِيكَ لَكَ لَبَّيْكَ، إِنَّ الْحَمْدَ وَالنِّعْمَةَ لَكَ وَالْمُلْكَ، لَا شَرِيكَ لَكَ',
    translit:
        'LebbejkAllahumme lebbejk, lebbejke la sherike leke lebbejk. Innel-hamde ven-ni\'mete leke vel-mulk, la sherike lek.',
    meaning:
        'Të përgjigjem o Allah, të përgjigjem! Ti nuk ke ortak, të përgjigjem! Vërtet falënderimi, mirësia dhe sundimi të takojnë vetëm Ty, Ti nuk ke ortak.',
  ),
  _UmrahDua(
    title: 'Hyrja në Xhami',
    context: 'Me këmbën e djathtë',
    arabic: 'بِسْمِ اللَّهِ، وَالصَّلَاةُ وَالسَّلَامُ عَلَى رَسُولِ اللَّهِ، اللَّهُمَّ افْتَحْ لِي أَبْوَابَ رَحْمَتِكَ',
    translit: 'Bismil-lah, ves-salatu ves-selamu ala Resulil-lah. Allahummeftah li ebvabe rahmetik.',
    meaning: 'Me emrin e Allahut, salavatet dhe selamet qofshin mbi të Dërguarin e Allahut. O Allah, m\'i hap dyert e mëshirës Sate.',
  ),
  _UmrahDua(
    title: 'Fillimi i rrethit të Tavafit',
    context: 'Përballë Haxherul Esvedit',
    arabic: 'بِسْمِ اللَّهِ وَاللَّهُ أَكْبَرُ',
    translit: 'Bismil-lahi vallahu ekber.',
    meaning: 'Me emrin e Allahut dhe Allahu është më i Madhi.',
  ),
  _UmrahDua(
    title: 'Mes Ruknit Jeman dhe Haxherul Esvedit',
    context: 'Në fund të çdo rrethi të Tavafit',
    arabic: 'رَبَّنَا آتِنَا فِي الدُّنْيَا حَسَنَةً وَفِي الْآخِرَةِ حَسَنَةً وَقِنَا عَذَابَ النَّارِ',
    translit: 'Rabbena atina fid-dunja haseneten ve fil-ahireti haseneten ve kina adhaben-nar.',
    meaning: 'Zoti ynë! Na jep të mira në këtë botë dhe të mira në botën tjetër, dhe na ruaj nga dënimi i Zjarrit.',
  ),
  _UmrahDua(
    title: 'Kur pihet ujë Zemzem',
    context: 'Pas 2 rekateve të Tavafit',
    arabic: 'اللَّهُمَّ إِنِّي أَسْأَلُكَ عِلْمًا نَافِعًا، وَرِزْقًا وَاسِعًا، وَشِفَاءً مِنْ كُلِّ دَاءٍ',
    translit: 'Allahumme inni es\'eluke ilmen nafi\'an, ve rizkan vasi\'an, ve shifa\'en min kul-li da\'.',
    meaning: 'O Allah, të lutem për dije të dobishme, furnizim të bollshëm dhe shërim nga çdo sëmundje.',
  ),
  _UmrahDua(
    title: 'Duke u ngjitur në Safa',
    context: 'Në fillim të Sajit (1 herë)',
    arabic: 'إِنَّ الصَّفَا وَالْمَرْوَةَ مِن شَعَائِرِ اللَّهِ',
    translit: 'Innes-Safa vel-Mervete min she\'airil-lah. Ebdeu bima bedeAllahu bih.',
    meaning: 'Vërtet Safaja dhe Merveja janë prej shenjave të Allahut. Filloj me atë me të cilën filloi Allahu.',
  ),
  _UmrahDua(
    title: 'Dhikri mbi Safa dhe Merve',
    context: 'Me fytyrë nga Qabja, 3 herë + dua personale',
    arabic:
        'لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ، أَنْجَزَ وَعْدَهُ، وَنَصَرَ عَبْدَهُ، وَهَزَمَ الْأَحْزَابَ وَحْدَهُ',
    translit:
        'La ilahe il-lAllahu vahdehu la sherike leh, lehul-mulku ve lehul-hamdu ve huve ala kul-li shej\'in kadir. La ilahe il-lAllahu vahdeh, enxheze va\'deh, ve nesare abdeh, ve hezemel-ahzabe vahdeh.',
    meaning:
        'Nuk ka të adhuruar tjetër me të drejtë përveç Allahut Një, i Cili nuk ka ortak; Atij i takon sundimi dhe falënderimi dhe Ai është i Plotfuqishëm mbi çdo gjë. Ai e përmbushi premtimin e Tij, e ndihmoi robin e Tij dhe i mposhti i Vetëm aleatët.',
  ),
  _UmrahDua(
    title: 'Selami në Xhaminë e Profetit ﷺ',
    context: 'Në Medinë (Revda / pranë varrit të Profetit ﷺ)',
    arabic: 'السَّلَامُ عَلَيْكَ يَا رَسُولَ اللَّهِ وَرَحْمَةُ اللَّهِ وَبَرَكَاتُهُ',
    translit: 'Es-selamu alejke ja ResulAllah ve rahmetullahi ve berekatuhu.',
    meaning: 'Paqja, mëshira dhe bekimet e Allahut qofshin mbi ty, o i Dërguari i Allahut.',
  ),
];

/// Opens the offline Umrah Guide & Duas frosted modal sheet.
void showUmrahGuide(BuildContext context, AppController controller) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x8A000000),
    builder: (_) => _UmrahGuideSheet(controller: controller),
  );
}

enum _UmrahTab { steps, duas }

class _UmrahGuideSheet extends StatefulWidget {
  const _UmrahGuideSheet({required this.controller});

  final AppController controller;

  @override
  State<_UmrahGuideSheet> createState() => _UmrahGuideSheetState();
}

class _UmrahGuideSheetState extends State<_UmrahGuideSheet> {
  _UmrahTab _tab = _UmrahTab.steps;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final bottom = MediaQuery.paddingOf(context).bottom;

    return DraggableScrollableSheet(
      initialChildSize: 0.84,
      minChildSize: 0.50,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scroll) {
        return ListenableBuilder(
          listenable: c.settingsVersion,
          builder: (context, _) {
            final done = c.umrahStepsDone;
            return FrostedGlass(
              radius: 28,
              sigma: 22,
              tint: const Color(0xCC0D1322),
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0x40FFFFFF),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 16, 10),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Udhëzuesi i Umres',
                                style: vt(19, 850, color: Colors.white, height: 1.25),
                              ),
                              Text(
                                'Punon 100% pa internet · Mekë & Medinë',
                                style: vt(12.5, 550, color: const Color(0x9EFFFFFF), height: 1.3),
                              ),
                            ],
                          ),
                        ),
                        RoundIconButton(
                          icon: VIcon.close,
                          label: 'Mbyll',
                          onSky: true,
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: _TabPill(
                            label: 'Hapat (${done.length}/${_umrahSteps.length})',
                            selected: _tab == _UmrahTab.steps,
                            onTap: () => setState(() => _tab = _UmrahTab.steps),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _TabPill(
                            label: 'Duatë (${_umrahDuas.length})',
                            selected: _tab == _UmrahTab.duas,
                            onTap: () => setState(() => _tab = _UmrahTab.duas),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      controller: scroll,
                      padding: EdgeInsets.fromLTRB(20, 2, 20, 20 + bottom),
                      children: [
                        if (_tab == _UmrahTab.steps) ...[
                          for (final step in _umrahSteps)
                            _StepCard(
                              step: step,
                              checked: done.contains(step.id),
                              onToggle: () {
                                if (c.on(Feature.haptics)) HapticFeedback.selectionClick();
                                c.toggleUmrahStep(step.id);
                              },
                              onLaunchMode: step.launchMode == null
                                  ? null
                                  : () {
                                      if (c.on(Feature.haptics)) HapticFeedback.lightImpact();
                                      c.setDhikrMode(step.launchMode!);
                                      Navigator.of(context).pop();
                                    },
                            ),
                          if (done.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Center(
                              child: PillButton(
                                label: 'Rifillo listën e hapave',
                                onSky: true,
                                fontSize: 13,
                                onTap: () {
                                  if (c.on(Feature.haptics)) HapticFeedback.selectionClick();
                                  c.resetUmrahSteps();
                                },
                              ),
                            ),
                          ],
                        ] else ...[
                          for (final dua in _umrahDuas) _DuaCard(dua: dua),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _TabPill extends StatelessWidget {
  const _TabPill({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tap(
      onTap: onTap,
      label: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 9),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? const Color(0x30F5D27E) : const Color(0x16FFFFFF),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? const Color(0x99F5D27E) : const Color(0x28FFFFFF)),
        ),
        child: Text(
          label,
          style: vt(
            13.5,
            selected ? 800 : 600,
            color: selected ? const Color(0xFFFFE6A8) : const Color(0xC7FFFFFF),
            height: 1.2,
          ),
        ),
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.step,
    required this.checked,
    required this.onToggle,
    this.onLaunchMode,
  });

  final _UmrahStep step;
  final bool checked;
  final VoidCallback onToggle;
  final VoidCallback? onLaunchMode;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: checked ? const Color(0x18F5D27E) : const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: checked ? const Color(0x66F5D27E) : const Color(0x22FFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Tap(
            onTap: onToggle,
            label: step.title,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.only(top: 2),
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: checked ? const Color(0xE8F5D27E) : Colors.transparent,
                      border: Border.all(
                        color: checked ? const Color(0xFFF5D27E) : const Color(0x66FFFFFF),
                        width: 1.5,
                      ),
                    ),
                    child: checked
                        ? const Icon(Icons.check_rounded, size: 14, color: Color(0xFF101624))
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          step.title,
                          style: vt(
                            14.5,
                            780,
                            color: checked ? const Color(0xFFFFE6A8) : Colors.white,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          step.detail,
                          style: vt(
                            13,
                            500,
                            color: checked ? const Color(0xB3FFF4D6) : const Color(0xB8FFFFFF),
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (onLaunchMode != null && step.launchLabel != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(48, 0, 14, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Tap(
                  onTap: onLaunchMode!,
                  label: step.launchLabel!,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0x24F5D27E),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: const Color(0x66F5D27E)),
                    ),
                    child: Text(
                      step.launchLabel!,
                      style: vt(12, 750, color: const Color(0xFFFFE6A8), height: 1.25),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DuaCard extends StatelessWidget {
  const _DuaCard({required this.dua});

  final _UmrahDua dua;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0x24FFFFFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(dua.title, style: vt(14.5, 800, color: const Color(0xFFFFE6A8), height: 1.3)),
              ),
              const SizedBox(width: 8),
              Text(dua.context, style: vt(11.5, 600, color: const Color(0x8FFFFFFF), height: 1.25)),
            ],
          ),
          const SizedBox(height: 10),
          Directionality(
            textDirection: TextDirection.rtl,
            child: Text(
              dua.arabic,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 21,
                height: 1.7,
                fontWeight: FontWeight.w500,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            dua.translit,
            style: vt(13.5, 650, color: const Color(0xEBFFFFFF), height: 1.45),
          ),
          const SizedBox(height: 4),
          Text(
            dua.meaning,
            style: vt(12.5, 500, color: const Color(0xA6FFFFFF), height: 1.4),
          ),
        ],
      ),
    );
  }
}
