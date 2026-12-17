import 'package:flutter/material.dart';

import 'package:eye_lens/app/theme/app_colors.dart';
import 'package:eye_lens/core/constants/app_strings.dart';
import 'package:eye_lens/features/history/logic/history_filter.dart';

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

  @override
  Widget build(BuildContext context) {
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
                  widget.strings.filterTitle,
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
                tooltip: widget.strings.close,
                onPressed: widget.onClose,
                icon: Icon(Icons.close_rounded, color: _foreground, size: 26),
              ),
            ],
          ),
          const SizedBox(height: 4),
          _buildSection(
            title: widget.strings.filterSource,
            options: [
              _buildChoice(
                label: widget.strings.filterAllSources,
                selected: _draft.source == HistorySourceFilter.all,
                onTap: () => _setSource(HistorySourceFilter.all),
              ),
              _buildChoice(
                label: widget.strings.filterSourceCamera,
                selected: _draft.source == HistorySourceFilter.camera,
                onTap: () => _setSource(HistorySourceFilter.camera),
              ),
              _buildChoice(
                label: widget.strings.filterSourceGallery,
                selected: _draft.source == HistorySourceFilter.gallery,
                onTap: () => _setSource(HistorySourceFilter.gallery),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _buildSection(
            title: widget.strings.filterDate,
            options: [
              _buildChoice(
                label: widget.strings.filterAllDates,
                selected: _draft.date == HistoryDateFilter.all,
                onTap: () => _setDate(HistoryDateFilter.all),
              ),
              _buildChoice(
                label: widget.strings.filterToday,
                selected: _draft.date == HistoryDateFilter.today,
                onTap: () => _setDate(HistoryDateFilter.today),
              ),
              _buildChoice(
                label: widget.strings.filterLast7Days,
                selected: _draft.date == HistoryDateFilter.last7Days,
                onTap: () => _setDate(HistoryDateFilter.last7Days),
              ),
              _buildChoice(
                label: widget.strings.filterLast30Days,
                selected: _draft.date == HistoryDateFilter.last30Days,
                onTap: () => _setDate(HistoryDateFilter.last30Days),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _buildSection(
            title: widget.strings.filterSyncStatus,
            options: [
              _buildChoice(
                label: widget.strings.filterAllSyncStatuses,
                selected: _draft.sync == HistorySyncFilter.all,
                onTap: () => _setSync(HistorySyncFilter.all),
              ),
              _buildChoice(
                label: widget.strings.synced,
                selected: _draft.sync == HistorySyncFilter.synced,
                onTap: () => _setSync(HistorySyncFilter.synced),
              ),
              _buildChoice(
                label: widget.strings.notSynced,
                selected: _draft.sync == HistorySyncFilter.notSynced,
                onTap: () => _setSync(HistorySyncFilter.notSynced),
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
              child: Text(widget.strings.filterApply),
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
              label: Text(widget.strings.filterReset),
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

  Widget _buildSection({required String title, required List<Widget> options}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: TextStyle(
              color: _foreground,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 10, children: options),
      ],
    );
  }

  Widget _buildChoice({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final selectedBackground = widget.isDark ? Colors.white : AppColors.black;
    final selectedForeground = widget.isDark ? Colors.black : Colors.white;
    final unselectedBackground = widget.isDark
        ? const Color(0xFF252525)
        : const Color(0xFFF4F6F9);
    final unselectedForeground = widget.isDark ? Colors.white : AppColors.black;
    final optionBorder = Border.all(
      color: selected ? selectedBackground : _border,
      width: widget.isHighContrast ? 1.5 : 1,
    );

    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? selectedBackground : unselectedBackground,
              borderRadius: BorderRadius.circular(12),
              border: optionBorder,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  size: 20,
                  color: selected ? selectedForeground : unselectedForeground,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: selected
                          ? selectedForeground
                          : unselectedForeground,
                      fontSize: 16,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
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
