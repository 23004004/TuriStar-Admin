import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:turistar_admin/data/organizer_review_repository.dart';
import 'package:turistar_admin/widgets/organizer_review_quota_settings.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    required this.client,
    required this.showAudit,
    super.key,
  });

  final SupabaseClient client;
  final bool showAudit;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late Future<List<Map<String, dynamic>>> _coverage;
  final Map<String, Future<List<Map<String, dynamic>>>> _audit = {};

  static const _auditTables = {
    'Catálogo': ('catalogo_cambios', 'tabla,operacion,antes,despues,creado_en'),
    'Publicación': (
      'lugares_publicacion_historial',
      'publicado_nuevo,motivo,creado_en,lugares_turisticos(nombre)',
    ),
    'Propuestas': (
      'propuestas_historial',
      'estado_nuevo,motivo,creado_en,propuestas_lugares(nombre)',
    ),
  };

  @override
  void initState() {
    super.initState();
    _coverage = _loadCoverage();
    if (widget.showAudit) {
      for (final title in _auditTables.keys) {
        _audit[title] = _loadAudit(title);
      }
    }
  }

  Future<List<Map<String, dynamic>>> _loadCoverage() => widget.client
      .from('departamentos')
      .select('codigo,nombre')
      .eq('habilitado_propuestas', true)
      .order('nombre');

  Future<List<Map<String, dynamic>>> _loadAudit(String title) {
    final (table, columns) = _auditTables[title]!;
    return widget.client
        .from(table)
        .select(columns)
        .order('creado_en', ascending: false)
        .limit(10);
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _records(
          title: 'Cobertura geográfica',
          future: _coverage,
          retry: () => setState(() {
            _coverage = _loadCoverage();
          }),
          empty: 'No hay departamentos habilitados.',
          item: (row) => ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(row['nombre'] as String),
            subtitle: Text('Código ${row['codigo']} · Habilitado'),
          ),
        ),
        _section('Clasificación', const [Text('De 1 a 3 tipos por propuesta')]),
        if (widget.showAudit) ...[
          _section('Revisiones de excursiones', [
            OrganizerReviewQuotaSettings(
              repository: OrganizerReviewRepository(widget.client),
            ),
          ]),
          const SizedBox(height: 16),
          Text(
            'Registro de cambios',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          for (final title in _auditTables.keys)
            _records(
              title: title,
              future: _audit[title]!,
              retry: () => setState(() {
                _audit[title] = _loadAudit(title);
              }),
              empty: 'No hay cambios registrados.',
              item: _auditItem,
            ),
        ],
      ],
    ),
  );

  Widget _records({
    required String title,
    required Future<List<Map<String, dynamic>>> future,
    required VoidCallback retry,
    required String empty,
    required Widget Function(Map<String, dynamic>) item,
  }) => FutureBuilder<List<Map<String, dynamic>>>(
    future: future,
    builder: (context, snapshot) => _section(title, [
      if (snapshot.connectionState != ConnectionState.done)
        const LinearProgressIndicator()
      else if (snapshot.hasError) ...[
        const Text('No se pudieron consultar los datos.'),
        TextButton(onPressed: retry, child: const Text('Reintentar')),
      ] else if (snapshot.data!.isEmpty)
        Text(empty)
      else
        for (final row in snapshot.data!) item(row),
    ]),
  );

  Widget _section(String title, List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    ),
  );

  Widget _auditItem(Map<String, dynamic> row) {
    final created = DateTime.parse(row['creado_en'] as String).toLocal();
    final date = MaterialLocalizations.of(context).formatShortDate(created);
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(created));
    final operation = switch (row['operacion']) {
      'INSERT' => 'Alta',
      'UPDATE' => 'Edición',
      'DELETE' => 'Baja',
      _ => null,
    };
    final catalog = (row['despues'] ?? row['antes']) as Map<String, dynamic>?;
    final name =
        catalog?['nombre'] ??
        catalog?['etiqueta'] ??
        catalog?['alias'] ??
        row['lugares_turisticos']?['nombre'] ??
        row['propuestas_lugares']?['nombre'];
    final action =
        operation ??
        switch (row['publicado_nuevo']) {
          true => 'Publicación',
          false => 'Retiro de publicación',
          _ => switch (row['estado_nuevo']) {
            'pendiente_revision' => 'Pendiente de revisión',
            'en_revision' => 'En revisión',
            'cambios_solicitados' => 'Cambios solicitados',
            'rechazada' => 'Rechazada',
            'aprobada_publicada' => 'Aprobada y publicada',
            _ => 'Actualización de propuesta',
          },
        };
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(name == null ? action : '$action · $name'),
      subtitle: Text(
        [
          '$date · $time',
          if (row['motivo'] case final String reason when reason.isNotEmpty)
            reason,
        ].join('\n'),
      ),
    );
  }
}
