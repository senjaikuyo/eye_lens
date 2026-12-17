import 'package:flutter/material.dart';

import 'package:eye_lens/config/app_colors.dart';
import 'package:eye_lens/config/app_strings.dart';
import 'package:eye_lens/ui/history/history_filter.dart';
import 'package:eye_lens/ui/history/widgets/history_filter_choice_chip.dart';

/// Lembar bawah untuk memilih kombinasi filter sumber, waktu, dan sinkronisasi.
class HistoryFilterSheet extends StatefulWidget {
  final HistoryFilter initialFilter;
  final AppStrings strings;
  final bool isDark;
  final bool isHighContrast;
  final ValueChanged<HistoryFilter> onApply;
  final VoidCallback onClose;

  const HistoryFilterSheet({
    super.key,
    required this.initialFilter,
    required this.strings,
    required this.isDark,
    required this.isHighContrast,
    required this.onApply,
    required this.onClose,
  });

  static Future<HistoryFilter?> show(
    BuildContext context, {
    required HistoryFilter initialFilter,
    required AppStrings strings,
    required bool isDark,
    required bool isHighContrast,
  }) {
    return showModalBottomSheet<HistoryFilter>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        final mediaQuery = MediaQuery.of(sheetContext);
        return Padding(
          padding: EdgeInsets.only(bottom: mediaQuery.viewInsets.bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: mediaQuery.size.height * 0.9,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: SafeArea(
                top: false,
                child: HistoryFilterSheet(
                  initialFilter: initialFilter,
                  strings: strings,
                  isDark: isDark,
                  isHighContrast: isHighContrast,
                  onApply: (filter) => Navigator.of(sheetContext).pop(filter),
                  onClose: () => Navigator.of(sheetContext).pop(),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  State<HistoryFilterSheet> createState() => _HistoryFilterSheetState();
}

class _HistoryFilterSheetState extends State<HistoryFilterSheet> {
  late HistoryFilter _draft;

  @override
  void initState() {
    super.initState();
    _draft = widget.initialFilter;
  }

  Color get _foreground => widget.isDark ? Colors.white : AppColors.black;
  Color get _border => widget.isHighContrast
      ? _foreground
      : (widget.isDark ? const Color(0xFF3A3A3A) : const Color(0xFFD0D7DE));

  Widget _choice(String label, bool selected, VoidCallback onTap) {
    return HistoryFilterChoiceChip(
      label: label,
      selected: selected,
      isDark: widget.isDark,
      isHighContrast: widget.isHighContrast,
      borderColor: _border,
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  s.filterTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _foreground,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                tooltip: s.close,
                onPressed: widget.onClose,
                icon: Icon(Icons.close_rounded, color: _foreground, size: 26),
              ),
            ],
          ),
          const SizedBox(height: 4),
          HistoryFilterSection(
            title: s.filterSource,
            foreground: _foreground,
            options: [
              _choice(
                s.filterAllSources,
                _draft.source == HistorySourceFilter.all,
                () => _setSource(HistorySourceFilter.all),
              ),
              _choice(
                s.filterSourceCamera,
                _draft.source == HistorySourceFilter.camera,
                () => _setSource(HistorySourceFilter.camera),
              ),
              _choice(
                s.filterSourceGallery,
                _draft.source == HistorySourceFilter.gallery,
                () => _setSource(HistorySourceFilter.gallery),
              ),
            ],
          ),
          const SizedBox(height: 20),
          HistoryFilterSection(
            title: s.filterDate,
            foreground: _foreground,
            options: [
              _choice(
                s.filterAllDates,
                _draft.date == HistoryDateFilter.all,
                () => _setDate(HistoryDateFilter.all),
              ),
              _choice(
                s.filterToday,
                _draft.date == HistoryDateFilter.today,
                () => _setDate(HistoryDateFilter.today),
              ),
              _choice(
                s.filterLast7Days,
                _draft.date == HistoryDateFilter.last7Days,
                () => _setDate(HistoryDateFilter.last7Days),
              ),
              _choice(
                s.filterLast30Days,
                _draft.date == HistoryDateFilter.last30Days,
                () => _setDate(HistoryDateFilter.last30Days),
              ),
            ],
          ),
          const SizedBox(height: 20),
          HistoryFilterSection(
            title: s.filterSyncStatus,
            foreground: _foreground,
            options: [
              _choice(
                s.filterAllSyncStatuses,
                _draft.sync == HistorySyncFilter.all,
                () => _setSync(HistorySyncFilter.all),
              ),
              _choice(
                s.synced,
                _draft.sync == HistorySyncFilter.synced,
                () => _setSync(HistorySyncFilter.synced),
              ),
              _choice(
                s.notSynced,
                _draft.sync == HistorySyncFilter.notSynced,
                () => _setSync(HistorySyncFilter.notSynced),
              ),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => widget.onApply(_draft),
              style: FilledButton.styleFrom(
                backgroundColor: widget.isDark ? Colors.white : AppColors.black,
                foregroundColor: widget.isDark ? Colors.black : Colors.white,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(s.filterApply),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _draft.isActive
                  ? () => setState(() => _draft = const HistoryFilter())
                  : null,
              icon: const Icon(Icons.filter_alt_off_rounded, size: 20),
              label: Text(s.filterReset),
              style: OutlinedButton.styleFrom(
                foregroundColor: _foreground,
                minimumSize: const Size.fromHeight(48),
                side: BorderSide(color: _border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _setSource(HistorySourceFilter value) {
    setState(() => _draft = _draft.copyWith(source: value));
  }

  void _setDate(HistoryDateFilter value) {
    setState(() => _draft = _draft.copyWith(date: value));
  }

  void _setSync(HistorySyncFilter value) {
    setState(() => _draft = _draft.copyWith(sync: value));
  }
}
