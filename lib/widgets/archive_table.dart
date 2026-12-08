import '../utils/formatters.dart';
import 'package:flutter/material.dart';

import '../models/customer.dart';
import '../theme/app_theme.dart';
import 'record_table.dart';

/// Excel-style list of archived (completed) accounts: sortable columns,
/// zebra rows, hover highlight, and row tap-to-open - mirroring the
/// All Customers table. Status, Remarks, Due Date, Days Left, Paid and
/// Balance columns are intentionally omitted, and an Actions column holds
/// the restore and delete shortcuts.
///
/// Like the customer table it fills the whole card width, so both lists
/// look and measure the same.
class ArchiveTable extends StatelessWidget {
  final List<Customer> customers;
  final int? sortColumnIndex;
  final bool sortAscending;
  final void Function(int columnIndex, bool ascending) onSort;
  final ValueChanged<Customer> onRowTap;
  final void Function(Customer customer) onRestore;
  final void Function(Customer customer) onDelete;
  final bool canEdit;

  static const List<RecordColumn> _columns = [
    RecordColumn('DATE ADDED', width: 72, sortable: true),
    RecordColumn('CUSTOMER', flex: 14),
    RecordColumn('ADDRESS', flex: 10),
    RecordColumn('CONTACT', width: 88),
    RecordColumn('PACKAGE', flex: 10),
    RecordColumn('COST', width: 80, numeric: true, sortable: true),
    RecordColumn('ACTIONS', flex: 6),
  ];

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
    return RecordTable(
      columns: _columns,
      sortColumnIndex: sortColumnIndex,
      sortAscending: sortAscending,
      onSort: onSort,
      onRowTap: (index) => onRowTap(customers[index]),
      rows: [for (final customer in customers) _buildRow(context, customer)],
    );
  }

  List<Widget> _buildRow(BuildContext context, Customer c) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return [
      Text(
        _formatDate(c.dateAdded),
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 11.5,
          color: palette.muted,
        ),
      ),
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
              fontSize: 11.5,
            ),
          ),
          Text(
            c.id,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: palette.muted,
              fontSize: 9.5,
            ),
          ),
        ],
      ),
      Text(
        c.address,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 11.5,
          color: palette.muted,
        ),
      ),
      Text(
        c.contactNumber,
        style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
      ),
      Text(
        c.package,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 11.5,
          color: palette.muted,
        ),
      ),
      Text(
        formatPeso(c.totalPackageCost),
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      if (canEdit)
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            IconButton(
              tooltip: 'Restore to active accounts',
              icon: Icon(
                Icons.restore_rounded,
                size: 17,
                color: palette.success,
              ),
              visualDensity: VisualDensity.compact,
              onPressed: () => onRestore(c),
            ),
            IconButton(
              tooltip: 'Delete permanently',
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 17,
                color: palette.danger,
              ),
              visualDensity: VisualDensity.compact,
              onPressed: () => onDelete(c),
            ),
          ],
        )
      else
        Text(
          '—',
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 11.5,
            color: palette.muted,
          ),
        ),
    ];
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
