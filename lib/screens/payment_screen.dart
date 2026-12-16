import '../utils/formatters.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/customer.dart';
import '../models/payment_entry.dart';
import '../data/customer_store.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_state.dart';
import '../widgets/page_header.dart';
import '../widgets/section_card.dart';
import '../widgets/status_badge.dart';

class PaymentScreen extends StatefulWidget {
  final Customer? customer;
  final CustomerStore store;
  final bool embedded;
  final bool isAdmin;

  const PaymentScreen({
    super.key,
    this.customer,
    required this.store,
    this.embedded = false,
    this.isAdmin = true,
  });

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  final _amountCtrl = TextEditingController();
  Customer? _selectedCustomer;
  late CustomerStore _store;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _store = widget.store;
    _store.addListener(_onStoreChanged);
    if (widget.customer != null) {
      _selectedCustomer =
          _store.getCustomerById(widget.customer!.id) ?? widget.customer;
    }
  }

  void _onStoreChanged() {
    final selected = _selectedCustomer;
    if (!mounted || selected == null) return;
    final updated = _store.getCustomerById(selected.id);
    if (updated != null && !identical(updated, selected)) {
      setState(() => _selectedCustomer = updated);
    }
  }

  @override
  void dispose() {
    _store.removeListener(_onStoreChanged);
    _amountCtrl.dispose();
    super.dispose();
  }

  void _searchCustomer(String query) {
    if (query.isEmpty) {
      setState(() => _selectedCustomer = null);
      return;
    }
    final results = _store.searchAllCustomers(query);
    if (results.isNotEmpty) {
      setState(() => _selectedCustomer = results.first);
    }
  }

  Future<void> _recordPayment() async {
    if (_selectedCustomer == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a customer first')),
      );
      return;
    }

    final amountText = _amountCtrl.text.trim();
    final amount = double.tryParse(amountText);
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid payment amount')),
      );
      return;
    }

    final remaining = _selectedCustomer!.remainingBalance;
    if (amount > remaining) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.fixed,
          content: Text(
            'Amount exceeds remaining balance (${formatPeso(remaining)})',
          ),
          backgroundColor: const Color(0xFFC62828),
        ),
      );
      return;
    }

    setState(() => _isProcessing = true);

    try {
      final isFull = amount >= (_selectedCustomer!.remainingBalance);
      if (widget.isAdmin) {
        await _store.recordPayment(_selectedCustomer!.id, amount);
      } else {
        await _store.requestPayment(_selectedCustomer!.id, amount);
      }
      final updated = _store.getCustomerById(_selectedCustomer!.id);
      if (!mounted) return;
      setState(() {
        _selectedCustomer = updated ?? _selectedCustomer;
        _amountCtrl.clear();
        _isProcessing = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.fixed,
          content: Text(
            widget.isAdmin
                ? 'Payment of ${formatPeso(amount)} recorded successfully!'
                : 'Your ${isFull ? 'full' : 'partial'} payment of '
                      '${formatPeso(amount)} was sent for admin approval.',
          ),
          backgroundColor: const Color(0xFF2E7D32),
        ),
      );
      // When the page was opened from a customer profile, close it right
      // away and return to the page behind the profile. The standalone
      // Process Payment page stays open.
      if (widget.customer != null && mounted && context.canPop()) {
        context.pop(true);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PageHeader(
                icon: Icons.payments_rounded,
                title: 'Process Payment',
              ),
              const SizedBox(height: 20),
              if (widget.customer == null) _buildSearchCard(),
              if (widget.customer == null) const SizedBox(height: 16),
              if (_selectedCustomer != null)
                // Wide screens: the customer on the left, the payment form
                // on the right. Narrow screens stack them.
                LayoutBuilder(
                  builder: (context, constraints) {
                    final form = _buildPaymentForm();
                    final card = _buildCustomerCard();
                    if (constraints.maxWidth < 760) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [card, const SizedBox(height: 16), form],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: card),
                        const SizedBox(width: 16),
                        Expanded(child: form),
                      ],
                    );
                  },
                )
              else if (widget.customer == null)
                Card(
                  child: EmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'No account selected',
                    message:
                        'Search for a customer above to view their balance and record a payment.',
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    if (!widget.embedded) {
      return Scaffold(
        appBar: AppBar(title: const Text('Payment')),
        body: content,
      );
    }
    return content;
  }

  Widget _buildSearchCard() {
    final theme = Theme.of(context);

    return SectionCard(
      title: 'Find Customer',
      icon: Icons.search_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            style: theme.textTheme.bodyMedium,
            decoration: const InputDecoration(
              hintText: 'Search by name, contact number, or ID...',
              prefixIcon: Icon(Icons.search_rounded, size: 20),
            ),
            onChanged: _searchCustomer,
          ),
          const SizedBox(height: 8),
          Text(
            'The first matching account is selected automatically.',
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppPalette.of(context).muted,
              fontSize: 10.5,
              fontWeight: FontWeight.w400,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomerCard() {
    final palette = AppPalette.of(context);
    final c = _selectedCustomer!;
    final total = c.totalDue;
    final progress = total <= 0 ? 1.0 : (c.amountPaid / total).clamp(0.0, 1.0);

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
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
                ),
                child: const Icon(
                  Icons.person_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Text(
                      c.id,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 11,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
              CustomerStatusBadge(
                customer: c,
                onGradient: true,
                awaitingApproval: _store.pendingApprovalCustomerIds.contains(
                  c.id,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: Colors.white.withValues(alpha: 0.18)),
          const SizedBox(height: 14),
          _financeInfoRow('Package', c.package),
          const SizedBox(height: 7),
          _financeInfoRow('Package cost', formatPeso(c.totalPackageCost)),
          if (c.approvedDiscount > 0) ...[
            const SizedBox(height: 7),
            _financeInfoRow('Discount', '-${formatPeso(c.approvedDiscount)}'),
          ],
          const SizedBox(height: 7),
          _financeInfoRow('Total due', formatPeso(c.totalDue)),
          const SizedBox(height: 7),
          _financeInfoRow('Amount paid', formatPeso(c.amountPaid)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Payment progress',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.78),
                    fontSize: 10.5,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${(progress * 100).toStringAsFixed(0)}%',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 7,
              backgroundColor: Colors.white.withValues(alpha: 0.16),
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Remaining balance',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.8),
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  formatPeso(c.remainingBalance),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 17,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// The payments already recorded for this account, newest first, shown
  /// above the amount field so the date of every partial payment is visible
  /// while recording the next one.
  Widget _buildPaymentHistory(
    String customerId,
    ThemeData theme,
    AppPalette palette,
  ) {
    return StreamBuilder<List<PaymentEntry>>(
      stream: widget.store.watchPayments(customerId),
      builder: (context, snapshot) {
        final payments = snapshot.data ?? const <PaymentEntry>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Payment history',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            if (payments.isEmpty)
              Text(
                'No payments recorded yet.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.muted,
                ),
              )
            else
              for (final payment in payments)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Icon(
                        Icons.payments_rounded,
                        size: 16,
                        color: palette.success,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          formatPeso(payment.amount),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (payment.recordedAt != null)
                        Text(
                          _formatDate(payment.recordedAt!),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: palette.muted,
                            fontSize: 10.5,
                          ),
                        ),
                    ],
                  ),
                ),
          ],
        );
      },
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

  Widget _buildPaymentForm() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);
    final c = _selectedCustomer!;

    return SectionCard(
      title: 'Record Payment',
      icon: Icons.account_balance_wallet_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildPaymentHistory(c.id, theme, palette),
          const SizedBox(height: 14),
          TextField(
            controller: _amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _recordPayment(),
            style: theme.textTheme.bodyMedium,
            decoration: InputDecoration(
              labelText: 'Payment Amount',
              // The peso sign, vertically centred in the field so it lines
              // up with the amount being typed.
              prefixIcon: const SizedBox(
                width: 44,
                child: Center(
                  child: Text(
                    '₱',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      height: 1.0,
                    ),
                  ),
                ),
              ),
              hintText: 'Enter amount to pay',
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 14, color: palette.muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Remaining balance: ${formatPeso(c.remainingBalance)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: palette.muted,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _isProcessing || c.remainingBalance <= 0
                  ? null
                  : _recordPayment,
              icon: _isProcessing
                  ? SizedBox(
                      height: 17,
                      width: 17,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: scheme.onPrimary,
                      ),
                    )
                  : const Icon(Icons.check_circle_outline_rounded, size: 19),
              label: Text(
                c.remainingBalance <= 0
                    ? 'Paid'
                    : widget.isAdmin
                    ? 'Record Payment'
                    : 'Send for Approval',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _financeInfoRow(String label, String value) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 12,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            textAlign: TextAlign.right,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
            ),
          ),
        ),
      ],
    );
  }
}
