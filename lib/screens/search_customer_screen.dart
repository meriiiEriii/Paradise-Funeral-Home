import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/customer.dart';
import '../data/customer_store.dart';
import '../theme/app_theme.dart';
import '../widgets/customer_table.dart';
import '../widgets/empty_state.dart';

class SearchCustomerScreen extends StatefulWidget {
  final CustomerStore store;

  const SearchCustomerScreen({super.key, required this.store});

  @override
  State<SearchCustomerScreen> createState() => _SearchCustomerScreenState();
}

class _SearchCustomerScreenState extends State<SearchCustomerScreen> {
  final _searchCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  String _addressQuery = '';
  String _statusFilter = 'all';
  DateTime? _dateAddedFilter;
  List<Customer> _results = [];
  bool _sortAscending = true;
  int? _sortColumnIndex;

  bool get _hasActiveFilters =>
      _addressQuery.isNotEmpty ||
      _statusFilter != 'all' ||
      _dateAddedFilter != null;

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
    _addressCtrl.dispose();
    super.dispose();
  }

  void _search(String query) {
    setState(() {
      _applyFilters();
    });
  }

  void _applyFilters() {
    final customers = widget.store.searchAllCustomers(_searchCtrl.text).where(
      (c) {
        if (_statusFilter != 'all' && c.accountStatus.name != _statusFilter) {
          return false;
        }
        if (_addressQuery.isNotEmpty &&
            !c.address.toLowerCase().contains(
              _addressQuery.toLowerCase(),
            )) {
          return false;
        }
        if (_dateAddedFilter != null &&
            !_sameDay(c.dateAdded, _dateAddedFilter!)) {
          return false;
        }
        return true;
      },
    ).toList();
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
        case 5:
          result = a.totalPackageCost.compareTo(b.totalPackageCost);
          break;
        case 6:
          result = a.amountPaid.compareTo(b.amountPaid);
          break;
        case 7:
          result = a.remainingBalance.compareTo(b.remainingBalance);
          break;
        case 8:
          result = a.paymentStatus.index.compareTo(b.paymentStatus.index);
          break;
        case 10:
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
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: _buildSearchHero(),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Center(child: _buildFilterRow(theme: theme, palette: palette)),
        ),
        Expanded(child: _buildResults()),
      ],
    );
  }

  Widget _buildFilterRow({
    required ThemeData theme,
    required AppPalette palette,
  }) {
    Future<void> pickDate() async {
      final picked = await showDatePicker(
        context: context,
        initialDate: _dateAddedFilter ?? DateTime.now(),
        firstDate: DateTime(2020),
        lastDate: DateTime(2035),
      );
      if (picked == null) return;
      setState(() => _dateAddedFilter = picked);
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1120),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 190,
            child: TextField(
              controller: _addressCtrl,
              style: theme.textTheme.bodySmall,
              decoration: InputDecoration(
                hintText: 'Filter by place/address',
                prefixIcon: const Icon(Icons.location_on_outlined, size: 18),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                suffixIcon: _addressQuery.isNotEmpty
                    ? IconButton(
                        tooltip: 'Clear address filter',
                        icon: const Icon(Icons.close_rounded, size: 16),
                        onPressed: () {
                          _addressCtrl.clear();
                          setState(() => _addressQuery = '');
                        },
                      )
                    : null,
              ),
              onChanged: (v) => setState(() => _addressQuery = v),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: palette.border),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _statusFilter,
                isDense: true,
                borderRadius: BorderRadius.circular(10),
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('All statuses')),
                  DropdownMenuItem(value: 'active', child: Text('Active')),
                  DropdownMenuItem(value: 'delayed', child: Text('Delayed')),
                  DropdownMenuItem(value: 'paid', child: Text('Paid')),
                  DropdownMenuItem(
                    value: 'completed',
                    child: Text('Completed'),
                  ),
                ],
                onChanged: (selected) {
                  if (selected != null) {
                    setState(() => _statusFilter = selected);
                  }
                },
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(10, 2, 4, 2),
            decoration: BoxDecoration(
              color: _dateAddedFilter != null
                  ? palette.brandSoft
                  : theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _dateAddedFilter != null
                    ? theme.colorScheme.primary.withValues(alpha: 0.4)
                    : palette.border,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: pickDate,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 9,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.event_outlined,
                          size: 15,
                          color: _dateAddedFilter != null
                              ? theme.colorScheme.primary
                              : palette.muted,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _dateAddedFilter == null
                              ? 'Date added'
                              : 'Added ${_formatDate(_dateAddedFilter!)}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: _dateAddedFilter != null
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurface,
                            fontWeight: _dateAddedFilter != null
                                ? FontWeight.w600
                                : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_dateAddedFilter != null)
                  IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.close_rounded, size: 15),
                    onPressed: () => setState(() => _dateAddedFilter = null),
                  ),
              ],
            ),
          ),
          if (_hasActiveFilters)
            TextButton.icon(
              onPressed: () {
                _addressCtrl.clear();
                setState(() {
                  _addressQuery = '';
                  _statusFilter = 'all';
                  _dateAddedFilter = null;
                });
              },
              icon: const Icon(Icons.restart_alt_rounded, size: 17),
              label: const Text('Clear filters'),
            ),
        ],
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

  Widget _buildSearchHero() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [palette.heroStart, palette.heroEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.16),
                  ),
                ),
                child: const Icon(
                  Icons.person_search_rounded,
                  color: Colors.white,
                  size: 23,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'All Customers',
                      style: TextStyle(
                        fontFamily: 'Lora',
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Every customer record  -  active, delayed, or completed. Search by name, contact number, or customer ID.',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.82),
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _searchCtrl,
            style: theme.textTheme.bodyMedium,
            decoration: InputDecoration(
              hintText: 'Type a name, contact number, or ID...',
              prefixIcon: Icon(Icons.search_rounded, color: scheme.primary),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      tooltip: 'Clear',
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        _searchCtrl.clear();
                        _search('');
                      },
                    )
                  : null,
              fillColor: scheme.surface,
            ),
            onChanged: _search,
            textInputAction: TextInputAction.search,
          ),
        ],
      ),
    );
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
                child: Row(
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
                    Flexible(
                      child: Text(
                        'All Customers',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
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
                child: SingleChildScrollView(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: CustomerTable(
                      customers: _results,
                      sortColumnIndex: _sortColumnIndex,
                      sortAscending: _sortAscending,
                      onSort: _onSort,
                      onRowTap: _openProfile,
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
}
