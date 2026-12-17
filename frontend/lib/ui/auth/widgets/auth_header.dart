import 'package:flutter/material.dart';

import 'package:eye_lens/services/auth/auth_service.dart';
import 'package:eye_lens/utils/context_extensions.dart';

/// Header logo + tombol konfigurasi alamat server kustom untuk layar auth.
/// Dipakai oleh: [LoginScreen], [RegisterScreen].
class AuthHeader extends StatelessWidget {
  final bool isDark;
  final bool showServerConfig;

  const AuthHeader({
    super.key,
    required this.isDark,
    this.showServerConfig = false,
  });

  Future<void> _showServerConfigDialog(BuildContext context) async {
    final currentUrl = await AuthService.getBaseUrl();
    if (!context.mounted) return;
    final controller = TextEditingController(text: currentUrl);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: ctx.isDarkMode
            ? const Color(0xFF1E1E1E)
            : Colors.white,
        title: const Text('Atur Alamat Server'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Masukkan alamat IP/domain backend Laravel (contoh: http://192.168.1.10:8000/api)',
              style: TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Server URL',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => ctx.navigator.pop(),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              final input = controller.text.trim();
              if (input.isEmpty) return;
              await AuthService.setBaseUrl(input);
              if (ctx.mounted) ctx.navigator.pop();
              if (context.mounted) {
                context.showSnack(
                  'Server diarahkan ke: ${AuthService.baseUrl}',
                );
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (showServerConfig)
          Align(
            alignment: Alignment.topRight,
            child: IconButton(
              icon: const Icon(Icons.settings_ethernet, size: 22),
              tooltip: 'Konfigurasi Server',
              onPressed: () => _showServerConfigDialog(context),
            ),
          )
        else
          const SizedBox(height: 30),
        const SizedBox(height: 20),
        Center(
          child: Image.asset(
            'assets/images/logo.png',
            width: 140,
            color: isDark ? Colors.white : null,
            fit: BoxFit.contain,
          ),
        ),
      ],
    );
  }
}
