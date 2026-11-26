import '../core/forms/numeric_input_format.dart';

const admissionTypeKey = 'visita.tarifa_tipo';
const admissionScheduleKey = 'visita.tarifario';
const admissionLabel = 'Costo de entrada';

const admissionTypes = {
  'gratuita': 'Entrada gratis',
  'de_pago': 'Entrada de pago',
};

const admissionAmountFormat = NumericInputFormat(
  integerDigits: 11,
  decimalDigits: 2,
  decimal: true,
);
const admissionRangeFormat = NumericInputFormat();

const admissionAudiences = {
  'general': 'Cualquier visitante',
  'nacional': 'Nacionales',
  'extranjero': 'Extranjeros',
  'centroamericano': 'Extranjeros de Centroamérica',
  'otro_extranjero': 'Otros extranjeros',
  'afiliado': 'Afiliados y beneficiarios',
};

const admissionRanges = {
  'edad_desde': 'Edad desde (años)',
  'edad_hasta': 'Edad hasta (años)',
  'estatura_desde': 'Estatura desde (cm)',
  'estatura_hasta': 'Estatura hasta (cm)',
};

enum AdmissionPricing { general, rules }

Map<String, String> _textValues(Object? raw) => {
  if (raw is Map)
    for (final entry in raw.entries)
      entry.key.toString(): entry.value.toString(),
};

Map<String, dynamic> _amounts(Map<String, String> input) => {
  for (final currency in ['GTQ', 'USD'])
    if ((input[currency] ?? '').trim().isNotEmpty)
      currency: admissionAmountFormat.parse(input[currency]!),
};

String? _amountError(Map<String, String> input) {
  for (final raw in input.values) {
    final value = raw.trim();
    if (value.isEmpty) continue;
    final amount = admissionAmountFormat.parse(value);
    if (amount == null || amount <= 0) {
      return 'Ingresa un importe mayor que cero, con hasta 11 dígitos enteros y 2 decimales. Usa coma para miles y punto para decimales.';
    }
  }
  return null;
}

class AdmissionRuleDraft {
  AdmissionRuleDraft([Map? raw])
    : kind = switch (raw?['tipo']) {
        'de_pago' => 'de_pago',
        'gratuita' => 'gratuita',
        _ => null,
      },
      audience = admissionAudiences.containsKey(raw?['publico'])
          ? raw!['publico'] as String
          : 'general',
      amounts = _textValues(raw?['importes']),
      conditions = {
        for (final key in [...admissionRanges.keys, 'comprobante'])
          if (raw?[key] != null) key: raw![key].toString(),
      };

  String? kind;
  String audience;
  final Map<String, String> amounts;
  final Map<String, String> conditions;

  Map<String, dynamic> get criteria => {
    'publico': audience,
    for (final key in admissionRanges.keys)
      if ((conditions[key] ?? '').trim().isNotEmpty)
        key: admissionRangeFormat.parse(conditions[key]!),
    if ((conditions['comprobante'] ?? '').trim().isNotEmpty)
      'comprobante': conditions['comprobante']!.trim(),
  };

  String? get error {
    final filters = criteria;
    if (filters.length == 1 && audience == 'general') {
      return 'Indica a quién aplica la tarifa.';
    }
    if (kind == null) return 'Indica si la tarifa es gratis o de pago.';
    for (final key in admissionRanges.keys) {
      if (!filters.containsKey(key)) continue;
      final value = filters[key];
      if (value is! int || value < 0) {
        return 'Usa números enteros mayores o iguales a cero.';
      }
    }
    for (final range in ['edad', 'estatura']) {
      final min = filters['${range}_desde'] as int?;
      final max = filters['${range}_hasta'] as int?;
      if (min != null && max != null && min > max) {
        return 'El inicio de un rango debe ser menor o igual que su fin.';
      }
    }
    if (kind == 'gratuita') return null;
    return _amountError(amounts) ??
        (_amounts(amounts).isEmpty
            ? 'Ingresa un importe en quetzales o dólares.'
            : null);
  }

  Map<String, dynamic> toJson() => {
    ...criteria,
    'tipo': kind,
    if (kind == 'de_pago') 'importes': _amounts(amounts),
  };
}

class PlaceAdmissionDraft {
  PlaceAdmissionDraft(Map values)
    : type = admissionTypes.containsKey(values[admissionTypeKey])
          ? values[admissionTypeKey] as String
          : null {
    final raw = values[admissionScheduleKey];
    if (raw is! Map || raw['version'] != 1) return;
    base.addAll(_textValues(raw['general']));
    note = raw['nota'] is String ? raw['nota'] as String : '';
    final rawRules = raw['reglas'];
    if (rawRules is List) {
      rules.addAll(rawRules.whereType<Map>().map(AdmissionRuleDraft.new));
      if (rules.isNotEmpty) {
        _legacyVariedBase = Map.of(base);
        pricing = AdmissionPricing.rules;
      }
    }
  }

  String? type;
  String note = '';
  AdmissionPricing _pricing = AdmissionPricing.general;
  Map<String, String> _legacyVariedBase = const {};
  final base = <String, String>{};
  final rules = <AdmissionRuleDraft>[];

  AdmissionPricing get pricing => _pricing;
  set pricing(AdmissionPricing value) {
    _pricing = value;
    if (value == AdmissionPricing.rules && rules.isEmpty) {
      rules.add(AdmissionRuleDraft({'publico': 'nacional'}));
    }
  }

  // Preserve the amounts from older schedules that combined a base and rules.
  Map<String, String> get _activeBase =>
      pricing == AdmissionPricing.general ? base : _legacyVariedBase;

  List<AdmissionRuleDraft> get activeRules =>
      pricing == AdmissionPricing.rules ? rules : const [];

  String? get error {
    if (type != 'de_pago') return null;
    final amountError = _amountError(_activeBase);
    if (amountError != null) return amountError;
    if (pricing == AdmissionPricing.rules && rules.isEmpty) {
      return 'Agrega al menos una tarifa.';
    }
    for (final (index, rule) in activeRules.indexed) {
      final error = rule.error;
      if (error != null) return 'Tarifa ${index + 1}. $error';
    }
    if (_amounts(_activeBase).isEmpty &&
        !activeRules.any((rule) => rule.kind == 'de_pago')) {
      return switch (pricing) {
        AdmissionPricing.general =>
          'Ingresa un importe en quetzales o dólares.',
        AdmissionPricing.rules => 'Indica al menos una tarifa de pago.',
      };
    }
    for (var i = 0; i < activeRules.length; i++) {
      final left = activeRules[i].criteria;
      for (final other in activeRules.skip(i + 1)) {
        final right = other.criteria;
        if (left.length == right.length &&
            left.entries.every((entry) => right[entry.key] == entry.value)) {
          return 'Hay dos tarifas con las mismas condiciones. Revísalas.';
        }
      }
    }
    return null;
  }

  Map<String, dynamic> get values => {
    if (type == 'gratuita' || type == 'de_pago') admissionTypeKey: type,
    if (type != null && (type == 'de_pago' || note.trim().isNotEmpty))
      admissionScheduleKey: {
        'version': 1,
        if (type == 'de_pago' && _amounts(_activeBase).isNotEmpty)
          'general': _amounts(_activeBase),
        if (type == 'de_pago' && activeRules.isNotEmpty)
          'reglas': activeRules.map((rule) => rule.toJson()).toList(),
        if (note.trim().isNotEmpty) 'nota': note.trim(),
      },
  };
}

String? admissionScheduleText(Object? raw, {String separator = '\n'}) {
  if (raw is! Map || raw['version'] != 1) return null;
  final general = raw['general'];
  final rules = switch (raw['reglas']) {
    final List values => values.whereType<Map>().toList(),
    _ => const <Map>[],
  };
  final note = raw['nota'];
  final lines = [
    if (raw['estado'] == 'sin_informacion') 'Entrada sin información',
    if (general is Map && general.isNotEmpty)
      'Tarifa general · ${_priceText(general)}',
    for (final rule in rules) _ruleText(rule),
    if (note is String && note.isNotEmpty) note,
  ];
  return lines.isEmpty ? null : lines.join(separator);
}

final _thousandsBoundary = RegExp(r'\B(?=([0-9]{3})+$)');

String _displayAmount(num amount) {
  final parts = amount.toStringAsFixed(2).split('.');
  if (parts case [final whole, final fraction]) {
    return '${whole.replaceAll(_thousandsBoundary, ',')}.$fraction';
  }
  return amount.toString();
}

String _priceText(Map amounts) => [
  if (amounts['GTQ'] case final num gtq) 'Q${_displayAmount(gtq)}',
  if (amounts['USD'] case final num usd) 'US\$${_displayAmount(usd)}',
].join(' / ');

String _ruleText(Map rule) {
  String? range(String key, String unit) {
    final min = rule['${key}_desde'];
    final max = rule['${key}_hasta'];
    if (min != null && max != null) return '$min a $max $unit';
    if (min != null) return 'Desde $min $unit';
    if (max != null) return 'Hasta $max $unit';
    return null;
  }

  final age = range('edad', 'años');
  final height = range('estatura', 'cm');
  final proof = rule['comprobante'];
  final amounts = rule['importes'];
  return [
    if (rule['publico'] != 'general' &&
        admissionAudiences.containsKey(rule['publico']))
      admissionAudiences[rule['publico']]!,
    ?age,
    ?height,
    if (proof is String && proof.isNotEmpty) 'Presentar $proof',
    if (rule['tipo'] == 'gratuita') 'Entrada gratuita',
    if (amounts is Map && amounts.isNotEmpty) _priceText(amounts),
  ].join(' · ');
}
