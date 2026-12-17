import '../utils/formatters.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../data/app_preferences.dart';
import '../data/customer_store.dart';
import '../models/customer.dart';
import '../theme/app_theme.dart';
import '../widgets/customer_table.dart';
import '../widgets/filter_toolbar.dart';
import '../widgets/empty_state.dart';

class DashboardScreen extends StatefulWidget {
  final CustomerStore store;
  final AppPreferences? preferences;
  final bool isAdmin;

  const DashboardScreen({
    super.key,
    required this.store,
    this.preferences,
    this.isAdmin = false,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _statusFilter = 'all';
  DateTime? _dateAddedFrom;
  DateTime? _dateAddedTo;
  DateTime? _dueDateFilter;
  bool _sortAscending = true;
  int? _sortColumnIndex;
  List<Customer> _localCustomers = const [];
  bool _showImportBanner = false;
  bool _importing = false;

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
    _loadImportState();
  }

  void _loadImportState() {
    final preferences = widget.preferences;
    if (preferences == null ||
        !widget.isAdmin ||
        preferences.customersImported) {
      return;
    }
    final local = preferences.loadLocalCustomers();
    if (local.isEmpty) return;
    _localCustomers = local;
    _showImportBanner = true;
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _searchCtrl.dispose();
    super.dispose();
  }

  List<Customer> get _filteredCustomers {
    var customers = widget.store.searchAllCustomers(_searchQuery).where((c) {
      // The dashboard lists every account that is not archived yet; the
      // status filter narrows it by how the account is paid.
      if (c.accountStatus == AccountStatus.completed) return false;
      switch (_statusFilter) {
        case 'unpaid':
          if (widget.store.statusFor(c) != CustomerStatus.unpaid) return false;
          break;
        case 'partial':
          if (widget.store.statusFor(c) != CustomerStatus.partial) {
            return false;
          }
          break;
        case 'delayed':
          if (widget.store.statusFor(c) != CustomerStatus.delayed) {
            return false;
          }
          break;
        case 'pending':
          if (widget.store.statusFor(c) != CustomerStatus.pendingApproval) {
            return false;
          }
          break;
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
    return customers;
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
    });
  }

  Future<void> _importLocalCustomers() async {
    final preferences = widget.preferences;
    if (preferences == null || _importing) return;

    setState(() => _importing = true);
    try {
      final count = await widget.store.importCustomers(_localCustomers);
      await preferences.markCustomersImported();
      if (!mounted) return;
      setState(() {
        _importing = false;
        _showImportBanner = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count == 0
                ? 'Those local customers are already in the shared database.'
                : 'Imported $count local customers.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _importing = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Widget _buildImportBanner() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);
    final count = _localCustomers.length;

    final info = Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            Icons.cloud_upload_rounded,
            color: scheme.primary,
            size: 20,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$count local customers ready to import',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'These records exist only in this browser. Import them into the shared database so every signed-in user can see them.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.muted,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    final button = FilledButton.icon(
      onPressed: _importing ? null : _importLocalCustomers,
      icon: _importing
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.cloud_upload_rounded, size: 18),
      label: Text(_importing ? 'Importing...' : 'Import now'),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth < 560) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [info, const SizedBox(height: 12), button],
              );
            }
            return Row(
              children: [
                Expanded(child: info),
                const SizedBox(width: 12),
                button,
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final customers = _filteredCustomers;
    final store = widget.store;

    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontal = constraints.maxWidth >= 720 ? kContentGutter : 16.0;
        final contentWidth = kResponsiveMaxWidth(
          constraints.maxWidth,
          kTableContentCap,
        );
        final scrollingPage =
            constraints.maxWidth < 900 || constraints.maxHeight < 640;

        if (scrollingPage) {
          return Center(
            child: SizedBox(
              width: contentWidth,
              height: constraints.maxHeight,
              child: ListView(
                padding: EdgeInsets.fromLTRB(horizontal, 20, horizontal, 24),
                children: [
                  if (_showImportBanner) ...[
                    _buildImportBanner(),
                    const SizedBox(height: 16),
                  ],
                  _buildStatsRow(store),
                  const SizedBox(height: 16),
                  _buildToolbar(),
                  const SizedBox(height: 16),
                  SizedBox(height: 520, child: _buildBody(customers)),
                ],
              ),
            ),
          );
        }

        return Center(
          child: SizedBox(
            width: contentWidth,
            height: constraints.maxHeight,
            child: Column(
              children: [
                if (_showImportBanner)
                  Padding(
                    padding: EdgeInsets.fromLTRB(horizontal, 20, horizontal, 0),
                    child: _buildImportBanner(),
                  ),
                Padding(
                  padding: EdgeInsets.fromLTRB(horizontal, 20, horizontal, 0),
                  child: _buildStatsRow(store),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(horizontal, 16, horizontal, 0),
                  child: _buildToolbar(),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      horizontal,
                      16,
                      horizontal,
                      16,
                    ),
                    child: _buildBody(customers),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatsRow(CustomerStore store) {
    final theme = Theme.of(context);
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);

    // One line of six small squares; the four status squares are clickable
    // filters (tap to filter, tap again to clear).
    Widget square({
      required String label,
      required String value,
      required IconData icon,
      required Color accent,
      String? statusKey,
    }) {
      final selected = statusKey != null && _statusFilter == statusKey;
      return Material(
        color: selected ? palette.brandSoft : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: statusKey == null
              ? null
              : () => setState(() {
                  _statusFilter = selected ? 'all' : statusKey;
                }),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: selected
                    ? scheme.primary.withValues(alpha: 0.5)
                    : palette.border,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 13, color: accent),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: palette.muted,
                          fontSize: 9.5,
                          letterSpacing: 0.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final squares = [
      square(
        label: 'Receivables',
        value: formatNumber(store.receivablesTotal.round()),
        icon: Icons.request_quote_rounded,
        accent: scheme.primary,
      ),
      square(
        label: 'Sales',
        value: formatNumber(store.totalSales.round()),
        icon: Icons.trending_up_rounded,
        accent: palette.success,
      ),
      square(
        label: 'Unpaid',
        value: '${store.unpaidCount}',
        icon: Icons.groups_2_outlined,
        accent: scheme.primary,
        statusKey: 'unpaid',
      ),
      square(
        label: 'Partial Paid',
        value: '${store.partialCount}',
        icon: Icons.percent_rounded,
        accent: palette.purple,
        statusKey: 'partial',
      ),
      square(
        label: 'Delayed',
        value: '${store.overdueCount}',
        icon: Icons.warning_amber_rounded,
        accent: palette.danger,
        statusKey: 'delayed',
      ),
      square(
        label: 'Pending approval',
        value: '${store.paidCustomerCount}',
        icon: Icons.verified_outlined,
        accent: palette.warning,
        statusKey: 'pending',
      ),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var index = 0; index < squares.length; index++) ...[
            if (index > 0) const SizedBox(width: 8),
            SizedBox(width: 150, child: squares[index]),
          ],
        ],
      ),
    );
  }

  Widget _buildToolbar() {
    return FilterToolbar(
      searchController: _searchCtrl,
      searchHint: 'Search accounts by name, ID, or address',
      onSearchChanged: (v) => setState(() => _searchQuery = v),
      onClearSearch: () => setState(() => _searchQuery = ''),
      filtersActive: _hasActiveFilters,
      panelControls: [
        FilterDateChip(
          label: _dateAddedFrom == null
              ? 'From'
              : 'From ${_formatDate(_dateAddedFrom!)}'.replaceAll(
                  ' ',
                  '\u00A0',
                ),
          selected: _dateAddedFrom != null,
          onTap: () => _pickDateAdded(isFrom: true),
          onClear: () => setState(() => _dateAddedFrom = null),
        ),
        FilterDateChip(
          label: _dateAddedTo == null
              ? 'To'
              : 'To ${_formatDate(_dateAddedTo!)}'.replaceAll(' ', '\u00A0'),
          selected: _dateAddedTo != null,
          onTap: () => _pickDateAdded(isFrom: false),
          onClear: () => setState(() => _dateAddedTo = null),
        ),
        FilterDateChip(
          label: _dueDateFilter == null
              ? 'Due date'
              : 'Due ${_formatDate(_dueDateFilter!)}'.replaceAll(' ', '\u00A0'),
          selected: _dueDateFilter != null,
          onTap: () => _pickDate(isDueDate: true),
          onClear: () => setState(() => _dueDateFilter = null),
        ),
        if (_hasActiveFilters)
          TextButton(
            onPressed: () => setState(() {
              _statusFilter = 'all';
              _dateAddedFrom = null;
              _dateAddedTo = null;
              _dueDateFilter = null;
            }),
            child: const Text('Clear'),
          ),
      ],
    );
  }

  Future<void> _pickDateAdded({required bool isFrom}) async {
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
    setState(() => _dueDateFilter = picked);
  }

  Widget _buildBody(List<Customer> customers) {
    if (widget.store.isLoading && widget.store.allCustomers.isEmpty) {
      return const Card(child: Center(child: CircularProgressIndicator()));
    }

    if (widget.store.error != null && widget.store.allCustomers.isEmpty) {
      return Card(
        child: EmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load customers',
          message: widget.store.error!,
          action: TextButton.icon(
            onPressed: () => widget.store.reload(),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Try again'),
          ),
        ),
      );
    }

    if (customers.isEmpty) {
      return Card(
        child: EmptyState(
          icon: Icons.groups_2_outlined,
          title: _searchQuery.isEmpty ? 'No customers yet' : 'No matches found',
          message: _searchQuery.isEmpty
              ? 'Add your first client to start monitoring accounts, packages, and payments.'
              : 'No active account matches "$_searchQuery". Try a different name, contact, or ID.',
          action: _searchQuery.isNotEmpty
              ? TextButton.icon(
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() => _searchQuery = '');
                  },
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                  label: const Text('Clear search'),
                )
              : null,
        ),
      );
    }

    return _buildTable(customers);
  }

  Widget _buildTable(List<Customer> customers) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);

    return Card(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: scheme.primary.withValues(alpha: 0.09),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Icon(
                        Icons.table_rows_rounded,
                        size: 17,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Active Accounts',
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
                        '${customers.length}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: palette.muted,
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                    if (constraints.maxWidth >= 420) ...[const Spacer()],
                  ],
                );
              },
            ),
          ),
          Divider(height: 1, color: palette.border),
          Expanded(
            child: CustomerTable(
              customers: customers,
              sortColumnIndex: _sortColumnIndex,
              sortAscending: _sortAscending,
              onSort: _onSort,
              onRowTap: _openProfile,
              pendingApprovalIds: widget.store.pendingApprovalCustomerIds,
            ),
          ),
        ],
      ),
    );
  }

  void _openProfile(Customer c) {
    context.push('/customer/${c.id}');
  }

  String _formatDate(DateTime date) {
    final months = [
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
