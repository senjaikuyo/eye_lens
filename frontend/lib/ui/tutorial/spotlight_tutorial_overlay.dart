import 'package:flutter/material.dart';

/// Satu langkah tutorial: judul, deskripsi, dan target opsional.
/// Target null berarti kartu di tengah tanpa sorotan.
class SpotlightStep {
  final String title;
  final String description;
  final GlobalKey? targetKey;

  const SpotlightStep({
    required this.title,
    required this.description,
    this.targetKey,
  });
}

/// Overlay spotlight di atas UI asli: gelap semi-transparan dengan cutout
/// transparan tepat di komponen target (BlendMode.clear), tanpa outline.
/// UI di bawahnya tidak diubah sama sekali.
class SpotlightTutorialOverlay extends StatefulWidget {
  final List<SpotlightStep> steps;
  final VoidCallback onFinished;
  final VoidCallback onSkipped;
  final String skipLabel;
  final String nextLabel;
  final String startLabel;
  final ValueChanged<int>? onStepChanged;

  const SpotlightTutorialOverlay({
    super.key,
    required this.steps,
    required this.onFinished,
    required this.onSkipped,
    this.skipLabel = 'Lewati',
    this.nextLabel = 'Lanjut',
    this.startLabel = 'Mulai',
    this.onStepChanged,
  });

  @override
  State<SpotlightTutorialOverlay> createState() =>
      _SpotlightTutorialOverlayState();
}

class _SpotlightTutorialOverlayState extends State<SpotlightTutorialOverlay> {
  int _index = 0;
  Rect? _targetRect;
  final _cardKey = GlobalKey();
  double _cardHeight = 320;

  SpotlightStep get _step => widget.steps[_index];
  bool get _isLast => _index == widget.steps.length - 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void didUpdateWidget(SpotlightTutorialOverlay old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  /// Posisi aktual komponen target dari GlobalKey, bukan koordinat statis.
  void _measure() {
    if (!mounted) return;
    final key = _step.targetKey;
    Rect? rect;
    final ctx = key?.currentContext;
    if (ctx != null) {
      final box = ctx.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize && box.attached) {
        rect = box.localToGlobal(Offset.zero) & box.size;
      }
    }
    final cardBox = _cardKey.currentContext?.findRenderObject() as RenderBox?;
    final measuredHeight =
        (cardBox != null && cardBox.hasSize && cardBox.attached)
        ? cardBox.size.height
        : _cardHeight;
    if (rect != _targetRect || (measuredHeight - _cardHeight).abs() > 0.5) {
      setState(() {
        _targetRect = rect;
        _cardHeight = measuredHeight;
      });
    }
  }

  void _next() {
    if (_isLast) {
      widget.onFinished();
      return;
    }
    setState(() {
      _index++;
      _targetRect = null;
    });
    widget.onStepChanged?.call(_index);
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final padding = MediaQuery.paddingOf(context);
    // Ukur ulang tiap frame selesai: target dummy baru muncul berganti langkah.
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());

    final cardWidth = (size.width - 32).clamp(260.0, 360.0);
    final safeTop = padding.top + 12;
    final safeBottom = size.height - padding.bottom - 12;
    final maxCardHeight = (safeBottom - safeTop).clamp(180.0, 380.0);
    final cardHeight = _cardHeight.clamp(0.0, maxCardHeight);
    final rect = _targetRect;
    double cardLeft;
    double cardTop;
    bool tailOnTop;
    if (rect == null) {
      cardLeft = (size.width - cardWidth) / 2;
      cardTop = ((size.height - cardHeight) / 2).clamp(
        safeTop,
        safeBottom - cardHeight,
      );
      tailOnTop = false;
    } else {
      cardLeft = (rect.center.dx - cardWidth / 2).clamp(
        16.0,
        size.width - cardWidth - 16,
      );
      final below = rect.bottom + 18;
      final above = rect.top - cardHeight - 18;
      if (below + cardHeight <= safeBottom) {
        cardTop = below;
        tailOnTop = true;
      } else {
        cardTop = above.clamp(safeTop, safeBottom - cardHeight);
        tailOnTop = false;
      }
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        // Penggelap + cutout; menyerap sentuhan agar UI bawah tidak berubah.
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {},
            child: CustomPaint(
              painter: _SpotlightPainter(targetRect: rect),
              size: size,
            ),
          ),
        ),
        Positioned(
          left: cardLeft,
          top: cardTop,
          width: cardWidth,
          child: _TooltipCard(
            key: _cardKey,
            maxHeight: maxCardHeight,
            step: _step,
            index: _index,
            total: widget.steps.length,
            isLast: _isLast,
            skipLabel: widget.skipLabel,
            nextLabel: widget.nextLabel,
            startLabel: widget.startLabel,
            tailOnTop: rect != null && tailOnTop,
            tailOnBottom: rect != null && !tailOnTop,
            tailX: rect == null
                ? cardWidth / 2
                : (rect.center.dx - cardLeft).clamp(28.0, cardWidth - 28),
            onSkip: widget.onSkipped,
            onNext: _next,
          ),
        ),
      ],
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  final Rect? targetRect;

  const _SpotlightPainter({required this.targetRect});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Colors.black.withValues(alpha: 0.72),
    );
    final rect = targetRect;
    if (rect != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect.inflate(8), const Radius.circular(20)),
        Paint()..blendMode = BlendMode.clear,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SpotlightPainter old) => old.targetRect != targetRect;
}

class _TooltipCard extends StatelessWidget {
  final SpotlightStep step;
  final int index;
  final int total;
  final bool isLast;
  final String skipLabel;
  final String nextLabel;
  final String startLabel;
  final bool tailOnTop;
  final bool tailOnBottom;
  final double tailX;
  final VoidCallback onSkip;
  final VoidCallback onNext;
  final double maxHeight;

  const _TooltipCard({
    super.key,
    required this.maxHeight,
    required this.step,
    required this.index,
    required this.total,
    required this.isLast,
    required this.skipLabel,
    required this.nextLabel,
    required this.startLabel,
    required this.tailOnTop,
    required this.tailOnBottom,
    required this.tailX,
    required this.onSkip,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _TailPainter(
        tailOnTop: tailOnTop,
        tailOnBottom: tailOnBottom,
        tailX: tailX,
      ),
      child: Container(
        constraints: BoxConstraints(maxHeight: maxHeight),
        margin: EdgeInsets.only(
          top: tailOnTop ? 10 : 0,
          bottom: tailOnBottom ? 10 : 0,
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${index + 1} dari $total',
              style: const TextStyle(
                color: Color(0xFF5B6B76),
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              step.title,
              style: const TextStyle(
                color: Colors.black,
                fontSize: 24,
                fontWeight: FontWeight.w800,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: SingleChildScrollView(
                child: Text(
                  step.description,
                  style: const TextStyle(
                    color: Color(0xFF263238),
                    fontSize: 18,
                    height: 1.35,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: onSkip,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.black,
                    minimumSize: const Size(72, 48),
                    textStyle: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: Text(skipLabel),
                ),
                FilledButton(
                  onPressed: onNext,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(112, 48),
                    shape: const StadiumBorder(),
                    textStyle: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  child: Text(isLast ? startLabel : nextLabel),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Ekor panah kecil kartu yang menyentuh arah target.
class _TailPainter extends CustomPainter {
  final bool tailOnTop;
  final bool tailOnBottom;
  final double tailX;

  const _TailPainter({
    required this.tailOnTop,
    required this.tailOnBottom,
    required this.tailX,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (!tailOnTop && !tailOnBottom) return;
    final paint = Paint()..color = Colors.white;
    final path = Path();
    if (tailOnTop) {
      path
        ..moveTo(tailX - 11, 11)
        ..lineTo(tailX, 0)
        ..lineTo(tailX + 11, 11)
        ..close();
    } else {
      path
        ..moveTo(tailX - 11, size.height - 11)
        ..lineTo(tailX, size.height)
        ..lineTo(tailX + 11, size.height - 11)
        ..close();
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_TailPainter old) =>
      old.tailOnTop != tailOnTop ||
      old.tailOnBottom != tailOnBottom ||
      old.tailX != tailX;
}
