import 'package:flutter/gestures.dart';

/// Perubahan satu langkah gestur cubit dua jari.
class PinchZoomUpdate {
  /// Titik tengah dua jari pada langkah ini (koordinat layar).
  final Offset focalPoint;

  /// Titik tengah dua jari pada langkah sebelumnya (koordinat layar).
  final Offset previousFocalPoint;

  /// Rasio jarak dua jari sekarang terhadap langkah sebelumnya.
  /// Lebih dari 1 berarti memperbesar, kurang dari 1 memperkecil.
  final double scaleRatio;

  const PinchZoomUpdate({
    required this.focalPoint,
    required this.previousFocalPoint,
    required this.scaleRatio,
  });
}

/// Recognizer cubit dua jari yang hanya menang arena gestur saat jari kedua
/// menyentuh layar.
///
/// Satu jari tidak pernah diterima recognizer ini, jadi seret bingkai,
/// seret handle, ketuk kelompok teks, dan pan gambar satu jari tetap milik
/// recognizer masing-masing. Begitu jari kedua turun sebelum seretan satu
/// jari diterima, recognizer ini menjadi eager winner untuk kedua pointer,
/// sehingga pinch bekerja di mana pun di preview, termasuk saat bingkai
/// seleksi sepenuh gambar menutupi InteractiveViewer di bawahnya.
class PinchZoomGestureRecognizer extends OneSequenceGestureRecognizer {
  PinchZoomGestureRecognizer({super.debugOwner});

  /// Dipanggil saat cubit dua jari mulai, dengan titik tengah awal.
  void Function(Offset focalPoint)? onPinchStart;

  /// Dipanggil setiap gerakan selama cubit dua jari berlangsung.
  void Function(PinchZoomUpdate update)? onPinchUpdate;

  /// Dipanggil saat cubit berakhir karena salah satu jari terangkat/batal.
  void Function()? onPinchEnd;

  final Map<int, Offset> _pointers = <int, Offset>{};
  bool _pinchAccepted = false;
  bool _pinchStarted = false;

  /// Setelah cubit berakhir di tengah sentuhan, cubit baru tidak dimulai
  /// sampai semua jari terangkat agar titik tengah tidak melompat.
  bool _endedUntilAllUp = false;
  Offset? _lastFocalPoint;
  double? _lastSpan;

  Offset get _focalPoint {
    final points = _pointers.values.take(2).toList();
    return (points[0] + points[1]) / 2;
  }

  double get _span {
    final points = _pointers.values.take(2).toList();
    return (points[0] - points[1]).distance;
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerDownEvent) {
      _pointers[event.pointer] = event.position;
      if (_pointers.length == 2 && !_pinchAccepted && !_endedUntilAllUp) {
        _pinchAccepted = true;
        _lastFocalPoint = _focalPoint;
        _lastSpan = _span;
        resolve(GestureDisposition.accepted);
      }
      return;
    }

    if (event is PointerMoveEvent) {
      if (!_pointers.containsKey(event.pointer)) return;
      _pointers[event.pointer] = event.position;
      if (!_pinchStarted || _pointers.length < 2) return;
      final focalPoint = _focalPoint;
      final span = _span;
      final previousFocalPoint = _lastFocalPoint;
      final previousSpan = _lastSpan;
      if (previousFocalPoint == null ||
          previousSpan == null ||
          previousSpan <= 0 ||
          span <= 0) {
        _lastFocalPoint = focalPoint;
        _lastSpan = span;
        return;
      }
      onPinchUpdate?.call(
        PinchZoomUpdate(
          focalPoint: focalPoint,
          previousFocalPoint: previousFocalPoint,
          scaleRatio: span / previousSpan,
        ),
      );
      _lastFocalPoint = focalPoint;
      _lastSpan = span;
      return;
    }

    if (event is PointerUpEvent || event is PointerCancelEvent) {
      _pointers.remove(event.pointer);
      if (_pinchStarted) {
        _pinchStarted = false;
        _pinchAccepted = false;
        _endedUntilAllUp = _pointers.isNotEmpty;
        _lastFocalPoint = null;
        _lastSpan = null;
        onPinchEnd?.call();
      }
      stopTrackingIfPointerNoLongerDown(event);
    }
  }

  @override
  void acceptGesture(int pointer) {
    if (_pinchAccepted && !_pinchStarted && _pointers.length >= 2) {
      _pinchStarted = true;
      onPinchStart?.call(_focalPoint);
    }
  }

  @override
  void rejectGesture(int pointer) {
    _pointers.remove(pointer);
    stopTrackingPointer(pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    if (!_pinchStarted) {
      resolve(GestureDisposition.rejected);
    }
    _pointers.clear();
    _pinchAccepted = false;
    _pinchStarted = false;
    _endedUntilAllUp = false;
    _lastFocalPoint = null;
    _lastSpan = null;
  }

  @override
  String get debugDescription => 'pinch zoom dua jari';
}
