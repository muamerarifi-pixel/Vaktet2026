import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'src/app.dart';
import 'src/state/app_controller.dart';
import 'src/ui/frames.dart';
import 'src/ui/shaders.dart';

/// For testing only: `--dart-define=VAKTET_NOW=2026-10-03T16:38:00Z` starts the app's clock at that instant.
int Function()? _testClock() {
  const start = String.fromEnvironment('VAKTET_NOW');
  if (start.isEmpty) return null;
  final from = DateTime.parse(start).millisecondsSinceEpoch;
  final watch = Stopwatch()..start();
  return () => from + watch.elapsedMilliseconds;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Draw behind the status and navigation bars on mobile (the sky runs to the edges).
  if (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS)) {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  // the sky's programs, ready for the first frame (a slow phone doesn't wait for them: they come in a moment later)
  final programs = SkyShaders.load().timeout(const Duration(milliseconds: 600), onTimeout: () {});
  final prefs = await SharedPreferences.getInstance();
  await programs;
  Frames.shared.start();
  runApp(
    VaktetApp(
      controller: AppController(prefs: prefs, clock: _testClock()),
    ),
  );
}
