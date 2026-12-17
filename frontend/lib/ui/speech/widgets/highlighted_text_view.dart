import 'package:flutter/material.dart';

import 'package:eye_lens/models/text_formatter_models.dart';
import 'package:eye_lens/ui/speech/widgets/highlighted_paragraph_item.dart';

/// Komponen visualisasi teks bacaan yang otomatis menyorot kata/paragraf aktif
/// dan melakukan auto-scroll halus mengikuti posisi bacaan yang sedang aktif.
class HighlightedTextView extends StatefulWidget {
  final String text;
  final FormattedTextResult? formattedResult;
  final int currentCharIndex;
  final double fontSize;
  final bool cursorColorEnabled;
  final Color highlightColor;
  final bool isDark;
  final bool isHighContrast;
  final double progress;
  final ValueChanged<double> onProgressChanged;
  final ValueChanged<int>? onCharIndexChanged;
  final ValueChanged<int>? onWordTap;

  const HighlightedTextView({
    super.key,
    required this.text,
    this.formattedResult,
    this.currentCharIndex = 0,
    required this.fontSize,
    required this.cursorColorEnabled,
    required this.highlightColor,
    required this.isDark,
    required this.isHighContrast,
    required this.progress,
    required this.onProgressChanged,
    this.onCharIndexChanged,
    this.onWordTap,
  });

  @override
  State<HighlightedTextView> createState() => _HighlightedTextViewState();
}

class _HighlightedTextViewState extends State<HighlightedTextView> {
  List<GlobalKey> _paragraphKeys = [];
  int _lastActiveParagraphIndex = -1;
  List<String> _fallbackLines = [];
  List<GlobalKey> _fallbackLineKeys = [];
  int _lastActiveLineIndex = -1;

  @override
  void initState() {
    super.initState();
    _initStructure();
  }

  @override
  void didUpdateWidget(covariant HighlightedTextView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text ||
        oldWidget.formattedResult != widget.formattedResult) {
      _initStructure();
    }
    _handleAutoScroll();
  }

  void _initStructure() {
    final result = widget.formattedResult;
    if (result != null && result.paragraphs.isNotEmpty) {
      _paragraphKeys = List.generate(result.paragraphs.length, (_) => GlobalKey());
      _lastActiveParagraphIndex = -1;
    } else {
      _processFallbackLines();
    }
  }

  void _processFallbackLines() {
    final raw = widget.text.trim();
    final parts = raw.contains('\n')
        ? raw.split('\n')
        : raw.split(RegExp(r'(?<=[.!?])\s+'));
    _fallbackLines = parts.map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    if (_fallbackLines.isEmpty) {
      _fallbackLines = [raw.isNotEmpty ? raw : 'yesterday\ntoday\ntomorrow'];
    }
    _fallbackLineKeys = List.generate(_fallbackLines.length, (_) => GlobalKey());
    _lastActiveLineIndex = -1;
  }

  void _handleAutoScroll() {
    final result = widget.formattedResult;
    if (result != null && result.paragraphs.isNotEmpty) {
      final activeParaIndex = _findActiveParagraphIndex(result);
      if (activeParaIndex != -1 && activeParaIndex != _lastActiveParagraphIndex) {
        _lastActiveParagraphIndex = activeParaIndex;
        _scrollToKey(_paragraphKeys, activeParaIndex);
      }
    } else if (_fallbackLines.isNotEmpty) {
      final activeIndex = (widget.progress * _fallbackLines.length)
          .clamp(0, _fallbackLines.length - 1)
          .toInt();
      if (activeIndex != _lastActiveLineIndex) {
        _lastActiveLineIndex = activeIndex;
        _scrollToKey(_fallbackLineKeys, activeIndex);
      }
    }
  }

  int _findActiveParagraphIndex(FormattedTextResult result) {
    final charIndex = widget.currentCharIndex;
    if (charIndex >= result.fullText.length && result.paragraphs.isNotEmpty) {
      return result.paragraphs.length - 1;
    }
    if (charIndex >= 0) {
      for (int i = 0; i < result.paragraphs.length; i++) {
        final p = result.paragraphs[i];
        if (charIndex >= p.startIndex && charIndex <= p.endIndex) return i;
      }
    }
    final fullLen = result.fullText.length;
    if (fullLen > 0) {
      final estimatedIndex = (widget.progress * fullLen).round();
      for (int i = 0; i < result.paragraphs.length; i++) {
        final p = result.paragraphs[i];
        if (estimatedIndex >= p.startIndex && estimatedIndex <= p.endIndex) return i;
      }
    }
    return 0;
  }

  void _scrollToKey(List<GlobalKey> keys, int index) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || index < 0 || index >= keys.length) return;
      final keyContext = keys[index].currentContext;
      if (keyContext != null) {
        Scrollable.ensureVisible(
          keyContext,
          alignment: 0.35,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final result = widget.formattedResult;
    if (result != null && result.paragraphs.isNotEmpty) {
      return _buildFormattedParagraphsView(result);
    }
    return _buildFallbackLinesView();
  }

  Widget _buildFormattedParagraphsView(FormattedTextResult result) {
    final activeParaIndex = _findActiveParagraphIndex(result);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (int pIdx = 0; pIdx < result.paragraphs.length; pIdx++) ...[
          HighlightedParagraphItem(
            itemKey: _paragraphKeys[pIdx],
            paragraph: result.paragraphs[pIdx],
            isActiveParagraph: pIdx == activeParaIndex,
            currentCharIndex: widget.currentCharIndex,
            totalChars: result.fullText.length,
            fontSize: widget.fontSize,
            cursorColorEnabled: widget.cursorColorEnabled,
            highlightColor: widget.highlightColor,
            isDark: widget.isDark,
            isHighContrast: widget.isHighContrast,
            onProgressChanged: widget.onProgressChanged,
            onCharIndexChanged: widget.onCharIndexChanged,
            onWordTap: widget.onWordTap,
          ),
          const SizedBox(height: 18),
        ],
        const SizedBox(height: 160),
      ],
    );
  }

  Widget _buildFallbackLinesView() {
    final activeIndex = _fallbackLines.isNotEmpty
        ? (widget.progress * _fallbackLines.length)
            .clamp(0, _fallbackLines.length - 1)
            .toInt()
        : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...List.generate(_fallbackLines.length, (index) {
          final line = _fallbackLines[index];
          return HighlightedFallbackLineItem(
            itemKey: _fallbackLineKeys[index],
            line: line,
            isActive: index == activeIndex,
            fontSize: widget.fontSize,
            cursorColorEnabled: widget.cursorColorEnabled,
            highlightColor: widget.highlightColor,
            isDark: widget.isDark,
            isHighContrast: widget.isHighContrast,
            onTap: () {
              if (widget.onWordTap != null) {
                final lineOffset = widget.text.indexOf(line);
                widget.onWordTap!(lineOffset >= 0 ? lineOffset : 0);
              } else {
                widget.onProgressChanged(index / _fallbackLines.length);
              }
              _scrollToKey(_fallbackLineKeys, index);
            },
          );
        }),
        const SizedBox(height: 160),
      ],
    );
  }
}
