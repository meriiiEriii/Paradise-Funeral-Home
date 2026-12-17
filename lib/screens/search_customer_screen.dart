import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/customer.dart';
import '../data/customer_store.dart';
import '../theme/app_theme.dart';
import '../widgets/customer_table.dart';
import '../widgets/empty_state.dart';
import '../widgets/filter_toolbar.dart';

class SearchCustomerScreen extends StatefulWidget {
  final CustomerStore store;

  const SearchCustomerScreen({super.key, required this.store});

  @override
  State<SearchCustomerScreen> createState() => _SearchCustomerScreenState();
}

class _SearchCustomerScreenState extends State<SearchCustomerScreen> {
  final _searchCtrl = TextEditingController();
  String _statusFilter = 'all';
  DateTime? _dateAddedFrom;
  DateTime? _dateAddedTo;
  DateTime? _dueDateFilter;
  List<Customer> _results = [];
  bool _sortAscending = true;
  int? _sortColumnIndex;

  bool get _hasActiveFilters =>
      _statusFilter != 'all' ||
      _dateAddedFrom != null ||
      _dateAddedTo != null ||
      _dueDateFilter != null;

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStoreChanged);
    // Every customer record  -  active, delayed, and completed  -  is listed
    // right away, newest first.
    _results = widget.store.searchAllCustomers(_searchCtrl.text);
  }

  void _onStoreChanged() {
    setState(() {
      _applyFilters();
    });
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _search(String query) {
    setState(() {
      _applyFilters();
    });
  }

  /// The search bar matches name, ID, address, and the formatted date
  /// added (e.g. "Jan 14" or "2026").
  void _applyFilters() {
    final query = _searchCtrl.text.toLowerCase();
    final customers = widget.store.allCustomers.where((c) {
      final addressMatch = c.address.toLowerCase().contains(query);
      final dateMatch = _formatDate(c.dateAdded).toLowerCase().contains(query);
      final textMatch =
          query.isEmpty ||
          c.name.toLowerCase().contains(query) ||
          c.id.toLowerCase().contains(query) ||
          addressMatch ||
          dateMatch;
      if (!textMatch) return false;
      if (_statusFilter != 'all' &&
          widget.store.statusFor(c).name != _statusFilter) {
        return false;
      }
      if (_dateAddedFrom != null &&
          c.dateAdded.isBefore(
            DateTime(
              _dateAddedFrom!.year,
              _dateAddedFrom!.month,
              _dateAddedFrom!.day,
            ),
          )) {
        return false;
      }
      if (_dateAddedTo != null &&
          c.dateAdded.isAfter(
            DateTime(
              _dateAddedTo!.year,
              _dateAddedTo!.month,
              _dateAddedTo!.day,
              23,
              59,
              59,
            ),
          )) {
        return false;
      }
      if (_dueDateFilter != null && !_sameDay(c.dueDate, _dueDateFilter!)) {
        return false;
      }
      return true;
    }).toList();
    _applySort(customers);
    _results = customers;
  }

  void _applySort(List<Customer> customers) {
    if (_sortColumnIndex == null) return;
    final ascending = _sortAscending;
    customers.sort((a, b) {
      int result;
      switch (_sortColumnIndex) {
        case 0:
          result = a.dateAdded.compareTo(b.dateAdded);
          break;
        case 1:
          result = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          break;
        case 4:
          result = a.totalPackageCost.compareTo(b.totalPackageCost);
          break;
        case 5:
          result = a.amountPaid.compareTo(b.amountPaid);
          break;
        case 6:
          result = a.remainingBalance.compareTo(b.remainingBalance);
          break;
        case 7:
          result = widget.store
              .statusFor(a)
              .index
              .compareTo(widget.store.statusFor(b).index);
          break;
        case 8:
          result = a.dueDate.compareTo(b.dueDate);
          break;
        default:
          result = 0;
      }
      return ascending ? result : -result;
    });
  }

  void _onSort(int columnIndex, bool ascending) {
    setState(() {
      _sortColumnIndex = columnIndex;
      _sortAscending = ascending;
      _applySort(_results);
    });
  }

  void _openProfile(Customer customer) {
    context.push('/customer/${customer.id}');
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            kContentGutter,
            16,
            kContentGutter,
            0,
          ),
          child: ResponsiveCenter(
            maxCap: kTableContentCap,
            child: _buildToolbar(),
          ),
        ),
        Expanded(child: _buildResults()),
      ],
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

  Widget _buildToolbar() {
    return FilterToolbar(
      searchController: _searchCtrl,
      searchHint: 'Search by name, ID, address, or date...',
      onSearchChanged: _search,
      onClearSearch: () {
        _searchCtrl.clear();
        _search('');
      },
      filtersActive: _hasActiveFilters,
      panelControls: [
        FilterDropdown(
          value: _statusFilter,
          icon: Icons.flag_outlined,
          items: const [
            ('all', 'Status'),
            ('unpaid', 'Unpaid'),
            ('partial', 'Partial Paid'),
            ('delayed', 'Delayed'),
            ('pendingApproval', 'Pending approval'),
            ('paid', 'Fully Paid'),
          ],
          onChanged: (selected) {
            setState(() {
              _statusFilter = selected;
              _applyFilters();
            });
          },
        ),
        FilterDateChip(
          label: _dateAddedFrom == null
              ? 'From'
              : 'From ${_formatDate(_dateAddedFrom!)}'.replaceAll(
                  ' ',
                  '\u00A0',
                ),
          selected: _dateAddedFrom != null,
          onTap: () => _pickRangeDate(isFrom: true),
          onClear: () {
            setState(() {
              _dateAddedFrom = null;
              _applyFilters();
            });
          },
        ),
        FilterDateChip(
          label: _dateAddedTo == null
              ? 'To'
              : 'To ${_formatDate(_dateAddedTo!)}'.replaceAll(' ', '\u00A0'),
          selected: _dateAddedTo != null,
          onTap: () => _pickRangeDate(isFrom: false),
          onClear: () {
            setState(() {
              _dateAddedTo = null;
              _applyFilters();
            });
          },
        ),
        FilterDateChip(
          label: _dueDateFilter == null
              ? 'Due date'
              : 'Due ${_formatDate(_dueDateFilter!)}'.replaceAll(' ', '\u00A0'),
          selected: _dueDateFilter != null,
          onTap: () => _pickDate(isDueDate: true),
          onClear: () {
            setState(() {
              _dueDateFilter = null;
              _applyFilters();
            });
          },
        ),
        if (_hasActiveFilters)
          TextButton(
            onPressed: () {
              setState(() {
                _statusFilter = 'all';
                _dateAddedFrom = null;
                _dateAddedTo = null;
                _dueDateFilter = null;
                _applyFilters();
              });
            },
            child: const Text('Clear'),
          ),
      ],
    );
  }

  Future<void> _pickRangeDate({required bool isFrom}) async {
    final current = isFrom ? _dateAddedFrom : _dateAddedTo;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;
    setState(() {
      if (isFrom) {
        _dateAddedFrom = picked;
      } else {
        _dateAddedTo = picked;
      }
      _applyFilters();
    });
  }

  Future<void> _pickDate({required bool isDueDate}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDateFilter ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;
    setState(() {
      _dueDateFilter = picked;
      _applyFilters();
    });
  }

  Widget _buildResults() {
    if (_results.isEmpty) {
      return const EmptyState(
        icon: Icons.person_off_outlined,
        title: 'No customers found',
        message:
            'Try a different spelling, a shorter contact number, or the customer ID.',
      );
    }

    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return ResponsiveCenter(
      maxCap: kTableContentCap,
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
                  final compact = constraints.maxWidth < 420;
                  return Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.09,
                          ),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(
                          Icons.table_rows_rounded,
                          size: 17,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      if (!compact)
                        const Expanded(
                          child: Text(
                            'Masterlist',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                        )
                      else
                        const Spacer(),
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
                },
              ),
            ),
            Divider(height: 1, color: palette.border),
            Expanded(
              child: CustomerTable(
                customers: _results,
                sortColumnIndex: _sortColumnIndex,
                sortAscending: _sortAscending,
                onSort: _onSort,
                onRowTap: _openProfile,
                pendingApprovalIds: widget.store.pendingApprovalCustomerIds,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
