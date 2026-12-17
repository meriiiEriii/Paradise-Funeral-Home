import '../utils/formatters.dart' show capitalizeSentences, formatPeso;
import '../utils/validators.dart' show validateContactNumber;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../data/customer_store.dart';
import '../models/customer.dart';
import '../models/discount_request.dart';
import '../models/payment_entry.dart';
import '../theme/app_theme.dart';
import '../widgets/customer_qr_dialog.dart';
import '../widgets/empty_state.dart';
import '../widgets/section_card.dart';
import '../widgets/status_badge.dart';
import 'discount_request_dialog.dart';

class CustomerProfileScreen extends StatefulWidget {
  final CustomerStore store;
  final String customerId;
  final bool canRecordPayment;
  final bool canRequestDiscount;
  final bool canShareQr;
  final bool isAdmin;

  /// Whether the signed-in account may restore or delete an archived
  /// account. It follows the real account, not the previewed role, so the
  /// buttons never disappear while an administrator previews the staff view.
  final bool canManageArchive;

  const CustomerProfileScreen({
    super.key,
    required this.store,
    required this.customerId,
    this.canRecordPayment = false,
    this.canRequestDiscount = false,
    this.canShareQr = false,
    this.isAdmin = false,
    this.canManageArchive = false,
  });

  @override
  State<CustomerProfileScreen> createState() => _CustomerProfileScreenState();
}

class _CustomerProfileScreenState extends State<CustomerProfileScreen> {
  bool _editing = false;
  final _editNameCtrl = TextEditingController();
  final _editAddressCtrl = TextEditingController();
  final _editContactCtrl = TextEditingController();
  final _editPackageCtrl = TextEditingController();
  final _editRemarksCtrl = TextEditingController();
  final _editItems = <_EditItemEntry>[];
  DateTime? _editDueDate;
  bool _saving = false;
  String? _editError;

  Customer get customer => widget.store.getCustomerById(widget.customerId)!;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStoreChanged);
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _editNameCtrl.dispose();
    _editAddressCtrl.dispose();
    _editContactCtrl.dispose();
    _editPackageCtrl.dispose();
    _editRemarksCtrl.dispose();
    _disposeEditItems();
    super.dispose();
  }

  void _disposeEditItems() {
    for (final item in _editItems) {
      item.dispose();
    }
    _editItems.clear();
  }

  double get _editItemsTotal {
    double total = 0;
    for (final item in _editItems) {
      total += double.tryParse(item.amountCtrl.text) ?? 0;
    }
    return total;
  }

  void _startEditing() {
    setState(() {
      _editing = true;
      _editError = null;
      _editNameCtrl.text = customer.name;
      _editAddressCtrl.text = customer.address;
      _editContactCtrl.text = customer.contactNumber;
      _editPackageCtrl.text = customer.package;
      _editRemarksCtrl.text = customer.remarks;
      _editDueDate = customer.dueDate;
      _disposeEditItems();
      for (final item in customer.items) {
        _editItems.add(
          _EditItemEntry(
            name: item.name,
            amount: item.amount > 0 ? item.amount.toStringAsFixed(2) : '',
          ),
        );
      }
      if (_editItems.isEmpty) {
        _editItems.add(_EditItemEntry());
      }
    });
  }

  void _cancelEditing() {
    setState(() {
      _editing = false;
      _editError = null;
      _disposeEditItems();
    });
  }

  void _addEditItem() {
    setState(() => _editItems.add(_EditItemEntry()));
  }

  void _removeEditItem(int index) {
    setState(() {
      _editItems[index].dispose();
      _editItems.removeAt(index);
      if (_editItems.isEmpty) _editItems.add(_EditItemEntry());
    });
  }

  String _titleCase(String value) {
    final trimmed = value.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (trimmed.isEmpty) return trimmed;
    return trimmed
        .split(' ')
        .map(
          (word) => word.isEmpty
              ? word
              : word[0].toUpperCase() + word.substring(1).toLowerCase(),
        )
        .join(' ');
  }

  Future<void> _saveEdits() async {
    final name = _titleCase(_editNameCtrl.text);
    final address = _titleCase(_editAddressCtrl.text);
    final contact = _editContactCtrl.text.trim().replaceAll(RegExp(r'\D'), '');
    final package = _titleCase(_editPackageCtrl.text);
    final remarks = capitalizeSentences(_editRemarksCtrl.text);

    if (name.isEmpty) {
      setState(() => _editError = 'Name is required.');
      return;
    }
    if (address.isEmpty) {
      setState(() => _editError = 'Address is required.');
      return;
    }
    final contactError = validateContactNumber(contact);
    if (contactError != null) {
      setState(() => _editError = contactError);
      return;
    }
    if (package.isEmpty) {
      setState(() => _editError = 'Package name is required.');
      return;
    }

    // Package items are editable too: skip blank rows, require a name and a
    // valid amount on every kept row, then make sure the new total can never
    // fall below the amount already paid.
    final items = <PackageItem>[];
    for (final entry in _editItems) {
      final itemName = _titleCase(entry.nameCtrl.text);
      final itemAmount = double.tryParse(entry.amountCtrl.text.trim()) ?? 0;
      final isBlank = itemName.isEmpty && entry.amountCtrl.text.trim().isEmpty;
      if (isBlank) continue;
      if (itemName.isEmpty || itemAmount <= 0) {
        setState(
          () => _editError =
              'Every package item needs a name and a valid amount.',
        );
        return;
      }
      items.add(PackageItem(name: itemName, amount: itemAmount));
    }
    if (items.isEmpty) {
      setState(() => _editError = 'Add at least one package item.');
      return;
    }
    final newTotal = items.fold(0.0, (sum, item) => sum + item.amount);
    final newTotalDue = (newTotal - customer.approvedDiscount).clamp(
      0.0,
      double.infinity,
    );
    if (customer.amountPaid > newTotalDue) {
      setState(
        () => _editError =
            'The new total (${formatPeso(newTotalDue)}) is lower than the '
            'amount already paid (${formatPeso(customer.amountPaid)}). '
            'Adjust the package items first.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _editError = null;
    });

    try {
      await widget.store.updateCustomer(
        customer.copyWith(
          name: name,
          address: address,
          contactNumber: contact,
          package: package,
          items: items,
          remarks: remarks,
          dueDate: _editDueDate ?? customer.dueDate,
        ),
      );
      if (!mounted) return;
      setState(() {
        _editing = false;
        _saving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Customer information updated.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _editError = error.toString();
      });
    }
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _editDueDate ?? customer.dueDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;
    setState(() => _editDueDate = picked);
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.store.getCustomerById(widget.customerId);
    if (current == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Customer Profile')),
        body: const EmptyState(
          icon: Icons.person_off_outlined,
          title: 'Customer not found',
          message: 'This account may have been removed from the registry.',
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Customer Profile'),
        actions: [
          if (widget.isAdmin && !_editing)
            IconButton(
              tooltip: 'Edit customer',
              icon: const Icon(Icons.edit_outlined),
              onPressed: _startEditing,
            ),
          if (_editing) ...[
            IconButton(
              tooltip: 'Cancel editing',
              icon: const Icon(Icons.close_rounded),
              onPressed: _cancelEditing,
            ),
            IconButton(
              tooltip: 'Save changes',
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded),
              onPressed: _saving ? null : _saveEdits,
            ),
          ],
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: CustomerStatusBadge(
              customer: customer,
              awaitingApproval: widget.store.pendingApprovalCustomerIds
                  .contains(customer.id),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ResponsiveWidth(
            maxCap: kFormContentCap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_editing) ...[
                  _buildEditBanner(context),
                  const SizedBox(height: 16),
                ],
                _buildHero(context),
                const SizedBox(height: 18),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 940;
                    final left = Column(
                      children: [
                        _buildInfoCard(context),
                        const SizedBox(height: 16),
                        _buildItemsCard(context),
                      ],
                    );
                    final right = Column(
                      children: [
                        _buildPaymentCard(context),
                        const SizedBox(height: 16),
                        _buildPaymentHistory(context),
                        const SizedBox(height: 16),
                        _buildRemarksCard(context),
                        if (customer.remarks.isNotEmpty)
                          const SizedBox(height: 16),
                        _buildArchiveCard(context),
                        _buildActions(context),
                      ],
                    );
                    if (!wide) {
                      return Column(
                        children: [left, const SizedBox(height: 16), right],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 6, child: left),
                        const SizedBox(width: 18),
                        Expanded(flex: 5, child: right),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHero(BuildContext context) {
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
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
                ),
                child: Center(
                  child: Text(
                    _initials(customer.name),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customer.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Lora',
                        color: Colors.white,
                        fontSize: 23,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      customer.id,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.82),
                        fontSize: 11,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: CustomerStatusBadge(
                  customer: customer,
                  onGradient: true,
                  awaitingApproval: widget.store.pendingApprovalCustomerIds
                      .contains(customer.id),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _heroStat(
                Icons.inventory_2_outlined,
                'PACKAGE',
                customer.package,
              ),
              _heroStat(
                Icons.event_outlined,
                'DUE DATE',
                _formatDate(customer.dueDate),
              ),
              _heroStat(
                Icons.account_balance_wallet_outlined,
                'BALANCE',
                formatPeso(customer.remainingBalance),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _heroStat(IconData icon, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: Colors.white.withValues(alpha: 0.85)),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.75),
                  fontSize: 9.5,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Side-by-side fields on wide screens; stacked on phones.
  Widget _stackOnNarrow(List<Widget> children) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 440) {
          return Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const SizedBox(height: 14),
                children[i],
              ],
            ],
          );
        }
        return Row(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: 10),
              Expanded(child: children[i]),
            ],
          ],
        );
      },
    );
  }

  Widget _buildEditBanner(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final palette = AppPalette.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.edit_rounded, size: 18, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'You are editing this account. Press ✓ in the top bar to save '
              'or ✕ to discard the changes.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: palette.muted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCard(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    if (_editing) {
      return SectionCard(
        title: 'Edit Customer Information',
        icon: Icons.edit_rounded,
        emphasized: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _stackOnNarrow([
              TextField(
                controller: _editNameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  prefixIcon: Icon(Icons.person_outline_rounded, size: 19),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: _pickDueDate,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Due date',
                    prefixIcon: Icon(Icons.date_range_outlined, size: 19),
                  ),
                  child: Text(_formatDate(_editDueDate ?? customer.dueDate)),
                ),
              ),
            ]),
            const SizedBox(height: 14),
            TextField(
              controller: _editAddressCtrl,
              maxLines: 2,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Address',
                prefixIcon: Icon(Icons.location_on_outlined, size: 19),
              ),
            ),
            const SizedBox(height: 14),
            _stackOnNarrow([
              TextField(
                controller: _editContactCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Contact number',
                  hintText: '09171234567',
                  prefixIcon: Icon(Icons.phone_outlined, size: 19),
                ),
              ),
              TextField(
                controller: _editPackageCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Package name',
                  prefixIcon: Icon(Icons.inventory_2_outlined, size: 19),
                ),
              ),
            ]),
            if (_editError != null) ...[
              const SizedBox(height: 12),
              Text(
                _editError!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.danger,
                ),
              ),
            ],
          ],
        ),
      );
    }

    final rows = [
      _infoRow(
        context,
        Icons.location_on_outlined,
        'Address',
        customer.address,
      ),
      _infoRow(
        context,
        Icons.phone_outlined,
        'Contact',
        customer.contactNumber,
      ),
      _infoRow(
        context,
        Icons.calendar_today_outlined,
        'Date added',
        _formatDate(customer.dateAdded),
      ),
      _infoRow(
        context,
        Icons.inventory_2_outlined,
        'Package',
        '${customer.package} (${customer.items.length} item${customer.items.length != 1 ? 's' : ''})',
      ),
      _infoRow(
        context,
        Icons.date_range_outlined,
        'Due date',
        _formatDate(customer.dueDate),
      ),
      _infoRow(
        context,
        Icons.timer_outlined,
        'Days remaining',
        customer.daysRemaining >= 0
            ? '${customer.daysRemaining} days left'
            : '${customer.daysRemaining.abs()} days overdue',
      ),
    ];

    return SectionCard(
      title: 'Customer Information',
      icon: Icons.info_outline_rounded,
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 520) {
            return Column(children: rows);
          }
          final width = (constraints.maxWidth - 16) / 2;
          return Wrap(
            spacing: 16,
            runSpacing: 0,
            children: [
              for (final row in rows) SizedBox(width: width, child: row),
            ],
          );
        },
      ),
    );
  }

  Widget _buildItemsCard(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);

    if (_editing) {
      return SectionCard(
        title: 'Package Items',
        icon: Icons.inventory_2_outlined,
        emphasized: true,
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: palette.brandSoft,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: scheme.primary.withValues(alpha: 0.16)),
          ),
          child: Text(
            formatPeso(_editItemsTotal),
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w700,
              fontSize: 11,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ...List.generate(_editItems.length, (index) {
              final entry = _editItems[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: entry.nameCtrl,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                          labelText: 'Item name',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: entry.amountCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Amount',
                          prefixText: '₱ ',
                          isDense: true,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove item',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.remove_circle_outline_rounded,
                        size: 20,
                        color: palette.danger,
                      ),
                      onPressed: () => _removeEditItem(index),
                    ),
                  ],
                ),
              );
            }),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _addEditItem,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Item'),
                ),
                const SizedBox(width: 8),
                const Spacer(),
                Flexible(
                  child: Text(
                    '${_editItems.length} item${_editItems.length != 1 ? 's' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: palette.muted,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return SectionCard(
      title: 'Package Items',
      icon: Icons.inventory_2_outlined,
      trailing: Text(
        '${customer.items.length} item${customer.items.length != 1 ? 's' : ''}',
        style: theme.textTheme.labelSmall?.copyWith(
          color: palette.muted,
          fontSize: 10.5,
        ),
      ),
      child: customer.items.isEmpty
          ? Text(
              'No item breakdown recorded for this package.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.muted,
                fontSize: 12,
              ),
            )
          : Column(
              children: [
                ...customer.items.map((item) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: scheme.primary.withValues(alpha: 0.6),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            item.name,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontSize: 13,
                              color: scheme.onSurface.withValues(alpha: 0.85),
                            ),
                          ),
                        ),
                        Text(
                          formatPeso(item.amount),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
                Divider(height: 18, color: palette.border),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Total package cost',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: palette.muted,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        formatPeso(customer.totalPackageCost),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontFamily: 'Lora',
                          fontWeight: FontWeight.w700,
                          color: scheme.primary,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _buildPaymentCard(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);

    final total = customer.totalDue;
    final progress = total <= 0
        ? 1.0
        : (customer.amountPaid / total).clamp(0.0, 1.0);
    final fullyPaid = customer.remainingBalance <= 0;

    return SectionCard(
      title: 'Payment Summary',
      icon: Icons.payments_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Payment progress',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.muted,
                    fontSize: 11.5,
                  ),
                ),
              ),
              Text(
                '${(progress * 100).toStringAsFixed(0)}%',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: fullyPaid ? palette.success : scheme.primary,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: palette.surfaceAlt,
              color: fullyPaid ? palette.success : scheme.primary,
            ),
          ),
          const SizedBox(height: 16),
          _financeRow(
            context,
            'Total package cost',
            customer.totalPackageCost,
            scheme.onSurface,
          ),
          if (customer.approvedDiscount > 0)
            _financeRow(
              context,
              'Approved discount',
              customer.approvedDiscount,
              palette.success,
              prefix: '-',
            ),
          _financeRow(
            context,
            'Total due',
            customer.totalDue,
            scheme.onSurface,
          ),
          _financeRow(
            context,
            'Amount paid',
            customer.amountPaid,
            palette.success,
          ),
          Divider(height: 16, color: palette.border),
          _financeRow(
            context,
            'Remaining balance',
            customer.remainingBalance,
            fullyPaid ? palette.success : palette.danger,
            bold: true,
          ),
          if (customer.lastPaymentDate != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Icon(Icons.history_rounded, size: 14, color: palette.muted),
                const SizedBox(width: 7),
                Text(
                  'Last payment: ${_formatDate(customer.lastPaymentDate!)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.muted,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ],
          if (customer.hasPendingDiscountRequest) ...[
            const SizedBox(height: 12),
            _buildPendingDiscountBanner(context),
          ],
        ],
      ),
    );
  }

  Widget _buildPendingDiscountBanner(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    DiscountRequest? pending;
    for (final request in widget.store.discountRequests) {
      if (request.id == customer.pendingDiscountRequestId) {
        pending = request;
        break;
      }
    }

    final details = pending == null
        ? 'A discount request is awaiting admin approval.'
        : 'Discount request: formatPeso(pending.amount) — '
              '"${pending.reason}". Awaiting admin approval.';

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.warning.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: palette.warning.withValues(alpha: 0.22)),
      ),
      child: Row(
        children: [
          Icon(Icons.hourglass_top_rounded, size: 15, color: palette.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              details,
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.warning,
                fontSize: 11.5,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentHistory(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.history_rounded,
                  size: 17,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Payment history',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (widget.isAdmin)
                  Text(
                    'Admin can edit',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: palette.muted,
                      fontSize: 10,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            StreamBuilder<List<PaymentEntry>>(
              stream: widget.store.watchPayments(customer.id),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Center(
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }
                final payments = snapshot.data ?? const <PaymentEntry>[];
                if (payments.isEmpty) {
                  return Text(
                    'No payments recorded yet.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: palette.muted,
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final payment in payments)
                      _paymentRow(context, payment),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _paymentRow(BuildContext context, PaymentEntry payment) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: palette.success.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              Icons.payments_rounded,
              size: 15,
              color: palette.success,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatPeso(payment.amount),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  [
                    if (payment.recordedAt != null)
                      _formatDateTime(payment.recordedAt!),
                    if (payment.note.isNotEmpty) payment.note,
                    if (payment.recordedByEmail.isNotEmpty)
                      'by ${payment.recordedByEmail}',
                  ].join(' · '),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: palette.muted,
                    fontSize: 10.5,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'Balance after',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: palette.muted,
                  fontSize: 9.5,
                ),
              ),
              Text(
                formatPeso(payment.balanceAfter),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          if (widget.isAdmin) ...[
            IconButton(
              tooltip: 'Edit payment',
              icon: Icon(
                Icons.edit_outlined,
                size: 18,
                color: theme.colorScheme.primary,
              ),
              onPressed: () => _editPayment(payment),
            ),
            IconButton(
              tooltip: 'Delete payment',
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: palette.danger,
              ),
              onPressed: () => _deletePayment(payment),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _editPayment(PaymentEntry payment) async {
    final controller = TextEditingController(
      text: payment.amount.toStringAsFixed(2),
    );
    final newAmount = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.edit_rounded,
          color: Theme.of(context).colorScheme.primary,
          size: 26,
        ),
        title: const Text('Edit payment'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Payment amount',
            prefixText: '₱ ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(null),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.of(context).pop(double.tryParse(controller.text)),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (newAmount == null || newAmount <= 0 || !mounted) return;
    try {
      await widget.store.updatePayment(customer.id, payment.id, newAmount);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Payment updated.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _deletePayment(PaymentEntry payment) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.delete_outline_rounded,
          color: Theme.of(context).colorScheme.error,
          size: 26,
        ),
        title: const Text('Delete payment'),
        content: Text(
          'Delete the payment of ${formatPeso(payment.amount)}? Totals and '
          'balances will be recalculated.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.store.deletePayment(customer.id, payment.id);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Payment deleted.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  String _formatDateTime(DateTime date) {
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
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';
    return '${months[date.month - 1]} ${date.day}, ${date.year} '
        '$hour:$minute $period';
  }

  Widget _buildRemarksCard(BuildContext context) {
    if (customer.remarks.isEmpty && !_editing) return const SizedBox.shrink();

    final theme = Theme.of(context);

    if (_editing) {
      return SectionCard(
        title: 'Remarks',
        icon: Icons.notes_outlined,
        emphasized: true,
        child: TextField(
          controller: _editRemarksCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Internal notes (optional)',
            alignLabelWithHint: true,
          ),
        ),
      );
    }

    return SectionCard(
      title: 'Remarks',
      icon: Icons.notes_outlined,
      child: Text(
        customer.remarks,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.78),
          fontSize: 13,
          height: 1.6,
        ),
      ),
    );
  }

  Widget _buildArchiveCard(BuildContext context) {
    if (!widget.canManageArchive) return const SizedBox.shrink();
    if (customer.accountStatus != AccountStatus.completed) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    final restoreButton = OutlinedButton.icon(
      onPressed: _confirmRestore,
      icon: const Icon(Icons.restore_rounded, size: 18),
      label: const Text('Restore to active accounts'),
    );
    final deleteButton = ElevatedButton.icon(
      onPressed: _confirmDelete,
      style: ElevatedButton.styleFrom(
        backgroundColor: theme.colorScheme.error,
        foregroundColor: theme.colorScheme.onError,
      ),
      icon: const Icon(Icons.delete_outline_rounded, size: 18),
      label: const Text('Delete permanently'),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: SectionCard(
        title: 'Archived account',
        icon: Icons.inventory_2_outlined,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This account is archived. It can be restored to the active '
              'list, or deleted together with its payment history.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.muted,
                fontSize: 12.5,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth < 460) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      restoreButton,
                      const SizedBox(height: 10),
                      deleteButton,
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(flex: 3, child: restoreButton),
                    const SizedBox(width: 10),
                    Expanded(flex: 2, child: deleteButton),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Asks for permission before an archived account is restored.
  Future<void> _confirmRestore() async {
    final name = customer.name;
    final id = customer.id;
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
          'Are you sure you want to restore $name '
          '($id)? The account will become active again.',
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
          content: Text('$name restored to active accounts'),
          backgroundColor: const Color(0xFF1565C0),
        ),
      );
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  /// Asks for permission before an archived account is deleted for good.
  Future<void> _confirmDelete() async {
    final name = customer.name;
    final id = customer.id;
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
          'Are you sure you want to delete $name '
          '($id)? The record and its payment history will be '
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
    final navigator = GoRouter.of(context);
    final customerId = customer.id;
    final customerName = customer.name;
    try {
      await widget.store.deleteCustomer(customerId);
      messenger.showSnackBar(
        SnackBar(
          content: Text('$customerName deleted permanently'),
          backgroundColor: const Color(0xFFC62828),
        ),
      );
      if (navigator.canPop()) {
        navigator.pop();
      } else {
        navigator.go('/dashboard');
      }
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Widget _buildActions(BuildContext context) {
    // The compact, minimal button style shared by all three actions. The
    // minimum height follows the client's text-size setting.
    final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
    ButtonStyle compactStyle(TextTheme textTheme) => ElevatedButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      minimumSize: Size(0, 36 * scale),
      textStyle: textTheme.labelMedium?.copyWith(
        fontWeight: FontWeight.w600,
        fontSize: 12,
      ),
    );
    final fullyPaid = customer.remainingBalance <= 0;
    final paymentButton = widget.canRecordPayment
        ? ElevatedButton.icon(
            // A settled account has nothing left to pay: the button stays
            // visible but greyed out and cannot be pressed.
            style: compactStyle(Theme.of(context).textTheme),
            onPressed: fullyPaid ? null : _recordPayment,
            icon: const Icon(Icons.payments_rounded, size: 15),
            label: const Text('Record Payment'),
          )
        : null;
    final canRequest =
        widget.canRequestDiscount &&
        !customer.hasPendingDiscountRequest &&
        customer.remainingBalance > 0;
    final discountButton = canRequest
        ? OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: Size(0, 36 * scale),
              textStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
            onPressed: () => _requestDiscount(context),
            icon: const Icon(Icons.percent_rounded, size: 15),
            label: const Text('Request Discount'),
          )
        : null;
    final pendingNotice =
        widget.canRequestDiscount && customer.hasPendingDiscountRequest
        ? OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: Size(0, 36 * scale),
              textStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
            onPressed: null,
            icon: const Icon(Icons.hourglass_top_rounded, size: 15),
            label: const Text('Discount pending'),
          )
        : null;
    final qrButton = widget.canShareQr
        ? OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: Size(0, 36 * scale),
              textStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
            onPressed: () => showCustomerQrDialog(
              context,
              customer: customer,
              store: widget.store,
            ),
            icon: const Icon(Icons.qr_code_2_rounded, size: 15),
            label: const Text('Customer QR'),
          )
        : null;

    final primary = [
      ?paymentButton,
      ?discountButton,
      ?pendingNotice,
      ?qrButton,
    ];

    if (primary.isEmpty) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 520) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final button in primary) ...[
                button,
                const SizedBox(height: 10),
              ],
            ],
          );
        }
        return Row(
          children: [
            for (final button in primary) ...[
              Expanded(flex: 3, child: button),
              const SizedBox(width: 10),
            ],
          ],
        );
      },
    );
  }

  /// Opens the payment page. When a payment is recorded the payment page
  /// pops with `true`, and this profile closes as well so the user returns
  /// straight to the list the profile was opened from.
  Future<void> _recordPayment() async {
    final recorded = await context.push('/customer/${customer.id}/payment');
    if (recorded != true || !mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/dashboard');
    }
  }

  Future<void> _requestDiscount(BuildContext context) async {
    final submitted = await showDiscountRequestDialog(
      context,
      customer: customer,
      store: widget.store,
    );
    if (!submitted || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Discount request sent for admin approval.'),
      ),
    );
  }

  Widget _infoRow(
    BuildContext context,
    IconData icon,
    String label,
    String value,
  ) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: palette.muted),
          const SizedBox(width: 9),
          SizedBox(
            width: 98,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.muted,
                fontSize: 11.5,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w500,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _financeRow(
    BuildContext context,
    String label,
    double amount,
    Color color, {
    bool bold = false,
    String prefix = '',
  }) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: palette.muted,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              prefix == '-' ? '-${formatPeso(amount)}' : formatPeso(amount),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
                fontSize: bold ? 15 : 13,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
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

class _EditItemEntry {
  final TextEditingController nameCtrl;
  final TextEditingController amountCtrl;

  _EditItemEntry({String name = '', String amount = ''})
    : nameCtrl = TextEditingController(text: name),
      amountCtrl = TextEditingController(text: amount);

  void dispose() {
    nameCtrl.dispose();
    amountCtrl.dispose();
  }
}
