import 'package:flutter/material.dart';

import 'package:eye_lens/app/theme/app_colors.dart';
import 'package:eye_lens/core/constants/app_strings.dart';
import 'package:eye_lens/features/speech/logic/feedback_service.dart';

class FeedbackDialog extends StatefulWidget {
  final AppStrings strings;
  final bool isDark;
  final FeedbackService? service;

  const FeedbackDialog({
    super.key,
    required this.strings,
    required this.isDark,
    this.service,
  });

  static Future<void> show(
    BuildContext context, {
    required AppStrings strings,
    required bool isDark,
    FeedbackService? service,
  }) {
    return showDialog(
      context: context,
      builder: (context) =>
          FeedbackDialog(strings: strings, isDark: isDark, service: service),
    );
  }

  @override
  State<FeedbackDialog> createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends State<FeedbackDialog> {
  late final TextEditingController _textController;
  late final FeedbackService _service;

  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController();
    _service = widget.service ?? FeedbackService();
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    final text = _textController.text.trim();
    if (text.isEmpty) {
      setState(() {
        _errorMessage = widget.strings.feedbackEmpty;
      });
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      await _service.submit(text);
      if (!mounted) return;
      // Sukses hanya setelah backend mengonfirmasi penyimpanan.
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            widget.strings.feedbackSent,
            style: const TextStyle(fontSize: 18),
          ),
          backgroundColor: AppColors.black,
          duration: const Duration(seconds: 2),
        ),
      );
    } on FeedbackException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = _messageFor(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = widget.strings.feedbackFailed;
      });
    }
  }

  String _messageFor(FeedbackException exception) {
    switch (exception.failure) {
      case FeedbackFailure.empty:
        return widget.strings.feedbackEmpty;
      case FeedbackFailure.unauthorized:
        return widget.strings.feedbackSessionExpired;
      case FeedbackFailure.offline:
        return widget.strings.feedbackOffline;
      case FeedbackFailure.timeout:
        return widget.strings.feedbackTimeout;
      case FeedbackFailure.validation:
        return exception.serverMessage ?? widget.strings.feedbackFailed;
      case FeedbackFailure.server:
        return widget.strings.feedbackFailed;
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final isDark = widget.isDark;

    return AlertDialog(
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      titlePadding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      title: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.sms_outlined,
            size: 40,
            color: isDark ? Colors.white : AppColors.black,
          ),
          const SizedBox(height: 12),
          Text(
            strings.feedbackTitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isDark ? Colors.white : AppColors.black,
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            strings.feedbackDescription,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isDark ? const Color(0xFFAAAAAA) : const Color(0xFF666666),
              fontSize: 15,
            ),
          ),
        ],
      ),
      contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                TextField(
                  controller: _textController,
                  maxLines: 4,
                  maxLength: 5000,
                  enabled: !_isSubmitting,
                  cursorColor: isDark ? Colors.white : Colors.black,
                  style: TextStyle(
                    color: isDark ? Colors.white : AppColors.black,
                    fontSize: 18,
                  ),
                  decoration: InputDecoration(
                    hintText: strings.feedbackHint,
                    hintStyle: TextStyle(
                      color: isDark
                          ? const Color(0xFF777777)
                          : const Color(0xFFAAAAAA),
                      fontSize: 18,
                    ),
                    counterText: '',
                    contentPadding: const EdgeInsets.fromLTRB(14, 12, 14, 32),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: isDark
                            ? const Color(0xFF555555)
                            : const Color(0xFFCCCCCC),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: isDark
                            ? const Color(0xFF555555)
                            : const Color(0xFFCCCCCC),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 14,
                  bottom: 12,
                  child: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _textController,
                    builder: (context, value, _) => Text(
                      '${value.text.length}/5000',
                      style: TextStyle(
                        color: isDark
                            ? const Color(0xFF777777)
                            : const Color(0xFF999999),
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (_errorMessage != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorMessage!,
                style: const TextStyle(
                  color: Color(0xFFD8224E),
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: isDark
                ? const Color(0xFFAAAAAA)
                : const Color(0xFF444444),
            side: BorderSide(
              color: isDark ? const Color(0xFF555555) : const Color(0xFFCCCCCC),
            ),
            shape: const StadiumBorder(),
            minimumSize: const Size(100, 44),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
          ),
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: Text(
            strings.cancel,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: isDark ? Colors.white : AppColors.black,
            foregroundColor: isDark ? Colors.black : Colors.white,
            shape: const StadiumBorder(),
            minimumSize: const Size(100, 44),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
          ),
          onPressed: _isSubmitting ? null : _submit,
          child: _isSubmitting
              ? SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: isDark ? Colors.black : Colors.white,
                  ),
                )
              : Text(
                  strings.send,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
      ],
    );
  }
}
