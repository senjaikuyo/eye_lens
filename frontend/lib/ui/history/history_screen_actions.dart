import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/models/history_model.dart';
import 'package:eye_lens/services/history/riwayat_photo_store.dart';
import 'package:eye_lens/ui/history/history_provider.dart';
import 'package:eye_lens/ui/history/widgets/history_delete_dialog.dart';
import 'package:eye_lens/ui/history/widgets/history_filter_sheet.dart';
import 'package:eye_lens/ui/speech/speech_screen.dart';

/// Aksi interaksi layar riwayat: sinkronisasi, hapus, filter, dummy seeder, dan buka item.
class HistoryScreenActions {
  HistoryScreenActions._();

  static Future<bool> triggerSync(
    BuildContext context, {
    bool showFailure = false,
  }) async {
    if (!context.mounted) return false;
    final success = await context.read<HistoryProvider>().syncToServer();
    if (!success && showFailure && context.mounted) {
      _showSnack(context, AppStrings.of(context, listen: false).syncFailed);
    }
    return success;
  }

  static Future<void> refresh(BuildContext context) async {
    if (!context.mounted) return;
    final provider = context.read<HistoryProvider>();
    await provider.loadRiwayat();
    if (!context.mounted) return;
    await provider.syncToServer();
  }

  static Future<bool> deleteSingle(
    BuildContext context,
    HistoryModel item,
    AppStrings strings,
    bool isDark,
  ) async {
    final confirmed = await HistoryDeleteDialog.showDeleteSingle(
      context,
      strings: strings,
      isDark: isDark,
    );
    if (confirmed != true || !context.mounted) return false;

    final idRiwayat = item.idRiwayat;
    if (idRiwayat == null) {
      _showSnack(context, strings.historyDeleteFailed);
      return false;
    }

    final deleted = await context.read<HistoryProvider>().deleteRiwayat(
      idRiwayat,
    );
    if (!deleted && context.mounted) {
      _showSnack(context, strings.historyDeleteFailed);
    }
    return deleted;
  }

  static Future<void> clearAll(
    BuildContext context,
    AppStrings strings,
    bool isDark,
  ) async {
    final confirmed = await HistoryDeleteDialog.showClearAll(
      context,
      strings: strings,
      isDark: isDark,
    );
    if (confirmed != true || !context.mounted) return;

    final cleared = await context.read<HistoryProvider>().clearAll();
    if (!cleared && context.mounted) {
      _showSnack(context, strings.historyClearFailed);
    }
  }

  static Future<void> seedDummy(
    BuildContext context,
    AppStrings strings,
  ) async {
    final inserted = await context.read<HistoryProvider>().seedDummyRiwayat();
    if (!context.mounted || inserted == 0) return;
    _showSnack(context, strings.seedDummySuccess(inserted));
  }

  static Future<void> openItem(BuildContext context, HistoryModel item) async {
    final bytes = await RiwayatPhotoStore.instance.readBytes(item.fotoPath);
    if (!context.mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SpeechScreen(
          text: item.isiTeks,
          hasImage: bytes != null,
          imageBytes: bytes,
        ),
      ),
    );
  }

  static Future<void> openFilterSheet(
    BuildContext context, {
    required AppStrings strings,
    required bool isDark,
    required bool isHighContrast,
  }) async {
    final provider = context.read<HistoryProvider>();
    final applied = await HistoryFilterSheet.show(
      context,
      initialFilter: provider.filter,
      strings: strings,
      isDark: isDark,
      isHighContrast: isHighContrast,
    );
    if (!context.mounted || applied == null) return;
    provider.applyFilter(applied);
  }

  static void _showSnack(BuildContext context, String message) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }
}
