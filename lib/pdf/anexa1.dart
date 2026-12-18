import '../models/form_flags.dart';

/// Tariffs and totals of "Anexa 1 la contract". The fixed tariffs are the ones
/// printed on the template, the user only enters quantities.
class Anexa1 {
  Anexa1._();

  static const perKm = 3.0;
  static const perHour = 200.0;
  static const travelNear = 100.0; // constatare/deplasare la maxim 15 km
  static const firstHalfHour = 100.0;
  static const materialRows = 8;

  /// Fixed-tariff rows: field name -> (label, tariff in lei).
  static const vtpRows = {
    'vtp_35': ('VTP centrală până la 35 kW', 200.0),
    'vtp_120': ('VTP centrală până la 120 kW', 300.0),
    'vtp_400': ('VTP centrală până la 400 kW', 500.0),
  };

  static const installRows = {
    'inst_1': ('Montaj termostat ambient', 150.0),
    'inst_2': ('Instalare CT până la 35 kW', 1000.0),
    'inst_3': ('Instalare CT până la 120 kW', 1500.0),
    'inst_4': ('Instalare CT până la 400 kW', 5000.0),
    'inst_5': ('Instalare aer condiționat 9000/12000 btu', 1000.0),
    'inst_6': ('Instalare aer condiționat 18000/24000 btu', 1500.0),
  };

  /// Keys the form stores (all prefixed so they never clash with the contract).
  static String key(String name) => 'a1_$name';

  static const flagNames = ['rep_near', 'rep_half_hour'];
  static const numberNames = ['km', 'hours'];

  static List<String> get inputNames => [
        ...vtpRows.keys,
        ...installRows.keys,
        ...numberNames,
        for (var i = 1; i <= materialRows; i++) ...[
          'mat${i}_den',
          'mat${i}_cod',
          'mat${i}_cant',
          'mat${i}_pu',
        ],
      ];

  /// Accepts "2", "2.5", "2,5" and blanks; anything else or negative is 0.
  static double parse(Object? value) {
    final text = value?.toString().trim().replaceAll(',', '.') ?? '';
    final n = double.tryParse(text);
    return (n == null || n.isNaN || n.isInfinite || n < 0) ? 0 : n;
  }

  /// 1200 -> "1200", 12.5 -> "12,50".
  static String number(double n) {
    final rounded = (n * 100).round() / 100;
    if (rounded == rounded.roundToDouble()) return rounded.round().toString();
    return rounded.toStringAsFixed(2).replaceAll('.', ',');
  }

  /// Quantities: 1.5 -> "1,5", 2 -> "2".
  static String quantity(double n) {
    final text = number(n);
    if (!text.contains(',')) return text;
    return text.replaceFirst(RegExp(r'0+$'), '');
  }

  static String lei(double n) => '${number(n)} lei';

  static double _round(double n) => (n * 100).round() / 100;

  /// Material line total: quantity x unit price (quantity blank = 1).
  static double materialTotal(Map<String, dynamic> d, int i) {
    final pu = parse(d[key('mat${i}_pu')]);
    final raw = d[key('mat${i}_cant')]?.toString().trim() ?? '';
    final cant = raw.isEmpty ? 1.0 : parse(raw);
    return _round(cant * pu);
  }

  static double repairTotal(Map<String, dynamic> d) {
    final near = formFlag(d[key('rep_near')]) ? travelNear : 0.0;
    final km = parse(d[key('km')]) * perKm;
    final half = formFlag(d[key('rep_half_hour')]) ? firstHalfHour : 0.0;
    final hours = parse(d[key('hours')]) * perHour;
    return _round(near + km + half + hours);
  }

  static double grandTotal(Map<String, dynamic> d) {
    var sum = 0.0;
    for (final e in vtpRows.entries) {
      sum += parse(d[key(e.key)]) * e.value.$2;
    }
    for (final e in installRows.entries) {
      sum += parse(d[key(e.key)]) * e.value.$2;
    }
    sum += repairTotal(d);
    for (var i = 1; i <= materialRows; i++) {
      sum += materialTotal(d, i);
    }
    return _round(sum);
  }

  /// Text for every template field of the annex (except number/date).
  static Map<String, String> values(Map<String, dynamic> d) {
    final v = <String, String>{};

    String qty(String name) {
      final n = parse(d[key(name)]);
      return n == 0 ? '' : quantity(n);
    }

    for (final name in [...vtpRows.keys, ...installRows.keys]) {
      v[name] = qty(name);
    }

    final km = parse(d[key('km')]);
    final hours = parse(d[key('hours')]);
    final near = formFlag(d[key('rep_near')]);
    final half = formFlag(d[key('rep_half_hour')]);

    if (near) v['rep_1_total'] = lei(travelNear);
    if (km > 0) {
      v['rep_2_total'] = lei(_round(km * perKm));
      v['rep_2_detail'] = '${quantity(km)} km';
    }
    if (half) v['rep_3_total'] = lei(firstHalfHour);
    if (hours > 0) {
      v['rep_4_total'] = lei(_round(hours * perHour));
      v['rep_4_detail'] = '${quantity(hours)} h';
    }
    final repairs = repairTotal(d);
    if (repairs > 0) v['rep_total'] = lei(repairs);

    for (var i = 1; i <= materialRows; i++) {
      final den = d[key('mat${i}_den')]?.toString().trim() ?? '';
      final cod = d[key('mat${i}_cod')]?.toString().trim() ?? '';
      final cant = d[key('mat${i}_cant')]?.toString().trim() ?? '';
      final pu = parse(d[key('mat${i}_pu')]);
      v['mat${i}_den'] = den;
      v['mat${i}_cod'] = cod;
      v['mat${i}_cant'] = cant;
      if (pu > 0) {
        v['mat${i}_pu'] = lei(pu);
        v['mat${i}_total'] = lei(materialTotal(d, i));
      }
    }

    final total = grandTotal(d);
    if (total > 0) v['total'] = lei(total);
    return v;
  }
}
