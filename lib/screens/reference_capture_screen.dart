import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:turistar_admin/app/theme.dart';
import 'package:turistar_admin/recognition/embedding_worker.dart';
import 'package:turistar_admin/recognition/frame_data.dart';

/// Una vista capturada y analizada, pendiente de subir a Supabase.
class CapturedView {
  const CapturedView({required this.embedding, required this.thumbnailJpeg});

  final Float32List embedding;
  final Uint8List thumbnailJpeg;
}

/// Captura varias vistas de un objeto con la cámara en vivo, con el mismo
/// proceso que usa la app turística al reconocer (mismo recorte, rotación y
/// modelo). Tocar el obturador toma una vista; mantenerlo presionado captura
/// en ráfaga mientras se rodea el objeto.
///
/// Devuelve la lista de [CapturedView] al pulsar «Listo».
class ReferenceCaptureScreen extends StatefulWidget {
  const ReferenceCaptureScreen({
    super.key,
    required this.objectName,
    this.existingCount = 0,
  });

  final String objectName;

  /// Vistas que ya tiene el objeto (para mostrar el total).
  final int existingCount;

  static Future<List<CapturedView>?> open(
    BuildContext context, {
    required String objectName,
    int existingCount = 0,
  }) =>
      Navigator.of(context, rootNavigator: true).push<List<CapturedView>>(
        MaterialPageRoute(
          builder: (_) => ReferenceCaptureScreen(
            objectName: objectName,
            existingCount: existingCount,
          ),
        ),
      );

  @override
  State<ReferenceCaptureScreen> createState() => _ReferenceCaptureScreenState();
}

class _ReferenceCaptureScreenState extends State<ReferenceCaptureScreen>
    with WidgetsBindingObserver {
  static const _burstInterval = Duration(milliseconds: 350);
  static const recommendedViews = 8;

  CameraController? _controller;
  int _rotation = 90;
  FrameData? _latestFrame;
  final _captured = <CapturedView>[];
  Timer? _burstTimer;
  bool _busy = false;
  bool _initializing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _burstTimer?.cancel();
    _disposeCamera();
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _stopBurst();
      _disposeCamera();
    } else if (state == AppLifecycleState.resumed) {
      _initCamera();
    }
  }

  Future<void> _disposeCamera() async {
    final c = _controller;
    _controller = null;
    _latestFrame = null;
    if (mounted) setState(() {});
    if (c == null) return;
    try {
      if (c.value.isStreamingImages) await c.stopImageStream();
    } catch (_) {}
    await c.dispose();
  }

  Future<void> _initCamera() async {
    if (_initializing || _controller != null) return;
    _initializing = true;
    try {
      // Cargar el modelo en paralelo para que la primera captura sea rápida.
      EmbeddingWorker.instance.ignore();
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw CameraException('none', 'No se encontró cámara');
      final camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup:
            Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.yuv420,
      );
      await controller.initialize();
      _rotation = camera.sensorOrientation;
      await controller.startImageStream((image) {
        _latestFrame = FrameData.fromCameraImage(image, _rotation);
      });
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _error = null;
      });
    } on CameraException catch (e) {
      if (mounted) {
        setState(() => _error = e.code == 'CameraAccessDenied'
            ? 'Permiso de cámara denegado. Actívalo en los ajustes del teléfono.'
            : 'Error de cámara: ${e.description ?? e.code}');
      }
    } finally {
      _initializing = false;
    }
  }

  Future<void> _capture() async {
    final frame = _latestFrame;
    if (frame == null || _busy) return;
    _busy = true;
    try {
      final worker = await EmbeddingWorker.instance;
      final result = await worker.embed(frame, withThumbnail: true);
      if (!mounted) return;
      HapticFeedback.selectionClick();
      setState(() {
        _captured.add(CapturedView(
          embedding: result.embedding,
          thumbnailJpeg: result.thumbnailJpeg!,
        ));
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      _busy = false;
    }
  }

  void _startBurst() {
    _capture();
    _burstTimer = Timer.periodic(_burstInterval, (_) => _capture());
    setState(() {});
  }

  void _stopBurst() {
    _burstTimer?.cancel();
    _burstTimer = null;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final count = _captured.length;
    final total = widget.existingCount + count;
    final bursting = _burstTimer != null;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: AppColors.navy,
        foregroundColor: Colors.white,
        titleTextStyle: const TextStyle(
          color: Colors.white,
          fontFamily: 'Montserrat',
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
        title: Text('Vistas: ${widget.objectName}', overflow: TextOverflow.ellipsis),
        actions: [
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: AppColors.yellow),
            onPressed: count == 0 ? null : () => Navigator.of(context).pop(_captured),
            icon: const Icon(Icons.check_rounded),
            label: Text('Listo ($count)'),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                _buildPreview(bursting),
                Positioned(
                  left: AppSpacing.small,
                  right: AppSpacing.small,
                  top: AppSpacing.small,
                  child: _HintCard(
                    text: total < recommendedViews
                        ? 'Llena el recuadro con el objeto y captura $recommendedViews o más vistas: '
                            'distintos ángulos, distancias y luz. Mantén presionado el botón para '
                            'capturar en ráfaga. ($total/$recommendedViews)'
                        : '¡Muy bien! $total vistas. Puedes agregar más para mejorar la precisión '
                            'o pulsar «Listo».',
                  ),
                ),
                if (_error != null)
                  Positioned(
                    left: AppSpacing.small,
                    right: AppSpacing.small,
                    bottom: AppSpacing.small,
                    child: _HintCard(text: _error!, color: const Color(0xFFC62828)),
                  ),
              ],
            ),
          ),
          _ThumbnailStrip(
            views: _captured,
            onRemove: (i) => setState(() => _captured.removeAt(i)),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.medium, top: AppSpacing.xSmall),
              child: GestureDetector(
                onTap: _capture,
                onLongPressStart: (_) => _startBurst(),
                onLongPressEnd: (_) => _stopBurst(),
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 4),
                  ),
                  padding: const EdgeInsets.all(4),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: bursting ? AppColors.orange : Colors.white,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreview(bool bursting) {
    if (_error != null && _controller == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.large),
          child: Text(_error!, textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white)),
        ),
      );
    }
    final c = _controller;
    if (c == null || !c.value.isInitialized) {
      return const Center(child: CircularProgressIndicator(color: AppColors.orange));
    }
    return LayoutBuilder(builder: (context, constraints) {
      // Vista previa vertical: aspectRatio es ancho/alto del sensor horizontal.
      final ar = c.value.aspectRatio;
      var w = constraints.maxWidth;
      var h = w * ar;
      if (h > constraints.maxHeight) {
        h = constraints.maxHeight;
        w = h / ar;
      }
      // Mismo recorte que analiza el modelo (kDefaultCropFraction del lado corto).
      final guide = w * kDefaultCropFraction;
      return Center(
        child: SizedBox(
          width: w,
          height: h,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CameraPreview(c),
              Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: guide,
                  height: guide,
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: bursting ? AppColors.orange : Colors.white,
                      width: 3,
                    ),
                    borderRadius: BorderRadius.circular(AppRadii.medium),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}

class _ThumbnailStrip extends StatelessWidget {
  const _ThumbnailStrip({required this.views, required this.onRemove});

  final List<CapturedView> views;
  final void Function(int index) onRemove;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 72,
      child: views.isEmpty
          ? const Center(
              child: Text('Aún no hay vistas capturadas',
                  style: TextStyle(color: Colors.white54)))
          : ListView.separated(
              scrollDirection: Axis.horizontal,
              reverse: true,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.small, vertical: 6),
              itemCount: views.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, i) {
                final index = views.length - 1 - i;
                return GestureDetector(
                  onTap: () => onRemove(index),
                  child: Tooltip(
                    message: 'Tocar para quitar',
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(views[index].thumbnailJpeg,
                          width: 60, height: 60, fit: BoxFit.cover, gaplessPlayback: true),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _HintCard extends StatelessWidget {
  const _HintCard({required this.text, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.small),
      decoration: BoxDecoration(
        color: color ?? AppColors.navy.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(AppRadii.small),
      ),
      child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 13)),
    );
  }
}
