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
  String _statusFilter = 'all';
  List<Customer> _results = [];
  bool _sortAscending = true;
  int? _sortColumnIndex;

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

  /// The search bar matches name, contact, ID, address, and the formatted
  /// date added (e.g. "Jan 14" or "2026").
  void _applyFilters() {
    final query = _searchCtrl.text.toLowerCase();
    final customers = widget.store.allCustomers.where((c) {
      final addressMatch = c.address.toLowerCase().contains(query);
      final dateMatch = _formatDate(c.dateAdded).toLowerCase().contains(query);
      final textMatch =
          query.isEmpty ||
          c.name.toLowerCase().contains(query) ||
          c.contactNumber.contains(query) ||
          c.id.toLowerCase().contains(query) ||
          addressMatch ||
          dateMatch;
      if (!textMatch) return false;
      if (_statusFilter != 'all' &&
          widget.store.statusFor(c).name != _statusFilter) {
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
          result = widget.store
              .statusFor(a)
              .index
              .compareTo(widget.store.statusFor(b).index);
          break;
        case 9:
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
            20,
            kContentGutter,
            0,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: _buildSearchHero(),
            ),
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
              hintText: 'Search by name, contact, ID, address, or date...',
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
                              'All Customers',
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
                        const SizedBox(width: 8),
                        // Status filter, kept apart from the search bar.
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: palette.border),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: SizedBox(
                              width: compact ? 120 : 160,
                              child: DropdownButton<String>(
                                value: _statusFilter,
                                isDense: true,
                                isExpanded: true,
                                borderRadius: BorderRadius.circular(10),
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: theme.colorScheme.onSurface,
                                ),
                                items: [
                                  for (final entry in const [
                                    ('all', 'All statuses'),
                                    ('unpaid', 'Unpaid'),
                                    ('partial', 'Partial Paid'),
                                    ('delayed', 'Delayed'),
                                    ('pendingApproval', 'Pending approval'),
                                    ('paid', 'Fully Paid'),
                                  ])
                                    DropdownMenuItem(
                                      value: entry.$1,
                                      child: Text(
                                        entry.$2,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color:
                                                  theme.colorScheme.onSurface,
                                            ),
                                      ),
                                    ),
                                ],
                                onChanged: (selected) {
                                  if (selected != null) {
                                    setState(() {
                                      _statusFilter = selected;
                                      _applyFilters();
                                    });
                                  }
                                },
                              ),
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
                child: SingleChildScrollView(
                  child: CustomerTable(
                    customers: _results,
                    sortColumnIndex: _sortColumnIndex,
                    sortAscending: _sortAscending,
                    onSort: _onSort,
                    onRowTap: _openProfile,
                    pendingApprovalIds: widget.store.pendingApprovalCustomerIds,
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
