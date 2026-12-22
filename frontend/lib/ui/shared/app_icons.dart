import 'package:flutter/material.dart';

/// Shared icon choices for actions whose meaning is the same across the app.
class AppIcons {
  AppIcons._();

  /// Outline trash can used for clearing or removing history items.
  static const IconData clear = Icons.delete_outline_rounded;

  /// Navigate back to the previous screen.
  static const IconData back = Icons.arrow_back_rounded;

  /// Overflow menu for additional actions.
  static const IconData moreOptions = Icons.more_vert_rounded;

  /// Close or dismiss a sheet, notice, or dialog.
  static const IconData close = Icons.close_rounded;

  /// Retry or reload content after an error.
  static const IconData refresh = Icons.refresh_rounded;

  /// Error state or invalid input.
  static const IconData error = Icons.error_outline_rounded;

  /// Download content for offline use.
  static const IconData download = Icons.download_rounded;

  /// Navigate to a nested screen or expand an item.
  static const IconData chevronForward = Icons.chevron_right_rounded;

  /// Gallery source or gallery picker.
  static const IconData gallery = Icons.photo_library_outlined;

  /// Camera source or camera capture.
  static const IconData camera = Icons.photo_camera_outlined;

  /// Confirm or successful completion.
  static const IconData success = Icons.check_rounded;

  /// Expand or open additional details.
  static const IconData expand = Icons.keyboard_arrow_down_rounded;
}
