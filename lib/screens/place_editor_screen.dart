import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:turistar_admin/data/places_repository.dart';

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

class _PlaceEditorScreenState extends State<PlaceEditorScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _municipalityController;
  late final TextEditingController _gpsRadiusController;
  late final TextEditingController _expectedQrController;
  late final TextEditingController _expectedNfcController;
  late final TextEditingController _badgeTitleController;
  late final TextEditingController _badgeIconController;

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
      ]);
      if (!mounted) return;
      final categories = results[0] as List<PlaceCategory>;
      final departments = results[1] as List<PlaceDepartment>;

      setState(() {
        _categories = categories;
        _departments = departments;
        _loadingDependencies = false;

        // Si la categoría seleccionada no existe o es nula, usar la primera si está disponible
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

        // Emparejar departamento usando la tabla de departamentos de Supabase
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
          _error = 'No se pudieron cargar categorías y departamentos.';
        });
      }
    }
  }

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

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedCategoryId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Debe seleccionar una categoría.')),
      );
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      List<PlaceImage>? updatedImages;
      if (_newImageBytes != null) {
        final path = await widget.repository.uploadImage(
          widget.place.id,
          _newImageBytes!,
          fileName: _newImageFileName,
        );
        updatedImages = [PlaceImage(storagePath: path, order: 1)];
      } else if (_photoRemoved) {
        updatedImages = const <PlaceImage>[];
      }

      final gpsRadius = _requiresGps
          ? int.tryParse(_gpsRadiusController.text.trim()) ?? 300
          : null;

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
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sitio turístico actualizado con éxito.')),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Error al guardar los cambios: $e';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al guardar: $e')),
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

                  // Sección: Fotografía
                  _buildPhotoSection(),
                  const SizedBox(height: 18),

                  // Sección: Información Básica
                  _buildBasicInfoSection(),
                  const SizedBox(height: 18),

                  // Sección: Validaciones de Visita
                  _buildVisitValidationsSection(),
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

            // Vista previa de la foto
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
                          if (snapshot.connectionState !=
                              ConnectionState.done) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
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

            // Botones de acción para fotografía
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
              decoration: const InputDecoration(
                labelText: 'Categoría *',
                prefixIcon: Icon(Icons.category_outlined),
              ),
              items: [
                for (final category in _categories ?? <PlaceCategory>[])
                  DropdownMenuItem<int>(
                    value: category.id,
                    child: Text(category.name),
                  ),
              ],
              onChanged: (val) => setState(() => _selectedCategoryId = val),
              validator: (val) =>
                  val == null ? 'Selecciona una categoría' : null,
            ),
            const SizedBox(height: 16),

            // Departamento desde la tabla Supabase 'departamentos'
            DropdownButtonFormField<String>(
              initialValue: _selectedDepartment,
              decoration: const InputDecoration(
                labelText: 'Departamento',
                prefixIcon: Icon(Icons.map_outlined),
                helperText: 'Cargado directamente desde la tabla departamentos de Supabase',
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
              'Configura qué métodos y requisitos debe cumplir el usuario para confirmar y validar su visita en el sitio:',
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
                'Requiere que el dispositivo del turista esté físicamente en el sitio dentro del radio.',
                style: TextStyle(fontSize: 12),
              ),
              secondary: const Icon(Icons.gps_fixed_rounded),
              value: _requiresGps,
              onChanged: (val) => setState(() => _requiresGps = val),
            ),
            if (_requiresGps) ...[
              Padding(
                padding: const EdgeInsets.only(left: 48, right: 16, bottom: 8),
                child: Row(
                  children: [
                    Expanded(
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

            // 3. Verificación Fotografía
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Verificación por Fotografía',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'El turista debe tomarse una foto o capturar el lugar en tiempo real como evidencia.',
                style: TextStyle(fontSize: 12),
              ),
              secondary: const Icon(Icons.camera_alt_outlined),
              value: _requiresPhoto,
              onChanged: (val) => setState(() => _requiresPhoto = val),
            ),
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
                Text(
                  'Insignia de visita (Recompensa)',
                  style: Theme.of(context).textTheme.titleMedium,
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

            // Selector de sugerencias rápidas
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
