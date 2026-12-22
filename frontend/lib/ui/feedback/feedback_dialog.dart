import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/services/feedback/feedback_service.dart';
import 'package:eye_lens/ui/feedback/feedback_form_content.dart';
import 'package:eye_lens/utils/context_extensions.dart';

/// Status pengiriman dialog masukan pengguna.
enum FeedbackStatus { idle, submitting, error }

/// Dialog untuk mengirim masukan pengguna ke backend melalui [FeedbackService].
/// Dipakai oleh: [SpeechScreen].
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
      builder: (_) =>
          FeedbackDialog(strings: strings, isDark: isDark, service: service),
    );
  }

  @override
  State<FeedbackDialog> createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends State<FeedbackDialog> {
  late final TextEditingController _textController;
  late final FeedbackService _service;

  FeedbackStatus _status = FeedbackStatus.idle;
  String? _errorMessage;

  bool get _isSubmitting => _status == FeedbackStatus.submitting;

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
        _status = FeedbackStatus.error;
        _errorMessage = widget.strings.feedbackEmpty;
      });
      return;
    }

    final messenger = context.messenger;
    final navigator = context.navigator;
    setState(() {
      _status = FeedbackStatus.submitting;
      _errorMessage = null;
    });

    try {
      await _service.submit(text);
      if (!mounted) return;
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            widget.strings.feedbackSent,
            style: const TextStyle(fontSize: 18, color: Colors.white),
          ),
          backgroundColor: AppColors.black,
          duration: const Duration(seconds: 2),
        ),
      );
    } on FeedbackException catch (e) {
      if (!mounted) return;
      setState(() {
        _status = FeedbackStatus.error;
        _errorMessage = _messageFor(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _status = FeedbackStatus.error;
        _errorMessage = widget.strings.feedbackFailed;
      });
    }
  }

  String _messageFor(FeedbackException e) => switch (e.failure) {
    FeedbackFailure.empty => widget.strings.feedbackEmpty,
    FeedbackFailure.unauthorized => widget.strings.feedbackSessionExpired,
    FeedbackFailure.offline => widget.strings.feedbackOffline,
    FeedbackFailure.timeout => widget.strings.feedbackTimeout,
    FeedbackFailure.validation =>
      e.serverMessage ?? widget.strings.feedbackFailed,
    FeedbackFailure.server => widget.strings.feedbackFailed,
  };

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
            Icons.message_outlined,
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
      content: FeedbackFormContent(
        controller: _textController,
        strings: strings,
        isDark: isDark,
        isSubmitting: _isSubmitting,
        errorMessage: _errorMessage,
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
          onPressed: _isSubmitting ? null : () => context.navigator.pop(),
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
