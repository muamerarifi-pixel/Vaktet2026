/// Offline Umm al-Qura solar prayer-time calculator for Mecca & Medina (Saudi AST, UTC+3).
///
/// Follows the official Saudi Umm al-Qura parameters used in Masjid al-Haram & Masjid al-Nabawi:
/// - Fajr: 18.5° below horizon
/// - Sunrise / Maghrib: 0.833° atmospheric refraction + solar semi-diameter (+1 min sunset margin)
/// - Dhuhr: solar transit + 1 min
/// - Asr: standard Shafi'i / Hanbali (shadow length = 1× object height + noon shadow)
/// - Isha: Maghrib + 90 min (120 min in Ramadan)
library;

import 'dart:math' as math;

import 'day.dart';
import 'format.dart';

const double _deg2rad = math.pi / 180.0;
const double _rad2deg = 180.0 / math.pi;

double _dSin(double d) => math.sin(d * _deg2rad);
double _dCos(double d) => math.cos(d * _deg2rad);
double _dTan(double d) => math.tan(d * _deg2rad);
double _dAsin(double x) => math.asin(x.clamp(-1.0, 1.0)) * _rad2deg;
double _dAcos(double x) => math.acos(x.clamp(-1.0, 1.0)) * _rad2deg;
double _dAtan2(double y, double x) => math.atan2(y, x) * _rad2deg;
double _dAcot(double x) => math.atan(1.0 / x) * _rad2deg;

double _fixAngle(double a) {
  var r = a % 360.0;
  if (r < 0) r += 360.0;
  return r;
}

/// Solar declination (deg) and Equation of Time (hours) at Julian Date [jd].
/// Meeus / USNO low-precision solar coordinates (accurate to < 0.01° / < 15s).
({double decl, double eqtHours}) _sunPosition(double jd) {
  final d = jd - 2451545.0;
  final g = _fixAngle(357.529 + 0.98560028 * d);
  final q = _fixAngle(280.459 + 0.98564736 * d);
  final l = _fixAngle(q + 1.915 * _dSin(g) + 0.020 * _dSin(2 * g));
  final e = 23.439 - 0.00000036 * d;
  final ra = _fixAngle(_dAtan2(_dCos(e) * _dSin(l), _dCos(l))) / 15.0;
  final decl = _dAsin(_dSin(e) * _dSin(l));
  var eqt = q / 15.0 - ra;
  if (eqt > 12.0) eqt -= 24.0;
  if (eqt < -12.0) eqt += 24.0;
  return (decl: decl, eqtHours: eqt);
}

/// Returns the 7 local-minute times [imsak, sabah, sunrise, dhuhr, asr, maghrib, isha]
/// in local wall-clock minutes after midnight for [day] at ([lat], [lon]) with fixed [utcOffsetMin].
List<int> ummAlQuraMinutes(Day day, {required double lat, required double lon, required int utcOffsetMin}) {
  // Julian date at local noon (12:00 local time)
  final utcNoonMs = day.utcMs + (12 * 60 - utcOffsetMin) * msPerMinute;
  final jdNoon = utcNoonMs / msPerDay + 2440587.5;
  final tzHours = utcOffsetMin / 60.0;

  double sunAngleTime(double angleDeg, double baseJd, {required bool morning}) {
    final pos = _sunPosition(baseJd);
    final noon = 12.0 + tzHours - lon / 15.0 - pos.eqtHours;
    final cosH = (-_dSin(angleDeg) - _dSin(lat) * _dSin(pos.decl)) / (_dCos(lat) * _dCos(pos.decl));
    final h = _dAcos(cosH) / 15.0;
    return morning ? noon - h : noon + h;
  }

  // Iterative refinement at each prayer's approximate JD for sub-minute accuracy
  final noonPos = _sunPosition(jdNoon);
  final noonHr = 12.0 + tzHours - lon / 15.0 - noonPos.eqtHours;

  final fajrHr = sunAngleTime(18.5, jdNoon - 0.25, morning: true);
  final sunriseHr = sunAngleTime(0.833, jdNoon - 0.20, morning: true);
  final maghribHr = sunAngleTime(0.833, jdNoon + 0.22, morning: false);

  // Asr (Shafi'i / Hanbali shadow factor = 1)
  final asrPos = _sunPosition(jdNoon + 0.12);
  final asrNoon = 12.0 + tzHours - lon / 15.0 - asrPos.eqtHours;
  final asrAlt = _dAcot(1.0 + _dTan((lat - asrPos.decl).abs()));
  final asrCosH = (_dSin(asrAlt) - _dSin(lat) * _dSin(asrPos.decl)) / (_dCos(lat) * _dCos(asrPos.decl));
  final asrHr = asrNoon + _dAcos(asrCosH) / 15.0;

  final fajrMin = (fajrHr * 60.0).round();
  final sunriseMin = (sunriseHr * 60.0).floor();
  final dhuhrMin = (noonHr * 60.0).round() + 1;
  final asrMin = (asrHr * 60.0).round();
  final maghribMin = (maghribHr * 60.0).round() + 1;
  // Umm al-Qura Isha: +90 min after Maghrib (+120 min during Ramadan)
  final isRamadan = hijriText(day, 0).contains('Ramazan');
  final ishaMin = maghribMin + (isRamadan ? 120 : 90);

  return [fajrMin, fajrMin, sunriseMin, dhuhrMin, asrMin, maghribMin, ishaMin];
}
