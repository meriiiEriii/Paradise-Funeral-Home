import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/customer.dart';
import '../data/customer_store.dart';
import '../theme/app_theme.dart';
import '../widgets/archive_table.dart';
import '../widgets/empty_state.dart';
import '../widgets/filter_toolbar.dart';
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
  String _monthCompletedFilter = 'all';
  String _monthAddedFilter = 'all';
  List<Customer> _results = [];
  // The archive stacks with the most recently completed on top.
  int? _sortColumnIndex = 0;
  bool _sortAscending = false;

  bool get _hasActiveFilters =>
      _yearFilter != 'all' ||
      _monthCompletedFilter != 'all' ||
      _monthAddedFilter != 'all';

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

  /// The month an account was archived, with the same fallback.
  int _archivedMonth(Customer customer) =>
      customer.completedAt?.month ?? customer.dateAdded.month;

  List<String> get _availableYears {
    final years =
        widget.store.completedCustomers.map(_archivedYear).toSet().toList()
          ..sort();
    return [for (final year in years.reversed) year.toString()];
  }

  void _applyFilters() {
    setState(() {
      _results = _filtered(widget.store.completedCustomers);
    });
  }

  List<Customer> _filtered(List<Customer> completed) {
    final query = _searchCtrl.text.toLowerCase();
    return completed.where((c) {
      if (_yearFilter != 'all' && _archivedYear(c).toString() != _yearFilter) {
        return false;
      }
      if (_monthCompletedFilter != 'all' &&
          _archivedMonth(c).toString() != _monthCompletedFilter) {
        return false;
      }
      if (_monthAddedFilter != 'all' &&
          c.dateAdded.month.toString() != _monthAddedFilter) {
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
        Padding(
          padding: const EdgeInsets.fromLTRB(
            kContentGutter,
            12,
            kContentGutter,
            0,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
              child: _buildToolbar(),
            ),
          ),
        ),
        Expanded(child: _buildResults(completed)),
      ],
    );
  }

  Widget _buildHeader() {
    final palette = AppPalette.of(context);

    return PageHeader(
      icon: Icons.inventory_2_outlined,
      title: 'Completed / Archive',
      accent: palette.success,
    );
  }

  /// The archive's toolbar: search plus a filter panel with the month of
  /// completion, the year, and the month the account was added.
  Widget _buildToolbar() {
    const months = [
      ('1', 'January'),
      ('2', 'February'),
      ('3', 'March'),
      ('4', 'April'),
      ('5', 'May'),
      ('6', 'June'),
      ('7', 'July'),
      ('8', 'August'),
      ('9', 'September'),
      ('10', 'October'),
      ('11', 'November'),
      ('12', 'December'),
    ];

    return FilterToolbar(
      searchController: _searchCtrl,
      searchHint: 'Search archived accounts...',
      onSearchChanged: _search,
      onClearSearch: _applyFilters,
      filtersActive: _hasActiveFilters,
      panelControls: [
        FilterDropdown(
          value: _monthCompletedFilter,
          icon: Icons.event_available_outlined,
          items: const [('all', 'Month completed'), ...months],
          onChanged: (value) {
            setState(() {
              _monthCompletedFilter = value;
              _applyFilters();
            });
          },
        ),
        FilterDropdown(
          value: _yearFilter,
          icon: Icons.calendar_today_outlined,
          items: [
            const ('all', 'All years'),
            for (final year in _availableYears) (year, year),
          ],
          onChanged: (value) {
            setState(() {
              _yearFilter = value;
              _applyFilters();
            });
          },
        ),
        FilterDropdown(
          value: _monthAddedFilter,
          icon: Icons.event_outlined,
          items: const [('all', 'Month added'), ...months],
          onChanged: (value) {
            setState(() {
              _monthAddedFilter = value;
              _applyFilters();
            });
          },
        ),
        if (_hasActiveFilters)
          TextButton(
            onPressed: () {
              setState(() {
                _yearFilter = 'all';
                _monthCompletedFilter = 'all';
                _monthAddedFilter = 'all';
                _applyFilters();
              });
            },
            child: const Text('Clear'),
          ),
      ],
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
                child: Row(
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
                    : ArchiveTable(
                        customers: _results,
                        sortColumnIndex: _sortColumnIndex,
                        sortAscending: _sortAscending,
                        onSort: _onSort,
                        onRowTap: _openProfile,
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
