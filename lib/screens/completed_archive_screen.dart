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

  const CompletedArchiveScreen({super.key, required this.store});

  @override
  State<CompletedArchiveScreen> createState() => _CompletedArchiveScreenState();
}

class _CompletedArchiveScreenState extends State<CompletedArchiveScreen> {
  final _searchCtrl = TextEditingController();
  String _yearFilter = 'all';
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

  /// The year an account was archived, falling back to the year it was
  /// added for records archived before the date was tracked.
  int _archivedYear(Customer customer) =>
      customer.completedAt?.year ?? customer.dateAdded.year;

  List<String> get _availableYears {
    final years =
        widget.store.completedCustomers.map(_archivedYear).toSet().toList()
          ..sort();
    return [for (final year in years.reversed) year.toString()];
  }

  List<Customer> _filtered(List<Customer> completed) {
    final query = _searchCtrl.text.toLowerCase();
    return completed.where((c) {
      if (_yearFilter != 'all' && _archivedYear(c).toString() != _yearFilter) {
        return false;
      }
      if (query.isEmpty) return true;
      return c.name.toLowerCase().contains(query) ||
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
            result = _archivedYear(a) == _archivedYear(b)
                ? (a.completedAt ?? a.dateAdded).compareTo(
                    b.completedAt ?? b.dateAdded,
                  )
                : _archivedYear(a).compareTo(_archivedYear(b));
            break;
          case 1:
            result = a.dateAdded.compareTo(b.dateAdded);
            break;
          case 2:
            result = a.name.toLowerCase().compareTo(b.name.toLowerCase());
            break;
          case 6:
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
          padding: const EdgeInsets.fromLTRB(
            kContentGutter,
            20,
            kContentGutter,
            0,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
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
        constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
        child: Card(
          margin: const EdgeInsets.fromLTRB(
            kContentGutter,
            16,
            kContentGutter,
            24,
          ),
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
                      style: theme.textTheme.bodySmall?.copyWith(fontSize: 12),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'Search archived accounts...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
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
                          const SizedBox(height: 10),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: _yearDropdown(theme, palette),
                          ),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(child: titleRow),
                        const SizedBox(width: 8),
                        SizedBox(width: 220, child: searchField),
                        const SizedBox(width: 8),
                        _yearDropdown(theme, palette),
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
                        message: 'Try a different name, address, or ID.',
                      )
                    : SingleChildScrollView(
                        child: ArchiveTable(
                          customers: _results,
                          sortColumnIndex: _sortColumnIndex,
                          sortAscending: _sortAscending,
                          onSort: _onSort,
                          onRowTap: _openProfile,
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

  /// The archive's year filter, styled like the dashboard's dropdowns.
  Widget _yearDropdown(ThemeData theme, AppPalette palette) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _yearFilter,
          isDense: true,
          borderRadius: BorderRadius.circular(10),
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurface,
          ),
          items: [
            const DropdownMenuItem(
              value: 'all',
              child: Row(
                children: [
                  Icon(Icons.calendar_today_outlined, size: 15),
                  SizedBox(width: 6),
                  Text('All years'),
                ],
              ),
            ),
            for (final year in _availableYears)
              DropdownMenuItem(value: year, child: Text(year)),
          ],
          onChanged: (selected) {
            if (selected == null) return;
            setState(() {
              _yearFilter = selected;
              _results = _filtered(widget.store.completedCustomers);
            });
          },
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
