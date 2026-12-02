import '../utils/formatters.dart';
import 'package:flutter/material.dart';

import '../models/customer.dart';
import '../theme/app_theme.dart';

/// Excel-style list of archived (completed) accounts: sortable columns,
/// zebra rows, hover highlight, and row tap-to-open - mirroring the
/// All Customers table. Status, Remarks, Due Date, Days Left, Paid and
/// Balance columns are intentionally omitted, and an Actions column holds
/// the restore and delete shortcuts.
class ArchiveTable extends StatelessWidget {
  final List<Customer> customers;
  final int? sortColumnIndex;
  final bool sortAscending;
  final DataColumnSortCallback onSort;
  final ValueChanged<Customer> onRowTap;
  final void Function(Customer customer) onRestore;
  final void Function(Customer customer) onDelete;
  final bool canEdit;

  const ArchiveTable({
    super.key,
    required this.customers,
    required this.sortColumnIndex,
    required this.sortAscending,
    required this.onSort,
    required this.onRowTap,
    required this.onRestore,
    required this.onDelete,
    this.canEdit = false,
  });

  @override
  Widget build(BuildContext context) {
    return DataTable(
      columnSpacing: 14,
      horizontalMargin: 12,
      sortColumnIndex: sortColumnIndex,
      sortAscending: sortAscending,
      showCheckboxColumn: false,
      columns: [
        DataColumn(label: const Text('DATE ADDED'), onSort: onSort),
        const DataColumn(label: Text('CUSTOMER')),
        const DataColumn(label: Text('ADDRESS')),
        const DataColumn(label: Text('CONTACT')),
        const DataColumn(label: Text('PACKAGE')),
        DataColumn(label: const Text('COST'), numeric: true, onSort: onSort),
        const DataColumn(label: Text('ACTIONS')),
      ],
      rows: [
        for (var index = 0; index < customers.length; index++)
          _buildRow(context, customers[index], index),
      ],
    );
  }

  DataRow _buildRow(BuildContext context, Customer c, int index) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);
    final zebra = palette.surfaceAlt.withValues(alpha: 0.42);

    return DataRow(
      color: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.hovered)) {
          return scheme.primary.withValues(alpha: 0.055);
        }
        return index.isEven ? null : zebra;
      }),
      onSelectChanged: (_) => onRowTap(c),
      cells: [
        DataCell(Text(
          _formatDate(c.dateAdded),
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 12,
            color: palette.muted,
          ),
        )),
        DataCell(
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                c.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 12.5,
                ),
              ),
              Text(
                c.id,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: palette.muted,
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ),
        DataCell(_constrainedText(context, c.address)),
        DataCell(Text(
          c.contactNumber,
          style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
        )),
        DataCell(_constrainedText(context, c.package)),
        DataCell(Text(
          formatPeso(c.totalPackageCost),
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        )),
        DataCell(
          canEdit
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Restore to active accounts',
                      icon: Icon(
                        Icons.restore_rounded,
                        size: 18,
                        color: palette.success,
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onRestore(c),
                    ),
                    IconButton(
                      tooltip: 'Delete permanently',
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: palette.danger,
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onDelete(c),
                    ),
                  ],
                )
              : const Text(
                  '—',
                  style: TextStyle(fontSize: 12),
                ),
        ),
      ],
    );
  }

  Widget _constrainedText(
    BuildContext context,
    String value, {
    String fallback = '',
  }) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 150),
      child: Text(
        value.isEmpty ? fallback : value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 12,
          color: palette.muted,
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }
}
