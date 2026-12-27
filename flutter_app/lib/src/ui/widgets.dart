import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../logic/cities.dart';
import 'colors.dart';
import 'glass.dart';
import 'haptics.dart';
import 'svg_icon.dart';
import 'text.dart';

const Color _white = Color(0xFFFFFFFF);

/// Makes a widget tappable with an accessible name. It gives under the finger at once, springs back when it is let
/// go, and ticks, so every tap is felt before anything else has happened.
class Tap extends StatefulWidget {
  const Tap({super.key, required this.onTap, required this.label, required this.child, this.button = true});

  final VoidCallback onTap;
  final String label;
  final Widget child;
  final bool button;

  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> with SingleTickerProviderStateMixin {
  /// 0 at rest, 1 pressed; a quick spring lets it swing a little past rest.
  late final AnimationController _press = AnimationController.unbounded(vsync: this);
  static const _spring = SpringDescription(mass: 1, stiffness: 620, damping: 26);

  void _down(TapDownDetails _) {
    if (MediaQuery.disableAnimationsOf(context)) return;
    _press.animateTo(1, duration: const Duration(milliseconds: 70), curve: Curves.easeOut);
  }

  void _up() {
    if (_press.value == 0 && !_press.isAnimating) return;
    _press
        .animateWith(
          SpringSimulation(_spring, _press.value, 0, 0, tolerance: const Tolerance(distance: .002, velocity: .02)),
        )
        .whenCompleteOrCancel(() {
          if (mounted && !_press.isAnimating && _press.value.abs() < .01) _press.value = 0;
        });
  }

  void _tap() {
    Haptics.tick();
    widget.onTap();
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: widget.button,
    label: widget.label,
    excludeSemantics: true,
    onTap: widget.onTap,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tap,
      onTapDown: _down,
      onTapUp: (_) => _up(),
      onTapCancel: _up,
      child: ScaleTransition(scale: _press.drive(Tween(begin: 1, end: .94)), child: widget.child),
    ),
  );
}

/// The 40px round button of the header (settings, close).
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({super.key, required this.icon, required this.label, required this.onTap, this.onSky = false});

  final VIcon icon;
  final String label;
  final VoidCallback onTap;
  final bool onSky;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final sign = SizedBox(
      width: 42,
      height: 42,
      child: Center(child: SvgIcon(icon, size: 19, color: onSky ? _white : c.ink)),
    );
    return Tap(
      onTap: onTap,
      label: label,
      child: onSky ? Glass(child: sign) : _PagePill(child: sign),
    );
  }
}

/// A pill on a page that is not the sky.
class _PagePill extends StatelessWidget {
  const _PagePill({required this.child, this.padding = EdgeInsets.zero});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Shape.pill),
        color: c.surface,
        border: Border.all(color: c.line),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// The 40px arrows for the previous / next day or month.
class StepButton extends StatelessWidget {
  const StepButton({super.key, required this.next, required this.label, required this.onTap, this.onSky = false});

  final bool next;
  final String label;
  final VoidCallback onTap;
  final bool onSky;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tap(
      onTap: onTap,
      label: label,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Center(
          child: SvgIcon(
            next ? VIcon.stepNext : VIcon.stepPrev,
            size: 18,
            color: onSky ? const Color(0xD1FFFFFF) : c.muted,
          ),
        ),
      ),
    );
  }
}

/// A pill-shaped button: the day's "back to today", the tips toggle, "hide the prayer times".
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.onSky = false,
    this.fontSize = 14,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
    this.expand = false,
    this.semanticsLabel,
  });

  final String label;
  final VoidCallback onTap;
  final VIcon? icon;
  final bool onSky;
  final double fontSize;
  final EdgeInsets padding;
  final bool expand;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = onSky ? _white : c.accent;
    Widget row = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[SvgIcon(icon!, size: 19, color: fg), const SizedBox(width: 8)],
        Flexible(
          child: Text(
            label,
            style: vt(fontSize, 750, color: fg, height: 1.5),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    return Tap(
      onTap: onTap,
      label: semanticsLabel ?? label,
      child: onSky ? Glass(padding: padding, child: row) : _PagePill(padding: padding, child: row),
    );
  }
}

final String _widestCity = cities.reduce((a, b) => a.name.length >= b.name.length ? a : b).name;

/// The city picker: a pill that opens the list of the cities.
class CityPicker extends StatelessWidget {
  const CityPicker({super.key, required this.city, required this.onSelected, this.onSky = false});

  final City city;
  final ValueChanged<City> onSelected;
  final bool onSky;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = onSky ? _white : c.ink;
    const padding = EdgeInsets.fromLTRB(17, 10, 37, 9);
    final name = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .52 - padding.horizontal),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // the pill is as wide as the longest city, so it does not change size when the city does
          Opacity(
            opacity: 0,
            child: Text(_widestCity, maxLines: 1, overflow: TextOverflow.ellipsis, style: vt(15, 750, height: 1.5)),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.12),
                    end: Offset.zero,
                  ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
                  child: child,
                ),
              ),
              child: Text(
                city.name,
                key: ValueKey(city.id),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: vt(15, 750, color: fg, height: 1.5),
              ),
            ),
          ),
          Positioned(
            right: -22,
            top: 0,
            bottom: 0,
            child: Center(child: SvgIcon(VIcon.chevDown, size: 14, color: onSky ? const Color(0xCCFFFFFF) : c.muted)),
          ),
        ],
      ),
    );
    return Tap(
      onTap: () => _choose(context),
      label: 'Qyteti: ${city.name}',
      child: onSky ? Glass(padding: padding, child: name) : _PagePill(padding: padding, child: name),
    );
  }

  Future<void> _choose(BuildContext context) async {
    final picked = await showGlassSheet<City>(context, (_) => _CityList(city: city));
    if (picked != null) onSelected(picked);
  }
}

/// The cities, on the same sheet as everything else.
class _CityList extends StatelessWidget {
  const _CityList({required this.city});

  final City city;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget heading(String text, Color color) => Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      child: Text(text, style: vt(11.5, 800, color: color, ls: .08, height: 1.3)),
    );
    Widget tile(City item) {
      final on = item.id == city.id;
      return Tap(
        onTap: () => Navigator.of(context).pop(item),
        label: item.name,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: on ? const Color(0x2EFFFFFF) : null,
            borderRadius: BorderRadius.circular(Shape.inner),
            border: Border.all(color: on ? const Color(0x33FFFFFF) : Colors.transparent),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.name, style: vt(16, on ? 850 : 680, color: _white, height: 1.3)),
                    if (item.subtitle != null)
                      Text(item.subtitle!, style: vt(12, 550, color: const Color(0x9EFFFFFF), height: 1.3)),
                  ],
                ),
              ),
              if (on) SvgIcon(VIcon.check, size: 19, color: c.accent),
            ],
          ),
        ),
      );
    }

    return GlassSheet(
      title: 'Qyteti',
      child: ListView(
        shrinkWrap: true,
        padding: EdgeInsets.fromLTRB(12, 0, 12, 14 + MediaQuery.paddingOf(context).bottom),
        children: [
          heading('KOSOVË · TAKVIMI I BIK', const Color(0x9EFFFFFF)),
          for (final item in cities)
            if (!item.isUmrah) tile(item),
          heading('UMRE · ARABIA SAUDITE', const Color(0xFFFFE6A8)),
          for (final item in cities)
            if (item.isUmrah) tile(item),
        ],
      ),
    );
  }
}

/// The app's name with its crescent.
class Brand extends StatelessWidget {
  const Brand({super.key, this.onSky = false, this.wordmark = true});

  final bool onSky;

  /// Without it only the sign shows, where the header has no room for the name.
  final bool wordmark;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgIcon(VIcon.brand, size: 22, color: onSky ? _white : c.accent),
        if (wordmark) ...[
          const SizedBox(width: 8),
          Text(
            'Vaktet',
            style: vt(
              17,
              850,
              color: onSky ? _white : c.ink,
              ls: -.01,
              height: 1.5,
              shadows: onSky ? const [Shadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 1))] : null,
            ),
          ),
        ],
      ],
    );
  }
}

// ---------- Sheets ----------

/// Opens a sheet over whatever is on the screen: the settings, Muhasebe, the Umrah guide, the Sun and the Moon. They
/// all come up the same way, on the same glass.
Future<T?> showGlassSheet<T>(BuildContext context, WidgetBuilder builder) {
  Haptics.light();
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    barrierColor: const Color(0x66040815),
    constraints: const BoxConstraints(maxWidth: 560),
    sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: Duration(milliseconds: 380),
            reverseDuration: Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          ),
    builder: builder,
  );
}

/// A sheet: the frosted glass, the handle, its name and the way to close it, and [child] under them.
class GlassSheet extends StatelessWidget {
  const GlassSheet({super.key, required this.title, this.subtitle, required this.child, this.fill = false});

  final String title;
  final String? subtitle;
  final Widget child;

  /// [child] takes all the height there is (a sheet that is dragged); otherwise the sheet is as tall as it needs.
  final bool fill;

  @override
  Widget build(BuildContext context) => FrostedGlass(
    top: true,
    tint: const Color(0xB80B1124),
    child: Column(
      mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        const SheetHandle(),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(title, style: vt(20, 850, color: _white, ls: -.01, height: 1.25)),
                    ),
                    if (subtitle != null)
                      Text(subtitle!, style: vt(12.5, 550, color: const Color(0x9EFFFFFF), height: 1.35)),
                  ],
                ),
              ),
              RoundIconButton(icon: VIcon.close, label: 'Mbyll', onSky: true, onTap: () => Navigator.of(context).pop()),
            ],
          ),
        ),
        fill ? Expanded(child: child) : Flexible(child: child),
      ],
    ),
  );
}

/// The short bar at the top of a sheet that is swiped.
class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 40,
      height: 4.5,
      decoration: BoxDecoration(color: const Color(0x59FFFFFF), borderRadius: BorderRadius.circular(Shape.pill)),
    ),
  );
}

// ---------- Motion ----------

/// How long the show/hide animations take.
const Duration kMotion = Duration(milliseconds: 420);

/// [kMotion], or nothing when the phone asks for less motion.
Duration motion(BuildContext context) => MediaQuery.disableAnimationsOf(context) ? Duration.zero : kMotion;

/// Shows or hides [child]: its height slides open (or closed) from the top while it fades.
class Reveal extends StatelessWidget {
  const Reveal({super.key, required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: motion(context),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: const Interval(.25, 1)),
        child: SizeTransition(sizeFactor: animation, alignment: Alignment.topCenter, child: child),
      ),
      layoutBuilder: (current, previous) =>
          Stack(alignment: Alignment.topCenter, fit: StackFit.passthrough, children: [...previous, ?current]),
      child: visible
          ? KeyedSubtree(key: const ValueKey(true), child: child)
          : const SizedBox(key: ValueKey(false), width: double.infinity),
    );
  }
}

/// Cross-fades to a new [child] whenever [value] changes. Every change gets a key of its own, so going quickly
/// back to a value that is still fading out never puts two children with the same key on the screen.
class FadeSwap extends StatefulWidget {
  const FadeSwap({super.key, required this.value, required this.duration, required this.child, this.expand = false});

  final Object value;
  final Duration duration;
  final Widget child;

  /// The children fill the space (a full-screen sky) instead of being centred.
  final bool expand;

  @override
  State<FadeSwap> createState() => _FadeSwapState();
}

class _FadeSwapState extends State<FadeSwap> {
  late Object _value = widget.value;
  int _changes = 0;

  @override
  void didUpdateWidget(FadeSwap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _value) {
      _value = widget.value;
      _changes++;
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : widget.duration,
    switchInCurve: Curves.easeOut,
    switchOutCurve: Curves.easeIn,
    layoutBuilder: (current, previous) => Stack(
      fit: widget.expand ? StackFit.expand : StackFit.loose,
      alignment: Alignment.center,
      children: [...previous, ?current],
    ),
    child: KeyedSubtree(key: ValueKey(_changes), child: widget.child),
  );
}
