/// A city of the Takvim or an Umrah city (Mecca & Medina, Umm al-Qura UTC+3).
class City {
  const City(
    this.id,
    this.name,
    this.off, {
    this.lat,
    this.lon,
    this.fixedUtcOffsetMin,
    this.isUmrah = false,
    this.subtitle,
  });

  final String id;
  final String name;
  final int off;

  /// Geographic coordinates for non-Kosovo Umm al-Qura cities.
  final double? lat;
  final double? lon;

  /// Fixed UTC offset in minutes (e.g. 180 for Saudi AST UTC+3). Null means Kosovo CET/CEST.
  final int? fixedUtcOffsetMin;

  /// True for Mecca & Medina (enables Umm al-Qura times, AST timezone, warm climate & Umrah tools).
  final bool isUmrah;

  /// Optional subtitle shown in the city picker (e.g. "Mesxhidi Haram · UTC+3").
  final String? subtitle;
}

/// Dallimet sipas Takvimit të BIK. Qytetet pa dallim përdorin kohët bazë.
const List<City> cities = [
  City('kosove', 'Kosovë', 0),
  City('decan', 'Deçan', 0),
  City('dragash', 'Dragash (Sharr)', 2),
  City('drenas', 'Drenas', 0),
  City('ferizaj', 'Ferizaj', -1),
  City('gjakove', 'Gjakovë', 0),
  City('gjilan', 'Gjilan', -1),
  City('istog', 'Istog', 0),
  City('kline', 'Klinë', 0),
  City('malisheve', 'Malishevë', 0),
  City('mitrovice', 'Mitrovicë', 0),
  City('peje', 'Pejë', 0),
  City('podujeve', 'Podujevë', -1),
  City('prishtine', 'Prishtinë', -1),
  City('prizren', 'Prizren', 0),
  City('rahovec', 'Rahovec', 0),
  City('skenderaj', 'Skënderaj', 0),
  City('suhareke', 'Suharekë', 0),
  City('vushtrri', 'Vushtrri', -1),
  // Umrah cities (Saudi Arabia, Umm al-Qura, AST UTC+3)
  City(
    'meke',
    'Mekë',
    0,
    lat: 21.4225,
    lon: 39.8262,
    fixedUtcOffsetMin: 180,
    isUmrah: true,
    subtitle: 'Mesxhidi Haram · UTC+3',
  ),
  City(
    'medine',
    'Medinë',
    0,
    lat: 24.4672,
    lon: 39.6111,
    fixedUtcOffsetMin: 180,
    isUmrah: true,
    subtitle: 'Xhamia e Profetit ﷺ · UTC+3',
  ),
];

City cityById(String? id) => cities.firstWhere((c) => c.id == id, orElse: () => cities.first);
