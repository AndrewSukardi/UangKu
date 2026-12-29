import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';

import 'package:UangKu/core/app_route.dart';
import 'package:UangKu/l10n/app_language.dart';
import 'package:UangKu/services/receipt_alignment.dart';
import 'package:UangKu/services/receipt_scanner.dart';
import 'package:UangKu/services/transaction_photo.dart';
import 'package:UangKu/theme/app_theme.dart';
import 'package:UangKu/theme/theme_extensions.dart';
import 'package:UangKu/widgets/transaction_photo.dart';

/// Keep each OCR result with its own JPEG until the batch is confirmed.
typedef CameraShot = ({Uint8List jpeg, String? text});

class CameraResult {
  CameraResult(List<CameraShot> shots)
    : photos = [for (final shot in shots) shot.jpeg],
      text = _combinedText(shots);

  static String? _combinedText(List<CameraShot> shots) {
    final pages = shots.map((shot) => shot.text).nonNulls;
    return pages.isEmpty ? null : pages.join('\n');
  }

  final List<Uint8List> photos;
  final String? text;
}

class TransactionCamera extends StatefulWidget {
  const TransactionCamera({super.key, this.reader, required this.maxPhotos})
    : assert(maxPhotos > 0);
  final ReceiptReader? reader;
  final int maxPhotos;
  bool get scan => reader != null;

  static bool get supported => Platform.isAndroid || Platform.isIOS;

  static Future<CameraResult?> open(
    BuildContext context, {
    required int maxPhotos,
    ReceiptReader? reader,
  }) => Navigator.of(context, rootNavigator: true).push(
    AppRoute.slideUp<CameraResult>(
      TransactionCamera(maxPhotos: maxPhotos, reader: reader),
    ),
  );

  @override
  State<TransactionCamera> createState() => _TransactionCameraState();
}

class _TransactionCameraState extends State<TransactionCamera>
    with WidgetsBindingObserver {
  CameraController? _controller;
  List<CameraDescription> _cameras = [];
  CameraDescription? _lens;
  String? _failure;
  bool _paused = false;
  bool _busy = false;
  bool _detected = false;
  FlashMode _flash = FlashMode.auto;
  final _shots = <CameraShot>[];
  int get _remaining => widget.maxPhotos - _shots.length;
  final _sampleClock = Stopwatch()..start();
  Future<void> _session = Future.value();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _restart();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _paused = true;
      _session = _session.then((_) => _release());
    } else if (state == AppLifecycleState.resumed && _paused) {
      // A permission dialog can resume the app without pausing the camera.
      _paused = false;
      if (!_busy) _restart();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_session.then((_) => _release()));
    super.dispose();
  }

  Future<void> _release() async {
    final camera = _controller;
    _controller = null;
    if (camera == null) return;
    try {
      if (camera.value.isStreamingImages) await camera.stopImageStream();
    } on CameraException {
      // The OS may already have closed the stream in the background.
    } finally {
      await camera.dispose();
    }
  }

  CameraDescription? get _otherLens => _cameras
      .where(
        (c) =>
            c.lensDirection != _lens?.lensDirection &&
            c.lensDirection != CameraLensDirection.external,
      )
      .firstOrNull;

  void _restart() {
    // Serialize native camera sessions across permission prompts and flips.
    _session = _session.then((_) async {
      if (!mounted) return;
      setState(() {
        _failure = null;
        _detected = false;
      });
      await _release();
      if (!mounted) return;
      try {
        if (_cameras.isEmpty) _cameras = await availableCameras();
        if (!mounted) return;
        _lens ??= _cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => _cameras.first,
        );
        final camera = _controller = CameraController(
          _lens!,
          ResolutionPreset.veryHigh,
          enableAudio: false,
          imageFormatGroup: ImageFormatGroup.yuv420,
        );
        await camera.initialize();
        if (!mounted) return;
        try {
          await camera.setFlashMode(
            _lens!.lensDirection == CameraLensDirection.back
                ? _flash
                : FlashMode.off,
          );
        } on CameraException {
          if (_lens!.lensDirection == CameraLensDirection.back) {
            _flash = FlashMode.off;
            try {
              await camera.setFlashMode(_flash);
            } on CameraException {
              // Some cameras do not have a flash.
            }
          }
        }
        await _startGuide(camera);
        if (mounted) setState(() {});
      } catch (error) {
        debugPrint('Camera startup failed: $error');
        await _release();
        if (mounted) setState(() => _failure = cameraStartupMessage(error));
      }
    });
  }

  Future<void> _startGuide(CameraController camera) async {
    if (!widget.scan || !camera.supportsImageStreaming()) return;
    try {
      await camera.startImageStream(_sample);
    } on CameraException {
      // Still photos are independently checked at full resolution.
    }
  }

  void _sample(CameraImage frame) {
    if (!mounted ||
        _busy ||
        _sampleClock.elapsedMilliseconds < 250 ||
        frame.format.group != ImageFormatGroup.yuv420 ||
        frame.planes.isEmpty) {
      return;
    }
    _sampleClock.reset();
    final plane = frame.planes.first;
    final stride = plane.bytesPerPixel ?? 1;
    final corners = receiptCorners(
      frame.width,
      frame.height,
      (x, y) => plane.bytes[y * plane.bytesPerRow + x * stride],
    );
    if (_detected != (corners != null)) {
      setState(() => _detected = corners != null);
    }
  }

  Future<void> _setFlash(FlashMode mode) async {
    final camera = _controller;
    if (camera == null || _busy) return;
    try {
      await camera.setFlashMode(mode);
      if (mounted && camera == _controller) setState(() => _flash = mode);
    } on CameraException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.tr('Flash unavailable'))),
        );
      }
    }
  }

  Future<CameraShot> _prepare(XFile file, {required bool fromCamera}) async {
    String? text;
    final reader = widget.reader;
    final jpeg = await prepareTransactionPhoto(
      file,
      alignReceipt: fromCamera && widget.scan,
      onOriginal: reader == null
          ? null
          : (path) async {
              try {
                text = await reader(path);
              } catch (_) {
                // Keep the photo available for a manual retry.
              }
            },
    );
    return (jpeg: jpeg, text: text);
  }

  Future<void> _addPhotos({required bool fromCamera}) async {
    final camera = _controller;
    if (_busy || _remaining == 0 || (fromCamera && camera == null)) return;
    setState(() => _busy = true);
    var restart = false;
    try {
      if (camera != null && camera.value.isStreamingImages) {
        await camera.stopImageStream();
      }
      final files = fromCamera
          ? [await camera!.takePicture()]
          : await pickGalleryFiles(_remaining);
      // Compress one full-size image at a time, then commit the selection together.
      final added = <CameraShot>[];
      for (final file in files) {
        if (!mounted) return;
        added.add(await _prepare(file, fromCamera: fromCamera));
      }
      if (mounted) _shots.addAll(added);
    } catch (error) {
      if (!mounted) return;
      restart = fromCamera;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error is PhotoLimitExceeded
                ? context.tr('Choose up to {0} more photos.', [_remaining])
                : context.tr(
                    'Could not attach photo. Check permissions or try another image.',
                  ),
          ),
        ),
      );
    } finally {
      if (mounted &&
          !_paused &&
          !restart &&
          camera != null &&
          camera == _controller) {
        await _startGuide(camera);
      }
      if (mounted) {
        setState(() => _busy = false);
        if (!_paused &&
            (restart || (_controller == null && _failure == null))) {
          _restart();
        }
      }
    }
  }

  void _finish() {
    if (!_busy && _shots.isNotEmpty) {
      Navigator.pop(context, CameraResult(_shots));
    }
  }

  @override
  Widget build(BuildContext context) {
    final camera = _controller;
    final ready =
        camera != null && camera.value.isInitialized && _failure == null;
    // Dark surround keeps the live view legible in either app theme.
    return Theme(
      data: AppTheme.dark,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: CameraView(
          scan: widget.scan,
          detected: _detected,
          flash: _lens?.lensDirection == CameraLensDirection.back
              ? _flash
              : FlashMode.off,
          busy: _busy,
          photos: [for (final shot in _shots) shot.jpeg],
          onChanged: (kept) => setState(() {
            _shots.retainWhere((shot) => kept.contains(shot.jpeg));
          }),
          atLimit: _remaining == 0,
          gallery: () => _addPhotos(fromCamera: false),
          finish: _finish,
          preview: ready ? _Preview(camera) : null,
          failure: _failure,
          retry: _restart,
          setFlash: ready && _lens?.lensDirection == CameraLensDirection.back
              ? _setFlash
              : null,
          flip: ready && _otherLens != null
              ? () {
                  _lens = _otherLens;
                  _restart();
                }
              : null,
          capture: ready ? () => _addPhotos(fromCamera: true) : null,
        ),
      ),
    );
  }
}

String cameraStartupMessage(Object error) => switch (error) {
  CameraException(
    code: 'CameraAccessDenied' || 'CameraAccessDeniedWithoutPrompt',
  ) =>
    'Camera unavailable. Allow camera access in Settings and try again.',
  CameraException(code: 'CameraAccessRestricted') =>
    'Camera access is restricted on this device.',
  MissingPluginException() || PlatformException(code: 'channel-error') =>
    'Camera support is missing. Update the app and try again.',
  _ =>
    'Could not start the camera. Try again or choose a photo from the gallery.',
};

class _Preview extends StatelessWidget {
  const _Preview(this.camera);
  final CameraController camera;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: camera,
    builder: (context, value, child) {
      final size = value.previewSize!;
      final portrait =
          value.deviceOrientation == DeviceOrientation.portraitUp ||
          value.deviceOrientation == DeviceOrientation.portraitDown;
      return FittedBox(
        fit: BoxFit.cover,
        child: SizedBox.fromSize(
          size: portrait ? size.flipped : size,
          child: CameraPreview(camera),
        ),
      );
    },
  );
}

class CameraView extends StatelessWidget {
  const CameraView({
    super.key,
    required this.scan,
    required this.detected,
    required this.flash,
    required this.busy,
    this.photos = const [],
    this.atLimit = false,
    required this.onChanged,
    required this.gallery,
    this.finish,
    this.preview,
    this.failure,
    this.retry,
    this.setFlash,
    this.flip,
    this.capture,
  });
  final bool scan, detected, busy, atLimit;
  final FlashMode flash;
  final ValueChanged<FlashMode>? setFlash;
  final List<Uint8List> photos;
  final ValueChanged<List<Uint8List>> onChanged;
  final VoidCallback gallery;
  final VoidCallback? finish;
  final Widget? preview;
  final String? failure;
  final VoidCallback? retry, flip, capture;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final count = photos.length;
    final countLabel = count == 1
        ? context.tr('1 photo')
        : context.tr('{0} photos', [count]);
    Widget control(IconData icon, String tooltip, VoidCallback? tap) =>
        IconButton(
          tooltip: tooltip,
          style:
              IconButton.styleFrom(
                minimumSize: const Size.square(AppDimensions.touchTarget),
                backgroundColor: context.controlColor,
                foregroundColor: colors.onSurface,
              ).copyWith(
                backgroundBuilder: context.glass?.buttonLayer(
                  shape: const CircleBorder(),
                ),
              ),
          onPressed: busy ? null : tap,
          icon: Icon(icon),
        );
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: AppDimensions.formHorizontalPadding.copyWith(
              top: AppDimensions.space8,
              bottom: AppDimensions.space16,
            ),
            child: Column(
              spacing: AppDimensions.space16,
              children: [
                Row(
                  spacing: AppDimensions.space8,
                  children: [
                    control(
                      PhosphorIconsBold.x,
                      MaterialLocalizations.of(context).closeButtonTooltip,
                      () => Navigator.pop(context),
                    ),
                    Expanded(
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: _CameraLabel(
                            label: scan
                                ? context.tr('Scan receipt: ON')
                                : context.tr('Photo'),
                            icon: scan
                                ? PhosphorIconsBold.scan
                                : PhosphorIconsBold.camera,
                          ),
                        ),
                      ),
                    ),
                    _FlashMenu(mode: flash, onChanged: busy ? null : setFlash),
                    control(
                      PhosphorIconsBold.cameraRotate,
                      context.tr('Switch camera'),
                      flip,
                    ),
                  ],
                ),
                Expanded(
                  child: Material(
                    color: colors.surface,
                    borderRadius: AppDimensions.cardRadius,
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (preview != null) ...[
                          preview!,
                          if (scan)
                            Padding(
                              padding: EdgeInsets.only(
                                bottom: count > 0
                                    ? AppDimensions.controlHeight
                                    : 0,
                              ),
                              child: _ReceiptGuide(detected: detected),
                            ),
                        ] else if (failure != null)
                          Center(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.all(
                                AppDimensions.space16,
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    context.tr(failure!),
                                    textAlign: TextAlign.center,
                                  ),
                                  TextButton(
                                    onPressed: retry,
                                    child: Text(context.tr('Try again')),
                                  ),
                                ],
                              ),
                            ),
                          )
                        else
                          const Center(child: CircularProgressIndicator()),
                        if (count > 0)
                          PositionedDirectional(
                            bottom: AppDimensions.space8,
                            start: AppDimensions.space8,
                            end: AppDimensions.space8,
                            child: Center(
                              child: TextButton.icon(
                                style:
                                    TextButton.styleFrom(
                                      backgroundColor:
                                          context.glass?.overlay ??
                                          context.theme.scaffoldBackgroundColor,
                                      foregroundColor: colors.onSurface,
                                      padding:
                                          AppDimensions.formHorizontalPadding,
                                      textStyle: context.text.labelSmall,
                                    ).copyWith(
                                      backgroundBuilder: context.glass
                                          ?.buttonLayer(),
                                    ),
                                onPressed: busy
                                    ? null
                                    : () => showPhotoManager(
                                        context,
                                        photos: photos,
                                        onChanged: onChanged,
                                      ),
                                icon: const Icon(
                                  PhosphorIconsBold.caretUp,
                                  size: AppDimensions.space16,
                                ),
                                label: Text(
                                  atLimit
                                      ? context.tr(
                                          '{0} attached · Limit reached',
                                          [count],
                                        )
                                      : countLabel,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: control(
                          PhosphorIconsBold.images,
                          context.tr('Choose from gallery'),
                          atLimit ? null : gallery,
                        ),
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.onSurface, width: 2),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(AppDimensions.space8),
                        child: IconButton.filled(
                          tooltip: context.tr('Take a photo'),
                          style: IconButton.styleFrom(
                            minimumSize: const Size.square(
                              AppDimensions.controlHeight,
                            ),
                            backgroundColor: colors.primary,
                            foregroundColor: colors.onPrimary,
                          ),
                          onPressed: busy || atLimit ? null : capture,
                          icon: busy
                              ? const SizedBox.square(
                                  dimension: AppDimensions.iconSize,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  PhosphorIconsBold.camera,
                                  size: AppDimensions.space24,
                                ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: count == 0
                            ? null
                            : Badge(
                                backgroundColor: colors.surface,
                                textColor: colors.onSurface,
                                label: Text('$count'),
                                child: IconButton.filled(
                                  tooltip: context.tr('Done'),
                                  style: IconButton.styleFrom(
                                    minimumSize: const Size.square(
                                      AppDimensions.controlHeight,
                                    ),
                                    backgroundColor: colors.primary,
                                    foregroundColor: colors.onPrimary,
                                  ),
                                  onPressed: busy ? null : finish,
                                  icon: const Icon(PhosphorIconsBold.check),
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FlashMenu extends StatelessWidget {
  const _FlashMenu({required this.mode, required this.onChanged});

  final FlashMode mode;
  final ValueChanged<FlashMode>? onChanged;

  @override
  Widget build(BuildContext context) {
    final options = {
      FlashMode.auto: context.tr('Flash auto'),
      FlashMode.always: context.tr('Flash on'),
      FlashMode.off: context.tr('Flash off'),
    };
    return PopupMenuButton<FlashMode>(
      tooltip: options[mode],
      enabled: onChanged != null,
      onSelected: onChanged,
      position: PopupMenuPosition.under,
      style:
          IconButton.styleFrom(
            minimumSize: const Size.square(AppDimensions.touchTarget),
            backgroundColor: context.controlColor,
            foregroundColor: context.colors.onSurface,
          ).copyWith(
            backgroundBuilder: context.glass?.buttonLayer(
              shape: const CircleBorder(),
            ),
          ),
      icon: switch (mode) {
        FlashMode.auto => const Icon(Icons.flash_auto_rounded),
        FlashMode.off => const Icon(PhosphorIconsBold.lightningSlash),
        _ => const Icon(PhosphorIconsBold.lightning),
      },
      itemBuilder: (_) => [
        for (final entry in options.entries)
          CheckedPopupMenuItem(
            value: entry.key,
            checked: entry.key == mode,
            child: Text(entry.value),
          ),
      ],
    );
  }
}

class _CameraLabel extends StatelessWidget {
  const _CameraLabel({required this.label, this.icon});
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final foreground = icon == null
        ? colors.onSurface
        : colors.onPrimaryContainer;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: icon == null
            ? context.glass?.overlay ?? context.theme.scaffoldBackgroundColor
            : colors.primaryContainer,
        borderRadius: AppDimensions.controlRadius,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimensions.space16,
          vertical: AppDimensions.space8,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: AppDimensions.space8,
          children: [
            if (icon != null) Icon(icon, color: foreground),
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: context.text.labelMedium?.copyWith(color: foreground),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptGuide extends StatelessWidget {
  const _ReceiptGuide({required this.detected});
  final bool detected;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Stack(
      alignment: Alignment.center,
      children: [
        FractionallySizedBox(
          widthFactor: .72,
          heightFactor: .52,
          child: CustomPaint(
            painter: _Corners(
              detected
                  ? context.extra.success.foreground
                  : context.colors.primary,
              context.glass?.overlay ?? context.theme.scaffoldBackgroundColor,
            ),
          ),
        ),
        Align(
          alignment: const Alignment(0, .76),
          child: Padding(
            padding: AppDimensions.formHorizontalPadding,
            child: _CameraLabel(
              icon: detected ? PhosphorIconsBold.caretUp : null,
              label: detected
                  ? context.tr('Receipt detected')
                  : context.tr('Align receipt inside the frame'),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Corners extends CustomPainter {
  const _Corners(this.color, this.outline);
  final Color color, outline;

  @override
  void paint(Canvas canvas, Size size) {
    final length = math.min(AppDimensions.space32, size.shortestSide / 3);
    final corner = Path()
      ..moveTo(0, length)
      ..quadraticBezierTo(0, 0, length, 0);
    for (var i = 0; i < 4; i++) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(
        corner,
        paint
          ..color = outline
          ..strokeWidth = 4,
      );
      canvas.drawPath(
        corner,
        paint
          ..color = color
          ..strokeWidth = 2,
      );
      canvas.translate(i.isEven ? size.width : size.height, 0);
      canvas.rotate(math.pi / 2);
    }
  }

  @override
  bool shouldRepaint(_Corners oldDelegate) =>
      color != oldDelegate.color || outline != oldDelegate.outline;
}
