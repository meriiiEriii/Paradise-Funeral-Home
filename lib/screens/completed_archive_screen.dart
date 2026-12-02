import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/customer.dart';
import '../data/customer_store.dart';
import '../theme/app_theme.dart';
import '../widgets/archive_table.dart';
import '../widgets/empty_state.dart';
import '../widgets/page_header.dart';

/// Final list of archived (completed) accounts, styled like an Excel sheet:
/// the same table look as the All Customers page, minus the status, remarks,
/// due date, days left, paid and balance columns.
class CompletedArchiveScreen extends StatefulWidget {
  final CustomerStore store;
  final bool canEdit;

  const CompletedArchiveScreen({
    super.key,
    required this.store,
    this.canEdit = false,
  });

  @override
  State<CompletedArchiveScreen> createState() => _CompletedArchiveScreenState();
}

class _CompletedArchiveScreenState extends State<CompletedArchiveScreen> {
  final _searchCtrl = TextEditingController();
  List<Customer> _results = [];
  int? _sortColumnIndex;
  bool _sortAscending = true;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStoreChanged);
    _results = _filtered(widget.store.completedCustomers);
  }

  void _onStoreChanged() {
    if (mounted) {
      setState(() {
        _results = _filtered(widget.store.completedCustomers);
      });
    }
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _search(String query) {
    setState(() {
      _results = _filtered(widget.store.completedCustomers);
    });
  }

  List<Customer> _filtered(List<Customer> completed) {
    final query = _searchCtrl.text.toLowerCase();
    return completed.where((c) {
      if (query.isEmpty) return true;
      return c.name.toLowerCase().contains(query) ||
          c.contactNumber.contains(query) ||
          c.id.toLowerCase().contains(query) ||
          c.address.toLowerCase().contains(query) ||
          _formatDate(c.dateAdded).toLowerCase().contains(query);
    }).toList();
  }

  void _onSort(int columnIndex, bool ascending) {
    setState(() {
      _sortColumnIndex = columnIndex;
      _sortAscending = ascending;
      _results.sort((a, b) {
        int result;
        switch (columnIndex) {
          case 0:
            result = a.dateAdded.compareTo(b.dateAdded);
            break;
          case 1:
            result = a.name.toLowerCase().compareTo(b.name.toLowerCase());
            break;
          case 5:
            result = a.totalPackageCost.compareTo(b.totalPackageCost);
            break;
          default:
            result = 0;
        }
        return ascending ? result : -result;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final completed = widget.store.completedCustomers;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1240),
              child: _buildHeader(),
            ),
          ),
        ),
        Expanded(child: _buildResults(completed)),
      ],
    );
  }

  Widget _buildHeader() {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return PageHeader(
      icon: Icons.inventory_2_outlined,
      title: 'Completed / Archive',
      subtitle:
          'Fully paid accounts kept for reference. Tap a row to view the '
          'full record.',
      accent: palette.success,
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: palette.success.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: palette.success.withValues(alpha: 0.2)),
        ),
        child: Text(
          '${widget.store.completedCustomers.length} archived',
          style: theme.textTheme.labelSmall?.copyWith(
            color: palette.success,
            fontWeight: FontWeight.w700,
            fontSize: 11,
          ),
        ),
      ),
    );
  }

  Widget _buildResults(List<Customer> completed) {
    if (completed.isEmpty) {
      return const EmptyState(
        icon: Icons.inventory_2_outlined,
        title: 'No archived records',
        message:
            'Accounts are archived automatically once their balance reaches '
            'zero. Completed clients will appear here.',
      );
    }

    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1240),
        child: Card(
          margin: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final titleRow = Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: palette.success.withValues(alpha: 0.09),
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Icon(
                            Icons.table_rows_rounded,
                            size: 17,
                            color: palette.success,
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Archived Accounts',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: palette.surfaceAlt,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: palette.border),
                          ),
                          child: Text(
                            '${_results.length}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: palette.muted,
                              fontSize: 10.5,
                            ),
                          ),
                        ),
                      ],
                    );
                    final searchField = TextField(
                      controller: _searchCtrl,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'Search archived accounts...',
                        prefixIcon: const Icon(
                          Icons.search_rounded,
                          size: 18,
                        ),
                        prefixIconColor: theme.colorScheme.primary,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        fillColor: theme.colorScheme.surface,
                      ),
                      onChanged: _search,
                    );

                    if (constraints.maxWidth < 620) {
                      return Column(
                        children: [
                          titleRow,
                          const SizedBox(height: 10),
                          searchField,
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: titleRow),
                        const SizedBox(width: 8),
                        SizedBox(width: 220, child: searchField),
                      ],
                    );
                  },
                ),
              ),
              Divider(height: 1, color: palette.border),
              Expanded(
                child: _results.isEmpty
                    ? const EmptyState(
                        icon: Icons.person_off_outlined,
                        title: 'No matching records',
                        message: 'Try a different name, contact number, or ID.',
                      )
                    : SingleChildScrollView(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: ArchiveTable(
                            customers: _results,
                            sortColumnIndex: _sortColumnIndex,
                            sortAscending: _sortAscending,
                            onSort: _onSort,
                            onRowTap: _openProfile,
                            onRestore: _confirmRestore,
                            onDelete: _confirmDelete,
                            canEdit: widget.canEdit,
                          ),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openProfile(Customer customer) {
    context.push('/customer/${customer.id}');
  }

  Future<void> _confirmRestore(Customer customer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.restore_rounded,
          color: Theme.of(context).colorScheme.primary,
          size: 26,
        ),
        title: const Text('Restore to active accounts?'),
        content: Text(
          'Are you sure you want to restore ${customer.name} '
          '(${customer.id})? The account will become active again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.store.restoreToActive(customer);
      messenger.showSnackBar(
        SnackBar(
          content: Text('${customer.name} restored to active accounts'),
          backgroundColor: const Color(0xFF1565C0),
        ),
      );
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _confirmDelete(Customer customer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.warning_amber_rounded,
          color: Theme.of(context).colorScheme.error,
          size: 26,
        ),
        title: const Text('Delete permanently?'),
        content: Text(
          'Are you sure you want to delete ${customer.name} '
          '(${customer.id})? The record and its payment history will be '
          'erased permanently. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.store.deleteCustomer(customer.id);
      messenger.showSnackBar(
        SnackBar(
          content: Text('${customer.name} deleted permanently'),
          backgroundColor: const Color(0xFFC62828),
        ),
      );
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
    }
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
