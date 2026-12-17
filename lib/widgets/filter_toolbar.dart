import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The compact toolbar used by the Dashboard, the All Customers page and
/// the Completed / Archive page: a dense search bar and a filter icon that
/// slides open a small panel with the caller's [panelControls].
///
/// Tapping outside the toolbar - or the icon again - closes the panel.
class FilterToolbar extends StatefulWidget {
  final TextEditingController searchController;
  final String searchHint;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onClearSearch;

  /// Whether any filter is active; marks the icon with a dot.
  final bool filtersActive;

  /// The controls shown inside the expanding panel (dropdowns, date chips,
  /// a clear action, ...).
  final List<Widget> panelControls;

  const FilterToolbar({
    super.key,
    required this.searchController,
    required this.searchHint,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.filtersActive,
    required this.panelControls,
  });

  @override
  State<FilterToolbar> createState() => _FilterToolbarState();
}

class _FilterToolbarState extends State<FilterToolbar> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    // The tap region covers the whole toolbar, so pressing the filter icon
    // again closes the panel instead of reopening it. A tap inside an open
    // dropdown menu is not "outside": the menu is a route of its own, and
    // closing the panel mid-selection would swallow the choice.
    return TapRegion(
      onTapOutside: (_) {
        if (!_open) return;
        if (Navigator.of(context, rootNavigator: true).canPop()) return;
        setState(() => _open = false);
      },
      child: Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: widget.searchController,
                      style: theme.textTheme.bodySmall,
                      decoration: InputDecoration(
                        hintText: widget.searchHint,
                        hintStyle: theme.textTheme.bodySmall?.copyWith(
                          color: palette.muted,
                        ),
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 0,
                        ),
                        suffixIcon: widget.searchController.text.isNotEmpty
                            ? IconButton(
                                tooltip: 'Clear search',
                                icon: const Icon(Icons.close_rounded, size: 16),
                                visualDensity: VisualDensity.compact,
                                onPressed: widget.onClearSearch,
                              )
                            : null,
                      ),
                      onChanged: widget.onSearchChanged,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _buildFilterButton(theme, palette),
                ],
              ),
              if (_open) ...[
                const SizedBox(height: 8),
                _buildPanel(theme, palette),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// How much the client text-size setting enlarges fixed pixel sizes.
  double _scale(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(10) / 10;

  /// The compact filter icon; a dot marks it while filters are active.
  Widget _buildFilterButton(ThemeData theme, AppPalette palette) {
    final scheme = theme.colorScheme;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Material(
          color: _open ? palette.brandSoft : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _open = !_open),
            child: Container(
              height: 34 * _scale(context),
              width: 34 * _scale(context),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _open
                      ? scheme.primary.withValues(alpha: 0.4)
                      : palette.border,
                ),
              ),
              child: Icon(Icons.tune_rounded, size: 17, color: scheme.primary),
            ),
          ),
        ),
        if (widget.filtersActive)
          Positioned(
            top: 2,
            right: 2,
            child: Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: scheme.primary,
                shape: BoxShape.circle,
                border: Border.all(
                  color: theme.colorScheme.surface,
                  width: 1.5,
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// The small expanding panel with the caller's filter controls.
  Widget _buildPanel(ThemeData theme, AppPalette palette) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: widget.panelControls,
      ),
    );
  }
}

/// A compact dropdown for a filter panel.
class FilterDropdown extends StatelessWidget {
  final String value;
  final IconData icon;
  final List<(String, String)> items;
  final ValueChanged<String> onChanged;

  const FilterDropdown({
    super.key,
    required this.value,
    required this.icon,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Container(
      height: 34 * MediaQuery.textScalerOf(context).scale(10) / 10,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: palette.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isDense: true,
          borderRadius: BorderRadius.circular(8),
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
          ),
          items: [
            for (final (itemValue, itemLabel) in items)
              DropdownMenuItem(
                value: itemValue,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 13, color: palette.muted),
                    const SizedBox(width: 5),
                    Text(
                      itemLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
          ],
          onChanged: (selected) {
            if (selected != null) onChanged(selected);
          },
        ),
      ),
    );
  }
}

/// A compact date chip for a filter panel: tap to pick a date, tap the
/// little x to clear it.
class FilterDateChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onClear;

  const FilterDateChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final scheme = theme.colorScheme;

    return Container(
      height: 34 * MediaQuery.textScalerOf(context).scale(10) / 10,
      padding: const EdgeInsets.fromLTRB(8, 2, 2, 2),
      decoration: BoxDecoration(
        color: selected ? palette.brandSoft : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: selected
              ? scheme.primary.withValues(alpha: 0.4)
              : palette.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.event_outlined,
                    size: 13,
                    color: selected ? scheme.primary : palette.muted,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: selected ? scheme.primary : scheme.onSurface,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (selected)
            IconButton(
              tooltip: 'Clear',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close_rounded, size: 14),
              onPressed: onClear,
            ),
        ],
      ),
    );
  }
}
