import 'package:flutter/material.dart';

import '../core/forms/numeric_input_format.dart';
import 'place_admission.dart';

class AdmissionFields extends StatelessWidget {
  const AdmissionFields({
    super.key,
    required this.draft,
    required this.onChanged,
    this.label = admissionLabel,
    this.enabled = true,
    this.error,
  });

  final PlaceAdmissionDraft draft;
  final VoidCallback onChanged;
  final String label;
  final bool enabled;
  final String? error;

  Widget _field(String label, Widget input) => Padding(
    key: ValueKey(label),
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(child: Text(label)),
        const SizedBox(height: 6),
        Semantics(label: label, child: input),
      ],
    ),
  );

  static const _decoration = InputDecoration(
    contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
  );

  Widget _select({
    required String label,
    required String? value,
    required Map<String, String> choices,
    required ValueChanged<String> update,
  }) => _field(
    label,
    DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      itemHeight: null,
      hint: const Text('Selecciona una opción'),
      decoration: _decoration,
      items: [
        for (final choice in choices.entries)
          DropdownMenuItem(value: choice.key, child: Text(choice.value)),
      ],
      onChanged: enabled
          ? (value) {
              if (value == null) return;
              update(value);
              onChanged();
            }
          : null,
    ),
  );

  Widget _text({
    required String label,
    required String? value,
    required ValueChanged<String> update,
    NumericInputFormat? format,
    int? maxLength,
    int lines = 1,
  }) => _field(
    label,
    TextFormField(
      initialValue: value,
      decoration: _decoration,
      keyboardType: format?.keyboard,
      inputFormatters: format == null ? null : [format],
      maxLength: maxLength,
      maxLines: lines,
      enabled: enabled,
      onChanged: (value) {
        update(value);
        onChanged();
      },
    ),
  );

  List<Widget> _amountFields(Map<String, String> amounts) => [
    for (final (code, label) in [
      ('GTQ', 'Quetzales (GTQ)'),
      ('USD', 'Dólares (USD)'),
    ])
      _text(
        label: label,
        value: amounts[code],
        format: admissionAmountFormat,
        update: (value) => amounts[code] = value,
      ),
  ];

  Widget _rule(AdmissionRuleDraft rule, int index) => Card(
    key: ObjectKey(rule),
    margin: const EdgeInsets.only(bottom: 16),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Tarifa ${index + 1}')),
              if (index > 0)
                IconButton(
                  tooltip: 'Quitar tarifa ${index + 1}',
                  onPressed: enabled
                      ? () {
                          draft.rules.remove(rule);
                          onChanged();
                        }
                      : null,
                  icon: const Icon(Icons.close),
                ),
            ],
          ),
          _select(
            label: '¿A quién aplica?',
            value: rule.audience,
            choices: admissionAudiences,
            update: (value) => rule.audience = value,
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Edad, estatura y comprobante'),
            initiallyExpanded: rule.conditions.values.any(
              (value) => value.isNotEmpty,
            ),
            children: [
              for (final field in admissionRanges.entries)
                _text(
                  label: field.value,
                  value: rule.conditions[field.key],
                  format: admissionRangeFormat,
                  update: (value) => rule.conditions[field.key] = value,
                ),
              _text(
                label: 'Comprobante requerido, si aplica',
                value: rule.conditions['comprobante'],
                maxLength: 200,
                update: (value) => rule.conditions['comprobante'] = value,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _select(
            label: 'Costo para este público',
            value: rule.kind,
            choices: const {'gratuita': 'Gratis', 'de_pago': 'De pago'},
            update: (value) => rule.kind = value,
          ),
          if (rule.kind == 'de_pago') ...[
            ..._amountFields(rule.amounts),
            const Text(
              'Indica al menos un importe. La segunda moneda es opcional.',
            ),
          ],
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _select(
        label: label,
        value: draft.type,
        choices: admissionTypes,
        update: (value) => draft.type = value,
      ),
      if (draft.type == 'de_pago') ...[
        _select(
          label: 'Modalidad de cobro',
          value: draft.pricing.name,
          choices: const {
            'general': 'Tarifa única',
            'rules': 'Tarifas variadas',
          },
          update: (value) =>
              draft.pricing = AdmissionPricing.values.byName(value),
        ),
        if (draft.pricing == AdmissionPricing.general) ...[
          Text(
            'Tarifa por persona',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 12),
          ..._amountFields(draft.base),
        ],
        if (draft.pricing == AdmissionPricing.rules) ...[
          for (final (index, rule) in draft.activeRules.indexed)
            _rule(rule, index),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: enabled
                  ? () {
                      draft.rules.add(AdmissionRuleDraft());
                      onChanged();
                    }
                  : null,
              icon: const Icon(Icons.add),
              label: const Text('Agregar tarifa'),
            ),
          ),
          const SizedBox(height: 16),
        ],
      ],
      if (draft.type != null)
        _text(
          label: 'Nota para visitantes (opcional)',
          value: draft.note,
          lines: 2,
          maxLength: 500,
          update: (value) => draft.note = value,
        ),
      if (error != null)
        Semantics(
          liveRegion: true,
          child: Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
    ],
  );
}
