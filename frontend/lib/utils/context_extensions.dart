import 'package:flutter/material.dart';

/// Extension pada [BuildContext] untuk memangkas boilerplate UI berulang
/// seperti `Theme.of(context)`, `MediaQuery.of(context)`, dan `Navigator.of(context)`.
///
/// Dipakai oleh seluruh file layar dan widget di `lib/ui/`.
extension ContextExtensions on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colorScheme => theme.colorScheme;
  TextTheme get textTheme => theme.textTheme;
  bool get isDarkMode => theme.brightness == Brightness.dark;

  MediaQueryData get mediaQuery => MediaQuery.of(this);
  Size get screenSize => mediaQuery.size;
  EdgeInsets get viewPadding => mediaQuery.viewPadding;
  EdgeInsets get viewInsets => mediaQuery.viewInsets;

  NavigatorState get navigator => Navigator.of(this);
  ScaffoldMessengerState get messenger => ScaffoldMessenger.of(this);

  void showSnack(
    String message, {
    Color? backgroundColor,
    Duration duration = const Duration(seconds: 3),
  }) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: TextStyle(
              color: backgroundColor != null
                  ? Colors.white
                  : colorScheme.onInverseSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
          backgroundColor: backgroundColor,
          duration: duration,
        ),
      );
  }
}
