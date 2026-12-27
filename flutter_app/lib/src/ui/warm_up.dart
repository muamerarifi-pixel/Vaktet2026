import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'sheet.dart';

/// Builds and paints each of [pages] once under the sky, where nobody sees it, right after the app has opened.
///
/// The first time a card shows, its fonts are read and every letter is drawn for the first time, and that takes as long as
/// a dozen frames: the phone would skip them just as the card starts to slide. The sky holds still until this is
/// over (a moment), so nothing stutters meanwhile; a finger on the screen goes first.
class WarmUp extends StatefulWidget {
  const WarmUp({super.key, required this.pages, required this.onDone});

  /// Off in the tests that count what is on the screen.
  static bool enabled = true;

  final List<WidgetBuilder> pages;
  final VoidCallback onDone;

  @override
  State<WarmUp> createState() => _WarmUpState();
}

class _WarmUpState extends State<WarmUp> {
  /// The sky comes first: it is on the screen for a few frames before this begins.
  int _at = -3;

  @override
  void initState() {
    super.initState();
    _next();
  }

  void _next() {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_at + 1 >= widget.pages.length) return widget.onDone();
      if (SkyRest.shared.resting) return _next();
      setState(() => _at++);
      _next();
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) => _at < 0
      ? const SizedBox.expand()
      : IgnorePointer(
          child: ExcludeSemantics(
            child: ExcludeFocus(
              child: TickerMode(
                enabled: false,
                child: RepaintBoundary(
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: Alignment.topCenter,
                      maxHeight: double.infinity,
                      minHeight: 0,
                      child: SizedBox(
                        key: ValueKey(_at),
                        height: MediaQuery.sizeOf(context).height,
                        child: Material(
                          type: MaterialType.transparency,
                          child: Align(alignment: Alignment.topCenter, child: widget.pages[_at](context)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
}
