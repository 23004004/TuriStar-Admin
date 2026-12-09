import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:turistar_admin/admission/admission_fields.dart';
import 'package:turistar_admin/admission/place_admission.dart';
import 'package:turistar_admin/data/places_repository.dart';
import 'package:turistar_admin/recognition/embedding_worker.dart';
import 'package:turistar_admin/recognition/reference_view.dart';
import 'package:turistar_admin/screens/reference_capture_screen.dart';

class PlaceEditorScreen extends StatefulWidget {
  const PlaceEditorScreen({
    super.key,
    required this.place,
    required this.images,
    required this.repository,
  });

  final ManagedPlace place;
  final List<PlaceImage> images;
  final PlacesRepository repository;

  @override
  State<PlaceEditorScreen> createState() => _PlaceEditorScreenState();
}

/// Una vista de referencia en edición: ya guardada en Supabase (tiene ruta) o
/// recién capturada (tiene la miniatura en memoria, pendiente de subir).
class _ViewDraft {
  _ViewDraft.saved(ReferenceView view)
      : path = view.path,
        embedding = view.embedding,
        jpeg = null;

  _ViewDraft.fresh({required this.embedding, required Uint8List this.jpeg})
      : path = null;

  final String? path;
  final Float32List embedding;
  final Uint8List? jpeg;
}

/// Borrador de un Desafío Fotográfico AR para comprobación de visita
class _ChallengeDraft {
  _ChallengeDraft({
    this.id,
    required this.title,
    this.hint,
    List<_ViewDraft>? views,
    this.legacyPhotoPath,
    this.tolerance = defaultRecognitionTolerance,
    this.order = 1,
    this.isActive = true,
  }) : views = views ?? [];

  String? id;
  String title;
  String? hint;

  /// Vistas de referencia multivista.
  final List<_ViewDraft> views;

  /// Foto única del formato anterior (se conserva hasta capturar vistas).
  String? legacyPhotoPath;
  double tolerance;
  int order;
  bool isActive;

  bool get hasReference =>
      views.isNotEmpty || (legacyPhotoPath?.isNotEmpty ?? false);
}

/// Borrador de un Marcador AR Interactivo con Audioguía
class _ArMarkerDraft {
  _ArMarkerDraft({
    this.id,
    required this.title,
    required this.description,
    List<_ViewDraft>? views,
    this.legacyPhotoPath,
    this.existingAudioPath,
    this.newAudioBytes,
    this.newAudioFileName,
    this.manualAudioUrl,
    this.tolerance = defaultRecognitionTolerance,
    this.iconName = 'view_in_ar',
    this.order = 1,
    this.isActive = true,
  }) : views = views ?? [];

  String? id;
  String title;
  String description;

  /// Vistas de referencia multivista.
  final List<_ViewDraft> views;

  /// Foto única del formato anterior (se conserva hasta capturar vistas).
  String? legacyPhotoPath;
  String? existingAudioPath;
  Uint8List? newAudioBytes;
  String? newAudioFileName;
  String? manualAudioUrl;
  double tolerance;
  String iconName;
  int order;
  bool isActive;

  bool get hasReference =>
      views.isNotEmpty || (legacyPhotoPath?.isNotEmpty ?? false);

  bool get hasAudio =>
      newAudioBytes != null ||
      (existingAudioPath != null && existingAudioPath!.isNotEmpty) ||
      (manualAudioUrl != null && manualAudioUrl!.trim().isNotEmpty);

  String get audioDisplayLabel {
    if (newAudioFileName != null) return newAudioFileName!;
    if (manualAudioUrl != null && manualAudioUrl!.trim().isNotEmpty) {
      return manualAudioUrl!.trim();
    }
    if (existingAudioPath != null && existingAudioPath!.isNotEmpty) {
      final parts = existingAudioPath!.split('/');
      return parts.isNotEmpty ? parts.last : 'audioguia.mp3';
    }
    return 'Sin audioguía';
  }
}

class _PlaceEditorScreenState extends State<PlaceEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late PlaceAdmissionDraft _admission;
  bool _admissionEdited = false;
  String? _admissionError;

  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _municipalityController;
  late final TextEditingController _gpsRadiusController;
  late final TextEditingController _expectedQrController;
  late final TextEditingController _expectedNfcController;
  late final TextEditingController _badgeTitleController;
  late final TextEditingController _badgeIconController;

  // Lista de Desafíos Fotográficos AR para comprobación de visita (múltiples)
  List<_ChallengeDraft> _challengeDrafts = [];
  final List<String> _deletedChallengeIds = [];

  // Lista de Marcadores y Puntos AR Interactivos con Audioguías (múltiples)
  List<_ArMarkerDraft> _arMarkerDrafts = [];
  final List<String> _deletedMarkerIds = [];

  int? _selectedCategoryId;
  String? _selectedDepartment;
  String? _selectedDepartmentCode;

  late bool _requiresGps;
  late bool _requiresQr;
  late bool _requiresPhoto;
  late bool _requiresNfc;

  Uint8List? _newImageBytes;
  String? _newImageFileName;
  bool _photoRemoved = false;
  String? _existingStoragePath;

  List<PlaceCategory>? _categories;
  List<PlaceDepartment>? _departments;
  bool _loadingDependencies = true;
  bool _saving = false;
  String? _error;

  bool get _admissionAvailable => _categories?.any(
    (category) => category.id == _selectedCategoryId && category.hasAdmission,
  ) ?? false;

  static const _availableBadgeIcons = [
    ('workspace_premium', 'Medalla'),
    ('park', 'Parque'),
    ('school', 'Educación'),
    ('castle', 'Castillo'),
    ('museum', 'Museo'),
    ('hiking', 'Senderismo'),
    ('explore', 'Brújula'),
    ('forest', 'Bosque'),
    ('photo_camera', 'Fotografía'),
    ('terrain', 'Montaña'),
    ('church', 'Templo'),
  ];

  @override
  void initState() {
    super.initState();
    _admission = PlaceAdmissionDraft(placeExtraValues(widget.place.extraDetails));
    _nameController = TextEditingController(text: widget.place.name);
    _descriptionController = TextEditingController(
      text: widget.place.description ?? '',
    );
    _municipalityController = TextEditingController(
      text: widget.place.municipality ?? '',
    );
    _gpsRadiusController = TextEditingController(
      text: '${widget.place.gpsRadiusMeters ?? 300}',
    );
    _expectedQrController = TextEditingController(
      text: widget.place.expectedQrCode ?? '',
    );
    _expectedNfcController = TextEditingController(
      text: widget.place.expectedNfcCode ?? '',
    );
    _badgeTitleController = TextEditingController(
      text: widget.place.badgeTitle ?? '',
    );
    _badgeIconController = TextEditingController(
      text: widget.place.badgeIcon ?? 'workspace_premium',
    );

    _selectedCategoryId = widget.place.categoryId;
    _selectedDepartment = widget.place.department;
    _selectedDepartmentCode = widget.place.departmentCode;

    _requiresGps = widget.place.requiresGpsVerification;
    _requiresQr = widget.place.requiresQrVerification;
    _requiresPhoto = widget.place.requiresPhotoVerification;
    _requiresNfc = widget.place.requiresNfcVerification;

    if (widget.images.isNotEmpty) {
      _existingStoragePath = widget.images.first.storagePath;
    }

    _loadDependencies();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _municipalityController.dispose();
    _gpsRadiusController.dispose();
    _expectedQrController.dispose();
    _expectedNfcController.dispose();
    _badgeTitleController.dispose();
    _badgeIconController.dispose();
    super.dispose();
  }

  Future<void> _loadDependencies() async {
    setState(() => _loadingDependencies = true);
    try {
      final results = await Future.wait([
        widget.repository.loadCategories(),
        widget.repository.loadDepartments(),
        widget.repository.loadChallenges(widget.place.id),
        widget.repository.loadArMarkers(widget.place.id),
      ]);
      if (!mounted) return;
      final categories = results[0] as List<PlaceCategory>;
      final departments = results[1] as List<PlaceDepartment>;
      final challenges = results[2] as List<PlaceChallengeItem>;
      final arMarkers = results[3] as List<PlaceArMarkerItem>;

      setState(() {
        _categories = categories;
        _departments = departments;
        _loadingDependencies = false;

        // Cargar desafíos fotográficos de visita múltiples
        _challengeDrafts = [
          for (var i = 0; i < challenges.length; i++)
            _ChallengeDraft(
              id: challenges[i].id,
              title: challenges[i].title,
              hint: challenges[i].hint,
              views: [
                for (final v in challenges[i].referenceViews) _ViewDraft.saved(v),
              ],
              legacyPhotoPath: challenges[i].referenceViews.isEmpty
                  ? challenges[i].referencePhotoPath
                  : null,
              tolerance: _toleranceFrom(challenges[i].tolerance, challenges[i].referenceViews),
              order: i + 1,
              isActive: challenges[i].isActive,
            ),
        ];

        // Cargar marcadores AR interactivos múltiples
        _arMarkerDrafts = [
          for (var i = 0; i < arMarkers.length; i++)
            _ArMarkerDraft(
              id: arMarkers[i].id,
              title: arMarkers[i].title,
              description: arMarkers[i].description,
              views: [
                for (final v in arMarkers[i].referenceViews) _ViewDraft.saved(v),
              ],
              legacyPhotoPath: arMarkers[i].referenceViews.isEmpty
                  ? arMarkers[i].referencePhotoPath
                  : null,
              existingAudioPath: arMarkers[i].audioPath,
              tolerance: _toleranceFrom(arMarkers[i].tolerance, arMarkers[i].referenceViews),
              iconName: arMarkers[i].iconName,
              order: arMarkers[i].order,
              isActive: arMarkers[i].isActive,
            ),
        ];

        // Emparejar categoría
        if (categories.isNotEmpty) {
          final exists = categories.any((c) => c.id == _selectedCategoryId);
          if (!exists) {
            final match = categories.where(
              (c) => c.name.toLowerCase() == widget.place.category.toLowerCase(),
            );
            if (match.isNotEmpty) {
              _selectedCategoryId = match.first.id;
            } else {
              _selectedCategoryId = categories.first.id;
            }
          }
        }

        // Emparejar departamento
        if (departments.isNotEmpty) {
          PlaceDepartment? match;
          if (_selectedDepartmentCode != null) {
            final found = departments.where((d) => d.code == _selectedDepartmentCode);
            if (found.isNotEmpty) match = found.first;
          }
          if (match == null && _selectedDepartment != null) {
            final found = departments.where(
              (d) =>
                  d.name.toLowerCase() ==
                  _selectedDepartment!.trim().toLowerCase(),
            );
            if (found.isNotEmpty) match = found.first;
          }
          if (match != null) {
            _selectedDepartment = match.name;
            _selectedDepartmentCode = match.code;
          } else {
            _selectedDepartment = null;
            _selectedDepartmentCode = null;
          }
        } else {
          _selectedDepartment = null;
          _selectedDepartmentCode = null;
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingDependencies = false;
          _error = 'No se pudieron cargar los datos del sitio turístico.';
        });
      }
    }
  }

  /// Las tolerancias del comparador anterior (≈0.80) no equivalen a la
  /// similitud de embeddings: sin vistas nuevas se parte del valor recomendado.
  double _toleranceFrom(double stored, List<ReferenceView> views) {
    final value = stored > 1.0 ? stored / 100.0 : stored;
    if (views.isEmpty) return defaultRecognitionTolerance;
    return value.clamp(0.55, 0.90);
  }

  // --- Manejo de la foto principal del lugar ---
  Future<void> _pickImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1920,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (picked == null || !mounted) return;
      final bytes = await picked.readAsBytes();
      setState(() {
        _newImageBytes = bytes;
        _newImageFileName = picked.name;
        _photoRemoved = false;
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo seleccionar la imagen.')),
        );
      }
    }
  }

  void _removePhoto() {
    setState(() {
      _newImageBytes = null;
      _photoRemoved = true;
    });
  }

  void _generateQrCode() {
    setState(() {
      _expectedQrController.text = 'TURISTAR_QR_${widget.place.id}';
    });
  }

  void _generateNfcCode() {
    setState(() {
      _expectedNfcController.text = 'TURISTAR_NFC_${widget.place.id}';
    });
  }

  // =========================================================================
  // --- VISTAS DE REFERENCIA (RECONOCIMIENTO VISUAL MULTIVISTA) ---
  // =========================================================================
  static const int _minViews = 3;
  static const int _recommendedViews = 8;

  /// Miniaturas descargadas una sola vez por ruta (evita descargas repetidas).
  final Map<String, Future<Uint8List>> _thumbCache = {};

  /// Miniaturas de vistas descartadas; se borran del bucket al guardar.
  final Set<String> _orphanedViewPaths = {};

  Future<Uint8List> _thumb(String path) =>
      _thumbCache.putIfAbsent(path, () => widget.repository.downloadImage(path));

  Widget _storageImage(String path, {double iconSize = 24}) {
    return FutureBuilder<Uint8List>(
      future: _thumb(path),
      builder: (ctx, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(
            child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        if (snap.hasError || snap.data == null) {
          return Icon(Icons.broken_image_outlined, size: iconSize);
        }
        return Image.memory(
          snap.data!,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => Center(
            child: Icon(Icons.broken_image_outlined, size: iconSize),
          ),
        );
      },
    );
  }

  Widget _viewImage(_ViewDraft view, {double iconSize = 24}) => view.jpeg != null
      ? Image.memory(view.jpeg!, fit: BoxFit.cover, gaplessPlayback: true)
      : _storageImage(view.path!, iconSize: iconSize);

  /// Miniatura principal de un desafío/marcador para las tarjetas de la lista.
  Widget _referenceThumb(List<_ViewDraft> views, String? legacyPath) {
    if (views.isNotEmpty) return _viewImage(views.first);
    if (legacyPath != null && legacyPath.isNotEmpty) return _storageImage(legacyPath);
    return const Icon(Icons.image_not_supported, size: 24);
  }

  String? _viewsError(List<_ViewDraft> views, String? legacyPath) {
    if (views.isEmpty) {
      return (legacyPath?.isNotEmpty ?? false)
          ? null
          : 'Captura al menos $_minViews vistas del objeto (recomendado $_recommendedViews o más).';
    }
    if (views.length < _minViews) {
      return 'Se necesitan al menos $_minViews vistas (recomendado $_recommendedViews o más).';
    }
    return null;
  }

  Future<List<_ViewDraft>> _captureViews(String objectName, int existingCount) async {
    final captured = await ReferenceCaptureScreen.open(
      context,
      objectName: objectName.trim().isEmpty ? 'Objeto' : objectName.trim(),
      existingCount: existingCount,
    );
    return [
      for (final v in captured ?? const <CapturedView>[])
        _ViewDraft.fresh(embedding: v.embedding, jpeg: v.thumbnailJpeg),
    ];
  }

  Future<List<_ViewDraft>> _importViewsFromGallery() async {
    final picked = await ImagePicker().pickMultiImage(
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 92,
    );
    if (picked.isEmpty) return const [];
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text('Analizando ${picked.length} foto(s)...'),
        ),
      );
    }
    final worker = await EmbeddingWorker.instance;
    final views = <_ViewDraft>[];
    for (final file in picked) {
      try {
        final result = await worker.embedEncodedImage(
          await file.readAsBytes(),
          withThumbnail: true,
        );
        views.add(_ViewDraft.fresh(
          embedding: result.embedding,
          jpeg: result.thumbnailJpeg!,
        ));
      } catch (_) {
        // Foto ilegible: se omite.
      }
    }
    return views;
  }

  /// Sube las vistas nuevas y devuelve todas (guardadas + nuevas) con su ruta.
  Future<List<ReferenceView>> _uploadViews(
    List<_ViewDraft> views,
    Future<String> Function(Uint8List bytes, String fileName) upload,
  ) async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final saved = <ReferenceView>[];
    for (var i = 0; i < views.length; i++) {
      final v = views[i];
      final path = v.path ?? await upload(v.jpeg!, 'vista_${stamp}_$i.jpg');
      saved.add(ReferenceView(path: path, embedding: v.embedding));
    }
    return saved;
  }

  /// Sección de vistas de referencia dentro de los diálogos de desafío/marcador.
  Widget _buildViewsEditor({
    required BuildContext context,
    required TextEditingController nameController,
    required List<_ViewDraft> views,
    required String? legacyPhotoPath,
    required Set<String> removedPaths,
    required StateSetter setDialogState,
    required Color accent,
  }) {
    final count = views.length;
    final enough = count >= _recommendedViews;
    final usesLegacy = count == 0 && (legacyPhotoPath?.isNotEmpty ?? false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Vistas de referencia del objeto *',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: (enough ? Colors.green : accent).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$count / $_recommendedViews',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: enough ? Colors.green : accent,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Text(
          'Captura el objeto desde varios ángulos, distancias y con distinta luz. La app turística lo reconocerá comparando la cámara con estas vistas.',
          style: TextStyle(fontSize: 12, color: Colors.grey),
        ),
        const SizedBox(height: 8),
        if (usesLegacy)
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.orange.withValues(alpha: 0.4)),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: _storageImage(legacyPhotoPath!, iconSize: 18),
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Formato anterior: una sola foto. Sigue funcionando, pero captura varias vistas para que el reconocimiento sea confiable.',
                    style: TextStyle(fontSize: 11.5, color: Colors.deepOrange),
                  ),
                ),
              ],
            ),
          )
        else if (count == 0)
          Container(
            width: double.infinity,
            height: 110,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.add_a_photo_outlined, size: 32, color: Colors.grey),
                SizedBox(height: 6),
                Text(
                  'Se requieren al menos $_minViews vistas (recomendado $_recommendedViews o más)',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          )
        else
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < views.length; i++)
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: SizedBox(
                        width: 64,
                        height: 64,
                        child: _viewImage(views[i], iconSize: 18),
                      ),
                    ),
                    Positioned(
                      top: -6,
                      right: -6,
                      child: GestureDetector(
                        onTap: () => setDialogState(() {
                          final removed = views.removeAt(i);
                          if (removed.path != null) removedPaths.add(removed.path!);
                        }),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: const BoxDecoration(
                            color: Colors.red,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.close_rounded, size: 14, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            OutlinedButton.icon(
              onPressed: () async {
                final added = await _captureViews(nameController.text, views.length);
                if (added.isNotEmpty) setDialogState(() => views.addAll(added));
              },
              icon: const Icon(Icons.camera_alt_outlined, size: 16),
              label: Text(count == 0 ? 'Capturar con cámara' : 'Capturar más vistas'),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                final added = await _importViewsFromGallery();
                if (added.isNotEmpty) setDialogState(() => views.addAll(added));
              },
              icon: const Icon(Icons.photo_library_outlined, size: 16),
              label: const Text('Agregar de galería'),
            ),
          ],
        ),
      ],
    );
  }

  /// Control deslizante de la exigencia de coincidencia (umbral de similitud).
  Widget _buildToleranceSlider({
    required double value,
    required ValueChanged<double> onChanged,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.auto_awesome_rounded, size: 18, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Exigencia de coincidencia: ${(value * 100).round()}%',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: accent),
                ),
              ),
            ],
          ),
          Slider(
            value: value.clamp(0.55, 0.90),
            min: 0.55,
            max: 0.90,
            divisions: 35,
            label: '${(value * 100).round()}%',
            onChanged: onChanged,
          ),
          Text(
            'Recomendado 70%. Súbelo si la app confunde objetos parecidos; bájalo si cuesta reconocerlo.',
            style: TextStyle(fontSize: 11, color: accent),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // --- DIÁLOGO Y GESTIÓN DE DESAFÍOS FOTOGRÁFICOS DE VISITA (MÚLTIPLES) ---
  // =========================================================================
  Future<void> _showChallengeDialog({_ChallengeDraft? existingDraft, int? index}) async {
    final titleCtrl = TextEditingController(text: existingDraft?.title ?? '');
    final hintCtrl = TextEditingController(text: existingDraft?.hint ?? '');

    // Se trabaja sobre copias: si se cancela, el borrador queda intacto.
    final views = List<_ViewDraft>.of(existingDraft?.views ?? const []);
    final legacyPhotoPath = existingDraft?.legacyPhotoPath;
    final removedPaths = <String>{};
    var tolerance = existingDraft?.tolerance ?? defaultRecognitionTolerance;

    final dialogFormKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Row(
                children: [
                  const Icon(Icons.camera_enhance_rounded, color: Colors.blue),
                  const SizedBox(width: 8),
                  Text(
                    existingDraft == null
                        ? 'Nuevo Desafío de Visita'
                        : 'Editar Desafío de Visita',
                    style: const TextStyle(fontSize: 18),
                  ),
                ],
              ),
              content: SizedBox(
                width: 520,
                child: Form(
                  key: dialogFormKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'El turista deberá encontrar este objeto en el sitio y enfocarlo con la cámara en la app TuriStar. El reconocimiento compara la cámara con todas las vistas registradas para confirmar la visita.',
                          style: TextStyle(fontSize: 12.5, color: Colors.grey),
                        ),
                        const SizedBox(height: 14),

                        // Nombre / Título del objeto a buscar
                        TextFormField(
                          controller: titleCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nombre del objeto o elemento a buscar *',
                            hintText: 'Ej. Fachada principal, Placa de bronce, Mural histórico',
                            prefixIcon: Icon(Icons.search_rounded),
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) {
                              return 'Ingresa el nombre del objeto a buscar';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),

                        // Vistas de referencia del objeto a buscar
                        _buildViewsEditor(
                          context: context,
                          nameController: titleCtrl,
                          views: views,
                          legacyPhotoPath: legacyPhotoPath,
                          removedPaths: removedPaths,
                          setDialogState: setDialogState,
                          accent: Colors.blue,
                        ),
                        const SizedBox(height: 14),

                        // Pista de ubicación opcional
                        TextFormField(
                          controller: hintCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Pista de ubicación para el visitante (opcional)',
                            hintText: 'Ej. Ubicado cerca de la entrada norte o junto a la fuente',
                            prefixIcon: Icon(Icons.lightbulb_outline_rounded),
                            helperText: 'Guía al turista a encontrar el objeto en el sitio',
                          ),
                        ),
                        const SizedBox(height: 12),

                        // Exigencia de la detección AR
                        _buildToleranceSlider(
                          value: tolerance,
                          accent: Colors.green.shade700,
                          onChanged: (v) => setDialogState(() => tolerance = v),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () {
                    if (!dialogFormKey.currentState!.validate()) return;
                    final viewsError = _viewsError(views, legacyPhotoPath);
                    if (viewsError != null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: Colors.red,
                          content: Text(viewsError),
                        ),
                      );
                      return;
                    }

                    final draft = _ChallengeDraft(
                      id: existingDraft?.id,
                      title: titleCtrl.text.trim(),
                      hint: hintCtrl.text.trim().isEmpty ? null : hintCtrl.text.trim(),
                      views: views,
                      legacyPhotoPath: legacyPhotoPath,
                      tolerance: tolerance,
                      order: existingDraft?.order ?? (_challengeDrafts.length + 1),
                      isActive: true,
                    );

                    setState(() {
                      _orphanedViewPaths.addAll(removedPaths);
                      if (index != null && index >= 0 && index < _challengeDrafts.length) {
                        _challengeDrafts[index] = draft;
                      } else {
                        _challengeDrafts.add(draft);
                      }
                    });
                    Navigator.of(ctx).pop();
                  },
                  child: const Text('Guardar Desafío'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _removeChallenge(int index) {
    setState(() {
      final removed = _challengeDrafts.removeAt(index);
      if (removed.id != null && removed.id!.isNotEmpty) {
        _deletedChallengeIds.add(removed.id!);
      }
      _orphanedViewPaths.addAll([for (final v in removed.views) ?v.path]);
    });
  }

  // =========================================================================
  // --- DIÁLOGO Y GESTIÓN DE MARCADORES AR INTERACTIVOS Y AUDIOGUÍAS ---
  // =========================================================================
  Future<void> _showArMarkerDialog({_ArMarkerDraft? existingDraft, int? index}) async {
    final titleCtrl = TextEditingController(text: existingDraft?.title ?? '');
    final descCtrl = TextEditingController(text: existingDraft?.description ?? '');
    final audioUrlCtrl = TextEditingController(text: existingDraft?.manualAudioUrl ?? '');

    // Se trabaja sobre copias: si se cancela, el borrador queda intacto.
    final views = List<_ViewDraft>.of(existingDraft?.views ?? const []);
    final legacyPhotoPath = existingDraft?.legacyPhotoPath;
    final removedPaths = <String>{};
    var tolerance = existingDraft?.tolerance ?? defaultRecognitionTolerance;

    Uint8List? audioBytes = existingDraft?.newAudioBytes;
    String? audioFileName = existingDraft?.newAudioFileName;
    String? existingAudioPath = existingDraft?.existingAudioPath;

    final dialogFormKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final hasAudio = audioBytes != null ||
                (existingAudioPath?.isNotEmpty == true) ||
                audioUrlCtrl.text.trim().isNotEmpty;

            String audioLabel = 'Sin audioguía';
            if (audioFileName != null) {
              audioLabel = audioFileName!;
            } else if (audioUrlCtrl.text.trim().isNotEmpty) {
              audioLabel = 'Enlace web configurado';
            } else if (existingAudioPath?.isNotEmpty == true) {
              final parts = existingAudioPath!.split('/');
              audioLabel = parts.isNotEmpty ? parts.last : 'audioguia.mp3';
            }

            return AlertDialog(
              title: Row(
                children: [
                  const Icon(Icons.view_in_ar_rounded, color: Colors.deepOrange),
                  const SizedBox(width: 8),
                  Text(
                    existingDraft == null ? 'Nuevo Marcador AR' : 'Editar Marcador AR',
                    style: const TextStyle(fontSize: 18),
                  ),
                ],
              ),
              content: SizedBox(
                width: 520,
                child: Form(
                  key: dialogFormKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'La cámara AR reconocerá este objeto o monumento cuando el usuario lo enfoque (comparándolo con todas sus vistas) y desplegará la información o reproducirá la audioguía.',
                          style: TextStyle(fontSize: 12.5, color: Colors.grey),
                        ),
                        const SizedBox(height: 14),

                        // Título del monumento / objeto
                        TextFormField(
                          controller: titleCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nombre del monumento u objeto *',
                            hintText: 'Ej. Monumento a la Paz, Busto Conmemorativo',
                            prefixIcon: Icon(Icons.title_rounded),
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) {
                              return 'Ingresa el nombre del objeto';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),

                        // Vistas de referencia del marcador AR
                        _buildViewsEditor(
                          context: context,
                          nameController: titleCtrl,
                          views: views,
                          legacyPhotoPath: legacyPhotoPath,
                          removedPaths: removedPaths,
                          setDialogState: setDialogState,
                          accent: Colors.deepOrange,
                        ),
                        const SizedBox(height: 14),

                        // Texto explicativo / Leyenda AR
                        TextFormField(
                          controller: descCtrl,
                          maxLines: 3,
                          maxLength: 800,
                          decoration: const InputDecoration(
                            labelText: 'Texto explicativo / Leyenda AR *',
                            helperText: 'Información histórica o cultural que se mostrará al enfocarlo',
                            alignLabelWithHint: true,
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) {
                              return 'Ingresa el texto informativo para el turista';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 10),

                        // Audioguía MP3 opcional
                        Text(
                          'Audioguía en audio (Opcional)',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Se reproducirá automáticamente o al pulsar "Escuchar Audioguía" en la app móvil.',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            OutlinedButton.icon(
                              onPressed: () async {
                                try {
                                  const typeGroup = XTypeGroup(
                                    label: 'Audio MP3',
                                    extensions: <String>['mp3', 'wav', 'm4a', 'aac', 'ogg'],
                                    mimeTypes: <String>['audio/*'],
                                  );
                                  final file = await openFile(
                                    acceptedTypeGroups: const <XTypeGroup>[typeGroup],
                                  );
                                  if (file != null) {
                                    final b = await file.readAsBytes();
                                    setDialogState(() {
                                      audioBytes = b;
                                      audioFileName = file.name;
                                    });
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('No se pudo seleccionar el archivo: $e')),
                                    );
                                  }
                                }
                              },
                              icon: const Icon(Icons.audio_file_outlined, size: 18),
                              label: Text(hasAudio ? 'Cambiar archivo MP3' : 'Cargar archivo MP3'),
                            ),
                            if (hasAudio) ...[
                              const SizedBox(width: 8),
                              IconButton(
                                tooltip: 'Quitar audio',
                                onPressed: () {
                                  setDialogState(() {
                                    audioBytes = null;
                                    audioFileName = null;
                                    existingAudioPath = null;
                                    audioUrlCtrl.clear();
                                  });
                                },
                                icon: const Icon(Icons.close_rounded, size: 18, color: Colors.red),
                              ),
                            ],
                          ],
                        ),
                        if (hasAudio) ...[
                          const SizedBox(height: 4),
                          Chip(
                            avatar: const Icon(Icons.headphones_rounded, size: 16),
                            label: Text(audioLabel, style: const TextStyle(fontSize: 12)),
                          ),
                        ],
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: audioUrlCtrl,
                          decoration: const InputDecoration(
                            labelText: 'O ingresa enlace/URL web directa del audio (opcional)',
                            hintText: 'https://ejemplo.com/audioguia.mp3',
                            prefixIcon: Icon(Icons.link_rounded),
                          ),
                          onChanged: (_) => setDialogState(() {}),
                        ),
                        const SizedBox(height: 12),

                        // Exigencia de la detección AR
                        _buildToleranceSlider(
                          value: tolerance,
                          accent: Colors.blue,
                          onChanged: (v) => setDialogState(() => tolerance = v),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Cancelar'),
                ),
                FilledButton(
                  onPressed: () {
                    if (!dialogFormKey.currentState!.validate()) return;
                    final viewsError = _viewsError(views, legacyPhotoPath);
                    if (viewsError != null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          backgroundColor: Colors.red,
                          content: Text(viewsError),
                        ),
                      );
                      return;
                    }

                    final draft = _ArMarkerDraft(
                      id: existingDraft?.id,
                      title: titleCtrl.text.trim(),
                      description: descCtrl.text.trim(),
                      views: views,
                      legacyPhotoPath: legacyPhotoPath,
                      existingAudioPath: existingAudioPath,
                      newAudioBytes: audioBytes,
                      newAudioFileName: audioFileName,
                      manualAudioUrl: audioUrlCtrl.text.trim().isEmpty ? null : audioUrlCtrl.text.trim(),
                      tolerance: tolerance,
                      iconName: existingDraft?.iconName ?? 'view_in_ar',
                      order: existingDraft?.order ?? (_arMarkerDrafts.length + 1),
                      isActive: true,
                    );

                    setState(() {
                      _orphanedViewPaths.addAll(removedPaths);
                      if (index != null && index >= 0 && index < _arMarkerDrafts.length) {
                        _arMarkerDrafts[index] = draft;
                      } else {
                        _arMarkerDrafts.add(draft);
                      }
                    });
                    Navigator.of(ctx).pop();
                  },
                  child: const Text('Guardar Marcador'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _removeArMarker(int index) {
    setState(() {
      final removed = _arMarkerDrafts.removeAt(index);
      if (removed.id != null && removed.id!.isNotEmpty) {
        _deletedMarkerIds.add(removed.id!);
      }
      _orphanedViewPaths.addAll([for (final v in removed.views) ?v.path]);
    });
  }

  // =========================================================================
  // --- GUARDADO PRINCIPAL DE LA PANTALLA ---
  // =========================================================================
  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_admissionAvailable && _admissionEdited && _admission.error != null) {
      setState(() => _admissionError = _admission.error);
      return;
    }
    if (!_admissionAvailable &&
        _selectedCategoryId != widget.place.categoryId &&
        _admission.type != null &&
        (_admissionEdited ||
            placeExtraValues(widget.place.extraDetails)
                .containsKey(admissionScheduleKey))) {
      setState(() {
        _error = 'La categoría elegida no admite el tarifario. Elige una categoría compatible o quita los datos de entrada antes de cambiarla.';
      });
      return;
    }
    if (_selectedCategoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Debe seleccionar una categoría.')),
      );
      return;
    }

    // Validación obligatoria: si se activa verificación por fotografía, se debe tener al menos un desafío
    if (_requiresPhoto) {
      if (_challengeDrafts.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFFC62828),
            duration: Duration(seconds: 4),
            content: Text(
              'La verificación por fotografía requiere que registres al menos un desafío con sus vistas de referencia.',
            ),
          ),
        );
        return;
      }
      final hasMissingViews = _challengeDrafts.any((c) => !c.hasReference);
      if (hasMissingViews) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Color(0xFFC62828),
            content: Text('Todos los desafíos deben tener sus vistas de referencia capturadas.'),
          ),
        );
        return;
      }
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      // 1. Imagen principal del sitio turístico
      List<PlaceImage>? updatedImages;
      if (_newImageBytes != null) {
        final path = await widget.repository.uploadImage(
          widget.place.id,
          _newImageBytes!,
          fileName: _newImageFileName,
        );
        final previous = widget.images.firstOrNull;
        updatedImages = [
          PlaceImage(
            storagePath: path,
            order: previous?.order ?? 1,
            description: previous?.description,
          ),
        ];
      } else if (_photoRemoved) {
        updatedImages = const <PlaceImage>[];
      }

      final gpsRadius = _requiresGps
          ? int.tryParse(_gpsRadiusController.text.trim()) ?? 300
          : null;

      // 2. Actualizar datos base del lugar
      await widget.repository.updatePlace(
        id: widget.place.id,
        name: _nameController.text.trim(),
        categoryId: _selectedCategoryId!,
        description: _descriptionController.text.trim(),
        department: _selectedDepartment,
        departmentCode: _selectedDepartmentCode,
        municipality: _municipalityController.text.trim(),
        requiresGpsVerification: _requiresGps,
        gpsRadiusMeters: gpsRadius,
        requiresQrVerification: _requiresQr,
        expectedQrCode: _requiresQr ? _expectedQrController.text.trim() : null,
        requiresPhotoVerification: _requiresPhoto,
        requiresNfcVerification: _requiresNfc,
        expectedNfcCode: _requiresNfc ? _expectedNfcController.text.trim() : null,
        badgeIcon: _badgeIconController.text.trim().isEmpty
            ? null
            : _badgeIconController.text.trim(),
        badgeTitle: _badgeTitleController.text.trim().isEmpty
            ? null
            : _badgeTitleController.text.trim(),
        images: updatedImages,
        admission: _admissionEdited
            ? (originalDetails: widget.place.extraDetails, values: _admission.values)
            : null,
      );

      // 3. Eliminar desafíos de visita descartados
      for (final id in _deletedChallengeIds) {
        await widget.repository.deleteChallenge(id);
      }

      // 4. Guardar o actualizar todos los desafíos fotográficos AR (multivista)
      if (_requiresPhoto) {
        for (var i = 0; i < _challengeDrafts.length; i++) {
          final draft = _challengeDrafts[i];
          final views = await _uploadViews(
            draft.views,
            (bytes, name) => widget.repository.uploadChallengePhoto(
              widget.place.id,
              bytes,
              fileName: name,
            ),
          );
          final photoPath = views.isNotEmpty ? views.first.path : draft.legacyPhotoPath;

          if (photoPath != null && photoPath.isNotEmpty) {
            await widget.repository.saveChallenge(
              PlaceChallengeItem(
                id: draft.id,
                placeId: widget.place.id,
                title: draft.title,
                description: 'Encuentra y enfoca este objeto con la cámara AR para validar tu visita.',
                hint: draft.hint?.trim().isEmpty == true ? null : draft.hint?.trim(),
                referencePhotoPath: photoPath,
                referenceViews: views,
                tolerance: draft.tolerance,
                order: i + 1,
                isAr: true,
                isActive: true,
              ),
            );
          }
        }
      }

      // 5. Eliminar marcadores AR descartados
      for (final id in _deletedMarkerIds) {
        await widget.repository.deleteArMarker(id);
      }

      // 6. Guardar o actualizar Marcadores AR interactivos (vistas, texto y audioguías MP3)
      for (var i = 0; i < _arMarkerDrafts.length; i++) {
        final draft = _arMarkerDrafts[i];
        final views = await _uploadViews(
          draft.views,
          (bytes, name) => widget.repository.uploadArMarkerPhoto(
            widget.place.id,
            bytes,
            fileName: name,
          ),
        );
        final photoPath = views.isNotEmpty ? views.first.path : draft.legacyPhotoPath;

        String? audioPath = draft.existingAudioPath;
        if (draft.newAudioBytes != null) {
          audioPath = await widget.repository.uploadArAudio(
            widget.place.id,
            draft.newAudioBytes!,
            fileName: draft.newAudioFileName,
          );
        } else if (draft.manualAudioUrl != null && draft.manualAudioUrl!.isNotEmpty) {
          audioPath = draft.manualAudioUrl;
        }

        if (photoPath != null && photoPath.isNotEmpty) {
          await widget.repository.saveArMarker(
            PlaceArMarkerItem(
              id: draft.id,
              placeId: widget.place.id,
              title: draft.title,
              description: draft.description,
              referencePhotoPath: photoPath,
              referenceViews: views,
              audioPath: audioPath,
              tolerance: draft.tolerance,
              iconName: draft.iconName,
              order: i + 1,
              isActive: draft.isActive,
            ),
          );
        }
      }

      // 7. Limpiar del bucket las miniaturas de vistas descartadas
      if (_orphanedViewPaths.isNotEmpty) {
        await widget.repository.deleteStorageFiles(_orphanedViewPaths.toList());
        _orphanedViewPaths.clear();
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sitio turístico actualizado con éxito.')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'No se pudieron guardar todos los cambios: $e';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudieron guardar todos los cambios: $e')),
      );
    }
  }

  IconData _iconDataFor(String iconName) => switch (iconName) {
    'workspace_premium' => Icons.workspace_premium_rounded,
    'park' => Icons.park_rounded,
    'school' => Icons.school_rounded,
    'castle' => Icons.castle_rounded,
    'museum' => Icons.museum_rounded,
    'hiking' => Icons.hiking_rounded,
    'explore' => Icons.explore_rounded,
    'forest' => Icons.forest_rounded,
    'photo_camera' => Icons.photo_camera_rounded,
    'terrain' => Icons.terrain_rounded,
    'church' => Icons.church_rounded,
    _ => Icons.workspace_premium_rounded,
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Editar sitio turístico'),
        actions: [
          if (!_loadingDependencies)
            TextButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded),
              label: const Text('Guardar'),
            ),
        ],
      ),
      body: _loadingDependencies
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_error != null) ...[
                    Card(
                      color: Theme.of(context).colorScheme.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],

                  // Sección: Fotografía Principal
                  _buildPhotoSection(),
                  const SizedBox(height: 18),

                  // Sección: Información Básica
                  _buildBasicInfoSection(),
                  const SizedBox(height: 18),
                  if (_admissionAvailable) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AdmissionFields(
                              key: ObjectKey(_admission),
                              draft: _admission,
                              enabled: !_saving,
                              error: _admissionError,
                              onChanged: () => setState(() {
                                _admissionEdited = true;
                                _admissionError = null;
                              }),
                            ),
                            if (_admission.type != null)
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  onPressed: _saving
                                      ? null
                                      : () => setState(() {
                                          _admission = PlaceAdmissionDraft(const {});
                                          _admissionEdited = true;
                                          _admissionError = null;
                                        }),
                                  child: const Text('Quitar datos de entrada'),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],

                  // Sección: Validaciones de Visita (incluye Foto y Desafíos AR múltiples)
                  _buildVisitValidationsSection(),
                  const SizedBox(height: 18),

                  // Sección: Marcadores AR Interactivos y Audioguías (Puntos AR)
                  _buildArMarkersSection(),
                  const SizedBox(height: 18),

                  // Sección: Insignia de Recompensa
                  _buildBadgeSection(),
                  const SizedBox(height: 24),

                  // Botón Guardar inferior
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                    ),
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save_rounded),
                    label: Text(
                      _saving ? 'Guardando cambios...' : 'Guardar cambios',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
    );
  }

  // --- Widget: Sección Foto Principal ---
  Widget _buildPhotoSection() {
    final hasNewPhoto = _newImageBytes != null;
    final hasExistingPhoto =
        !_photoRemoved && _existingStoragePath != null && !hasNewPhoto;
    final hasAnyPhoto = hasNewPhoto || hasExistingPhoto;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.image_outlined),
                const SizedBox(width: 8),
                Text(
                  'Fotografía del sitio',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Foto principal del lugar que verán los turistas en la aplicación.',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 14),

            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                height: 200,
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: hasNewPhoto
                    ? Image.memory(
                        _newImageBytes!,
                        fit: BoxFit.cover,
                      )
                    : hasExistingPhoto
                    ? FutureBuilder<Uint8List>(
                        future: widget.repository.downloadImage(
                          _existingStoragePath!,
                        ),
                        builder: (context, snapshot) {
                          if (snapshot.connectionState != ConnectionState.done) {
                            return const Center(child: CircularProgressIndicator());
                          }
                          if (snapshot.hasError || snapshot.data == null) {
                            return const Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.broken_image_outlined, size: 40),
                                  SizedBox(height: 6),
                                  Text('Foto no disponible en almacenamiento'),
                                ],
                              ),
                            );
                          }
                          return Image.memory(
                            snapshot.data!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Center(
                              child: Icon(Icons.broken_image_outlined, size: 40),
                            ),
                          );
                        },
                      )
                    : const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.add_photo_alternate_outlined, size: 48),
                            SizedBox(height: 8),
                            Text('Sin fotografía registrada'),
                          ],
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 12),

            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _pickImage(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined, size: 18),
                  label: Text(
                    hasAnyPhoto ? 'Cambiar desde galería' : 'Subir foto',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _pickImage(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt_outlined, size: 18),
                  label: const Text('Tomar foto'),
                ),
                if (hasAnyPhoto)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                    ),
                    onPressed: _removePhoto,
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('Quitar foto'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // --- Widget: Sección Información Básica ---
  Widget _buildBasicInfoSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.info_outline_rounded),
                const SizedBox(width: 8),
                Text(
                  'Información general',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Nombre
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Nombre del sitio *',
                helperText: 'Entre 2 y 120 caracteres',
                prefixIcon: Icon(Icons.place_outlined),
              ),
              maxLength: 120,
              validator: (val) {
                final trimmed = val?.trim() ?? '';
                if (trimmed.length < 2) return 'El nombre debe tener al menos 2 caracteres';
                if (trimmed.length > 120) return 'Máximo 120 caracteres';
                return null;
              },
            ),
            const SizedBox(height: 12),

            // Categoría
            DropdownButtonFormField<int>(
              initialValue: _selectedCategoryId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Categoría *',
                prefixIcon: Icon(Icons.category_outlined),
              ),
              items: [
                for (final category in _categories ?? <PlaceCategory>[])
                  DropdownMenuItem<int>(
                    value: category.id,
                    child: Text(
                      category.name,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (val) => setState(() => _selectedCategoryId = val),
              validator: (val) =>
                  val == null ? 'Selecciona una categoría' : null,
            ),
            const SizedBox(height: 16),

            // Departamento
            DropdownButtonFormField<String>(
              initialValue: _selectedDepartment,
              decoration: const InputDecoration(
                labelText: 'Departamento',
                prefixIcon: Icon(Icons.map_outlined),
              ),
              items: [
                for (final dept in _departments ?? <PlaceDepartment>[])
                  DropdownMenuItem<String>(
                    value: dept.name,
                    child: Text('${dept.name} (${dept.code})'),
                  ),
              ],
              onChanged: (val) {
                setState(() {
                  _selectedDepartment = val;
                  final match = _departments?.where((d) => d.name == val);
                  if (match != null && match.isNotEmpty) {
                    _selectedDepartmentCode = match.first.code;
                  }
                });
              },
            ),
            const SizedBox(height: 16),

            // Municipio
            TextFormField(
              controller: _municipalityController,
              decoration: const InputDecoration(
                labelText: 'Municipio (opcional)',
                prefixIcon: Icon(Icons.location_city_outlined),
              ),
            ),
            const SizedBox(height: 16),

            // Descripción
            TextFormField(
              controller: _descriptionController,
              decoration: const InputDecoration(
                labelText: 'Descripción del sitio',
                helperText: 'Información y atractivos del sitio turístico',
                alignLabelWithHint: true,
              ),
              maxLines: 4,
              maxLength: 1000,
            ),
          ],
        ),
      ),
    );
  }

  // --- Widget: Validaciones de Visita ---
  Widget _buildVisitValidationsSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.verified_user_outlined),
                const SizedBox(width: 8),
                Text(
                  'Validaciones de visita',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Configura los requisitos que el usuario debe cumplir para comprobar físicamente su visita:',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 14),

            // 1. Verificación GPS
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Verificación por GPS / Ubicación',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Requiere que el dispositivo del turista esté físicamente dentro del radio de tolerancia.',
                style: TextStyle(fontSize: 12),
              ),
              secondary: const Icon(Icons.gps_fixed_rounded),
              value: _requiresGps,
              onChanged: (val) => setState(() => _requiresGps = val),
            ),
            if (_requiresGps) ...[
              Padding(
                padding: const EdgeInsets.only(left: 48, right: 16, bottom: 8),
                child: TextFormField(
                  controller: _gpsRadiusController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Radio de tolerancia GPS',
                    suffixText: 'metros',
                    helperText: 'Distancia permitida (ej. 300 m)',
                  ),
                  validator: (val) {
                    if (!_requiresGps) return null;
                    final parsed = int.tryParse(val?.trim() ?? '');
                    if (parsed == null || parsed < 20 || parsed > 5000) {
                      return 'Debe ser entre 20 y 5000 metros';
                    }
                    return null;
                  },
                ),
              ),
            ],
            const Divider(),

            // 2. Verificación QR
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Verificación por Código QR',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'El turista debe escanear un código QR físico ubicado en el sitio turístico.',
                style: TextStyle(fontSize: 12),
              ),
              secondary: const Icon(Icons.qr_code_2_rounded),
              value: _requiresQr,
              onChanged: (val) {
                setState(() {
                  _requiresQr = val;
                  if (val && _expectedQrController.text.trim().isEmpty) {
                    _generateQrCode();
                  }
                });
              },
            ),
            if (_requiresQr) ...[
              Padding(
                padding: const EdgeInsets.only(left: 48, right: 16, bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextFormField(
                      controller: _expectedQrController,
                      decoration: const InputDecoration(
                        labelText: 'Código QR esperado *',
                        helperText: 'Texto o identificador único del código QR',
                      ),
                      validator: (val) {
                        if (!_requiresQr) return null;
                        if (val == null || val.trim().isEmpty) {
                          return 'Ingresa el código QR esperado';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 6),
                    TextButton.icon(
                      onPressed: _generateQrCode,
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                      label: const Text('Generar código estándar del sitio'),
                    ),
                  ],
                ),
              ),
            ],
            const Divider(),

            // 3. Verificación Fotografía (Desafíos AR de búsqueda de objetos)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Verificación por Fotografía (Detección AR)',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'El turista debe buscar y enfocar con la cámara los objetos registrados para que el modelo AR confirme la visita.',
                style: TextStyle(fontSize: 12),
              ),
              secondary: const Icon(Icons.camera_alt_outlined),
              value: _requiresPhoto,
              onChanged: (val) => setState(() => _requiresPhoto = val),
            ),
            if (_requiresPhoto) ...[
              const SizedBox(height: 8),
              _buildChallengePhotoRequirementCard(),
              const SizedBox(height: 8),
            ],
            const Divider(),

            // 4. Verificación NFC
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Verificación por Chip NFC',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'El turista aproxima su teléfono a una etiqueta NFC instalada en el sitio.',
                style: TextStyle(fontSize: 12),
              ),
              secondary: const Icon(Icons.nfc_rounded),
              value: _requiresNfc,
              onChanged: (val) {
                setState(() {
                  _requiresNfc = val;
                  if (val && _expectedNfcController.text.trim().isEmpty) {
                    _generateNfcCode();
                  }
                });
              },
            ),
            if (_requiresNfc) ...[
              Padding(
                padding: const EdgeInsets.only(left: 48, right: 16, bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextFormField(
                      controller: _expectedNfcController,
                      decoration: const InputDecoration(
                        labelText: 'Código NFC esperado *',
                        helperText: 'Payload o identificador de la etiqueta NFC',
                      ),
                      validator: (val) {
                        if (!_requiresNfc) return null;
                        if (val == null || val.trim().isEmpty) {
                          return 'Ingresa el código NFC esperado';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 6),
                    TextButton.icon(
                      onPressed: _generateNfcCode,
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                      label: const Text('Generar código estándar NFC'),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // --- Widget: Tarjeta de Desafíos Fotográficos de Visita (Múltiples) ---
  Widget _buildChallengePhotoRequirementCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _challengeDrafts.isNotEmpty
              ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.5)
              : Theme.of(context).colorScheme.error,
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.camera_enhance_rounded,
                color: Theme.of(context).colorScheme.primary,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Desafíos Fotográficos de Visita (${_challengeDrafts.length}) *',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Registra los objetos o monumentos que los turistas deberán buscar y enfocar con la cámara AR en la app de TuriStar para validar su visita al sitio. Cada objeto se registra con varias vistas desde distintos ángulos.',
            style: TextStyle(fontSize: 12, color: Colors.black87),
          ),
          const SizedBox(height: 12),

          if (_challengeDrafts.isEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Theme.of(context).colorScheme.error.withValues(alpha: 0.4)),
              ),
              child: Column(
                children: [
                  Icon(
                    Icons.add_a_photo_outlined,
                    size: 40,
                    color: Theme.of(context).colorScheme.error,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'No hay desafíos fotográficos registrados',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Debes agregar al menos un objeto con sus vistas de referencia para activar este requisito.',
                    style: TextStyle(fontSize: 11.5, color: Colors.black54),
                  ),
                ],
              ),
            ),
          ] else ...[
            for (var i = 0; i < _challengeDrafts.length; i++) ...[
              _buildChallengeItemCard(_challengeDrafts[i], i),
              const SizedBox(height: 8),
            ],
          ],

          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _showChallengeDialog(),
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
            label: Text(_challengeDrafts.isEmpty
                ? 'Agregar primer Desafío Fotográfico *'
                : 'Agregar otro Desafío Fotográfico'),
          ),
        ],
      ),
    );
  }

  /// Etiqueta con el número de vistas y la exigencia (o aviso de foto única).
  Widget _recognitionBadge(int viewCount, double tolerance, Color color) {
    final legacy = viewCount == 0;
    final badgeColor = legacy ? Colors.orange.shade800 : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        legacy ? 'FOTO ÚNICA' : '$viewCount vistas · ${(tolerance * 100).round()}%',
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: badgeColor),
      ),
    );
  }

  // --- Widget: Tarjeta individual de un Desafío en la lista ---
  Widget _buildChallengeItemCard(_ChallengeDraft draft, int index) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: 56,
              height: 56,
              color: Colors.grey.shade300,
              child: _referenceThumb(draft.views, draft.legacyPhotoPath),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        draft.title,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                      ),
                    ),
                    _recognitionBadge(draft.views.length, draft.tolerance, Colors.green),
                  ],
                ),
                if (draft.hint != null && draft.hint!.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    '💡 ${draft.hint}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: Colors.black54),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            icon: const Icon(Icons.edit_outlined, size: 18),
            tooltip: 'Editar desafío',
            onPressed: () => _showChallengeDialog(existingDraft: draft, index: index),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.red),
            tooltip: 'Eliminar desafío',
            onPressed: () => _removeChallenge(index),
          ),
        ],
      ),
    );
  }

  // --- Widget: Sección de Marcadores AR Interactivos y Audioguías ---
  Widget _buildArMarkersSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.view_in_ar_rounded, color: Colors.deepOrange),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Marcadores AR y Audioguías (Puntos AR)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Registra monumentos, esculturas, placas o puntos emblemáticos con varias vistas para que la cámara AR los reconozca al apuntarlos. Al detectarlos, mostrará el texto informativo y/o reproducirá la audioguía MP3 subida al portal.',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 14),

            if (_arMarkerDrafts.isEmpty) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
                ),
                child: const Column(
                  children: [
                    Icon(Icons.view_in_ar_outlined, size: 40, color: Colors.grey),
                    SizedBox(height: 8),
                    Text(
                      'No hay marcadores AR interactivos registrados',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Puedes agregar tantos marcadores como desees para enriquecer la experiencia de los turistas.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ] else ...[
              for (var i = 0; i < _arMarkerDrafts.length; i++) ...[
                _buildArMarkerCard(_arMarkerDrafts[i], i),
                const SizedBox(height: 10),
              ],
            ],

            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => _showArMarkerDialog(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Agregar Marcador AR interactivo'),
            ),
          ],
        ),
      ),
    );
  }

  // --- Widget: Tarjeta individual de un Marcador AR registrado ---
  Widget _buildArMarkerCard(_ArMarkerDraft draft, int index) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Miniatura de la foto
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: 64,
              height: 64,
              color: Colors.grey.shade300,
              child: _referenceThumb(draft.views, draft.legacyPhotoPath),
            ),
          ),
          const SizedBox(width: 12),

          // Información del marcador
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        draft.title,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ),
                    _recognitionBadge(draft.views.length, draft.tolerance, Colors.deepOrange),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  draft.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.black87),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      draft.hasAudio ? Icons.headphones_rounded : Icons.volume_off_rounded,
                      size: 14,
                      color: draft.hasAudio ? Colors.blue : Colors.grey,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        draft.audioDisplayLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: draft.hasAudio ? Colors.blue.shade800 : Colors.grey,
                          fontWeight: draft.hasAudio ? FontWeight.w600 : FontWeight.normal,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // Botones de acción
          Column(
            children: [
              IconButton(
                icon: const Icon(Icons.edit_outlined, size: 18),
                tooltip: 'Editar marcador',
                onPressed: () => _showArMarkerDialog(existingDraft: draft, index: index),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.red),
                tooltip: 'Eliminar marcador',
                onPressed: () => _removeArMarker(index),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --- Widget: Insignia de Recompensa ---
  Widget _buildBadgeSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.military_tech_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Insignia de visita (Recompensa)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Premia a los turistas otorgando una insignia digital al validar su visita en este sitio.',
              style: TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 14),

            // Título de la insignia
            TextFormField(
              controller: _badgeTitleController,
              decoration: const InputDecoration(
                labelText: 'Título de la insignia (opcional)',
                hintText: 'Ej. Explorador de Galileo, Guardián de La Cerra',
                prefixIcon: Icon(Icons.badge_outlined),
              ),
            ),
            const SizedBox(height: 14),

            // Identificador del icono de la insignia
            TextFormField(
              controller: _badgeIconController,
              decoration: InputDecoration(
                labelText: 'Identificador del icono de la insignia',
                hintText: 'Ej. workspace_premium, school, castle, hiking...',
                prefixIcon: Icon(
                  _iconDataFor(_badgeIconController.text.trim()),
                ),
                helperText: 'Escribe el nombre del icono o selecciona una de las sugerencias rápidas abajo',
              ),
              onChanged: (_) {
                setState(() {});
              },
            ),
            const SizedBox(height: 12),

            const Text(
              'Sugerencias rápidas de iconos:',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 8),

            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in _availableBadgeIcons)
                  ChoiceChip(
                    avatar: Icon(
                      _iconDataFor(item.$1),
                      size: 18,
                      color: _badgeIconController.text.trim() == item.$1
                          ? Colors.white
                          : Theme.of(context).colorScheme.primary,
                    ),
                    label: Text(item.$2),
                    selected: _badgeIconController.text.trim() == item.$1,
                    onSelected: (selected) {
                      if (selected) {
                        setState(() {
                          _badgeIconController.text = item.$1;
                        });
                      }
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
