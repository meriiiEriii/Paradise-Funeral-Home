import '../utils/formatters.dart';
import 'package:flutter/material.dart';

import '../models/customer.dart';
import '../theme/app_theme.dart';
import 'record_table.dart';
import 'status_badge.dart';

/// The dashboard-style customer table: sortable columns, zebra rows, hover
/// highlight, and row tap-to-open. Shared by the Dashboard and the
/// All Customers page.
///
/// The table fills the width of the card it sits in, so it never leaves empty
/// space on either side and never needs side scrolling on desktop.
class CustomerTable extends StatelessWidget {
  final List<Customer> customers;
  final int? sortColumnIndex;
  final bool sortAscending;
  final void Function(int columnIndex, bool ascending) onSort;
  final ValueChanged<Customer> onRowTap;

  /// Whether a settled account that still waits for approval is called
  /// "Pending approval" or plain "Paid".
  final bool showPendingApproval;

  static const List<RecordColumn> _columns = [
    RecordColumn('DATE ADDED', width: 68, sortable: true),
    RecordColumn('CUSTOMER', flex: 16),
    RecordColumn('ADDRESS', flex: 15),
    RecordColumn('CONTACT', width: 82),
    RecordColumn('PACKAGE', flex: 12),
    RecordColumn('COST', width: 72, numeric: true, sortable: true),
    RecordColumn('PAID', width: 72, numeric: true, sortable: true),
    RecordColumn('BALANCE', width: 82, numeric: true, sortable: true),
    // The status block sits apart from the money columns.
    RecordColumn('STATUS', width: 118, sortable: true, gapBefore: 24),
    RecordColumn('REMARKS', flex: 12),
    RecordColumn('DUE DATE', width: 76, sortable: true),
    RecordColumn('DAYS LEFT', width: 62),
  ];

  const CustomerTable({
    super.key,
    required this.customers,
    required this.sortColumnIndex,
    required this.sortAscending,
    required this.onSort,
    required this.onRowTap,
    this.showPendingApproval = false,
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
      _constrainedText(context, c.address),
      Text(
        c.contactNumber,
        style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
      ),
      _constrainedText(context, c.package),
      Text(
        formatPeso(c.totalPackageCost),
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      Text(
        formatPeso(c.amountPaid),
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
          color: palette.success,
        ),
      ),
      Text(
        formatPeso(c.remainingBalance),
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: c.remainingBalance > 0 ? palette.danger : palette.success,
        ),
      ),
      CustomerStatusBadge(
        customer: c,
        showPendingApproval: showPendingApproval,
      ),
      _constrainedText(context, c.remarks, fallback: '—'),
      Text(
        _formatDate(c.dueDate),
        style: theme.textTheme.bodySmall?.copyWith(
          fontSize: 11.5,
          color: palette.muted,
        ),
      ),
      _daysBadge(context, c),
    ];
  }

  Widget _constrainedText(
    BuildContext context,
    String value, {
    String fallback = '',
  }) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    return Text(
      value.isEmpty ? fallback : value,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(
        fontSize: 11.5,
        color: palette.muted,
      ),
    );
  }

  Widget _daysBadge(BuildContext context, Customer c) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final days = c.daysRemaining;
    final overdue = days < 0 && c.remainingBalance > 0;
    final color = c.remainingBalance <= 0
        ? palette.success
        : overdue
        ? palette.danger
        : palette.muted;
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          days >= 0 ? '${days}d left' : '${days.abs()}d late',
          style: theme.textTheme.labelSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
            fontSize: 10,
          ),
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
