import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The clear space kept between two columns of a [RecordTable].
const double columnGap = 8;

/// A single column of a [RecordTable].
class RecordColumn {
  /// The header label.
  final String title;

  /// How much of the leftover width this column receives. A column with a
  /// `flex` of 0 uses [width] instead.
  final int flex;

  /// The fixed width of the column, used when [flex] is 0.
  final double width;

  /// Whether the values line up on the right edge.
  final bool numeric;

  /// Whether tapping the header sorts by this column.
  final bool sortable;

  /// Extra clear space kept before this column, on top of [columnGap].
  final double gapBefore;

  const RecordColumn(
    this.title, {
    this.flex = 0,
    this.width = 0,
    this.numeric = false,
    this.sortable = false,
    this.gapBefore = 0,
  });
}

/// A compact, self-sizing table used by the Dashboard, the All Customers
/// page and the Completed / Archive page.
///
/// Every column is laid out with [Expanded], so the table always fills the
/// width of the card it sits in - there is no side scrolling and no empty
/// space on either side. On very narrow screens the table keeps a minimum
/// width and scrolls horizontally so the data stays readable.
///
/// The table needs a bounded height: the column header stays pinned at the
/// top while the rows scroll under it.
class RecordTable extends StatefulWidget {
  final List<RecordColumn> columns;
  final List<List<Widget>> rows;
  final int? sortColumnIndex;
  final bool sortAscending;
  final void Function(int columnIndex, bool ascending)? onSort;
  final void Function(int rowIndex)? onRowTap;

  /// The narrowest the table may become before it starts scrolling.
  final double minWidth;

  const RecordTable({
    super.key,
    required this.columns,
    required this.rows,
    this.sortColumnIndex,
    this.sortAscending = true,
    this.onSort,
    this.onRowTap,
    this.minWidth = 880,
  });

  @override
  State<RecordTable> createState() => _RecordTableState();
}

class _RecordTableState extends State<RecordTable> {
  int? _hoveredRow;

  /// How much the client's text-size setting enlarges fixed pixel sizes,
  /// so columns and minimum widths grow with the text instead of clipping.
  double _scale(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(10) / 10;

  @override
  Widget build(BuildContext context) {
    final scale = _scale(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final available = constraints.maxWidth;
        if (available.isFinite && available < widget.minWidth * scale) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: widget.minWidth * scale,
              child: _buildTable(context),
            ),
          );
        }
        return _buildTable(context);
      },
    );
  }

  Widget _buildTable(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(context),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (
                  var rowIndex = 0;
                  rowIndex < widget.rows.length;
                  rowIndex++
                )
                  _buildRow(context, rowIndex),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context) {
    final palette = AppPalette.of(context);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 9, 14, 8),
      decoration: BoxDecoration(
        color: palette.surfaceAlt.withValues(alpha: 0.55),
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: Row(
        children: [
          for (var index = 0; index < widget.columns.length; index++) ...[
            if (index > 0)
              SizedBox(width: columnGap + widget.columns[index].gapBefore),
            _buildHeaderCell(context, index),
          ],
        ],
      ),
    );
  }

  Widget _buildHeaderCell(BuildContext context, int index) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final column = widget.columns[index];
    final sorted = widget.sortColumnIndex == index;
    final label = Text(
      column.title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.labelSmall?.copyWith(
        color: palette.muted,
        fontSize: 9.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
      ),
    );

    Widget content = Row(
      mainAxisAlignment: column.numeric
          ? MainAxisAlignment.end
          : MainAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: label),
        if (sorted) ...[
          const SizedBox(width: 3),
          Icon(
            widget.sortAscending
                ? Icons.arrow_upward_rounded
                : Icons.arrow_downward_rounded,
            size: 11,
            color: theme.colorScheme.primary,
          ),
        ],
      ],
    );

    if (column.numeric) {
      content = Align(alignment: Alignment.centerRight, child: content);
    }

    if (column.sortable && widget.onSort != null) {
      content = InkWell(
        onTap: () => widget.onSort!(
          index,
          widget.sortColumnIndex == index && !widget.sortAscending,
        ),
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: content,
        ),
      );
    }

    return column.flex > 0
        ? Expanded(flex: column.flex, child: content)
        : SizedBox(width: column.width * _scale(context), child: content);
  }

  Widget _buildRow(BuildContext context, int rowIndex) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);
    final hovered = _hoveredRow == rowIndex;
    final zebra = palette.surfaceAlt.withValues(alpha: 0.42);

    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredRow = rowIndex),
      onExit: (_) {
        if (_hoveredRow == rowIndex) setState(() => _hoveredRow = null);
      },
      child: GestureDetector(
        onTap: widget.onRowTap == null
            ? null
            : () => widget.onRowTap!(rowIndex),
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: hovered
                ? scheme.primary.withValues(alpha: 0.055)
                : (rowIndex.isEven ? null : zebra),
            border: Border(bottom: BorderSide(color: palette.border)),
          ),
          child: Row(
            children: [
              for (var index = 0; index < widget.columns.length; index++) ...[
                if (index > 0)
                  SizedBox(width: columnGap + widget.columns[index].gapBefore),
                _buildCell(
                  context,
                  widget.columns[index],
                  widget.rows[rowIndex][index],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCell(BuildContext context, RecordColumn column, Widget child) {
    if (column.numeric) {
      return Expanded(
        flex: column.flex > 0 ? column.flex : 0,
        child: column.flex > 0
            ? Align(alignment: Alignment.centerRight, child: child)
            : SizedBox(
                width: column.width * _scale(context),
                child: Align(alignment: Alignment.centerRight, child: child),
              ),
      );
    }
    return column.flex > 0
        ? Expanded(flex: column.flex, child: child)
        : SizedBox(width: column.width * _scale(context), child: child);
  }
}
