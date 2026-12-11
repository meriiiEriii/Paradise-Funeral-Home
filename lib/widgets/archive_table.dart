import '../utils/formatters.dart';
import 'package:flutter/material.dart';

import '../models/customer.dart';
import '../theme/app_theme.dart';
import 'record_table.dart';

/// Excel-style list of archived (completed) accounts: sortable columns,
/// zebra rows, hover highlight, and row tap-to-open - mirroring the
/// All Customers table. Status, Remarks, Due Date, Days Left, Paid and
/// Balance columns are intentionally omitted. Restoring and deleting an
/// archived account happens inside the customer profile.
///
/// Like the customer table it fills the whole card width, so both lists
/// look and measure the same.
class ArchiveTable extends StatelessWidget {
  final List<Customer> customers;
  final int? sortColumnIndex;
  final bool sortAscending;
  final void Function(int columnIndex, bool ascending) onSort;
  final ValueChanged<Customer> onRowTap;

  static const List<RecordColumn> _columns = [
    RecordColumn('DATE COMPLETED', flex: 11, sortable: true),
    RecordColumn('DATE ADDED', flex: 11, sortable: true),
    RecordColumn('CUSTOMER', flex: 16),
    RecordColumn('ADDRESS', flex: 13),
    RecordColumn('CONTACT', flex: 11),
    RecordColumn('PACKAGE', flex: 13),
    RecordColumn('COST', flex: 10, numeric: true, sortable: true),
  ];

  const ArchiveTable({
    super.key,
    required this.customers,
    required this.sortColumnIndex,
    required this.sortAscending,
    required this.onSort,
    required this.onRowTap,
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
        c.completedAt == null ? '—' : _formatDate(c.completedAt!),
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 11.5,
          color: palette.muted,
        ),
      ),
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
