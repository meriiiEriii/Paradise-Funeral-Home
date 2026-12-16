import '../utils/formatters.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../models/customer.dart';
import '../data/customer_store.dart';
import '../models/payment_entry.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_state.dart';
import '../widgets/page_header.dart';
import '../widgets/status_badge.dart';

/// Accounts whose due date has passed and that still owe a balance.
///
/// The list mirrors the Paid Accounts tab: one compact row per account and
/// the full details live on their own page.
class DelayedAccountsScreen extends StatefulWidget {
  final CustomerStore store;
  final bool canEdit;

  const DelayedAccountsScreen({
    super.key,
    required this.store,
    this.canEdit = false,
  });

  @override
  State<DelayedAccountsScreen> createState() => _DelayedAccountsScreenState();
}

class _DelayedAccountsScreenState extends State<DelayedAccountsScreen> {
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final delayed = widget.store.delayedCustomers;
    final palette = AppPalette.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        kContentGutter,
        20,
        kContentGutter,
        28,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Full width, so the delayed capsule hugs the very right.
              SizedBox(
                width: double.infinity,
                child: PageHeader(
                  icon: Icons.warning_amber_rounded,
                  title: 'Delayed Accounts',
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: palette.danger.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: palette.danger.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Text(
                      '${delayed.length} delayed',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: palette.danger,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              if (delayed.isEmpty)
                Card(
                  child: EmptyState(
                    icon: Icons.check_circle_outline_rounded,
                    title: 'No delayed accounts',
                    message:
                        'Every monitored account is currently in good standing. Accounts that pass their due date appear here automatically.',
                  ),
                )
              else
                for (final customer in delayed) ...[
                  _buildDelayedRow(customer),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDelayedRow(Customer customer) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => context.push('/delayed/${customer.id}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 360;
              final identity = Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: palette.dangerSoft,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: palette.danger.withValues(alpha: 0.18),
                      ),
                    ),
                    child: Icon(
                      Icons.person_rounded,
                      color: palette.danger,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          customer.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          customer.id,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: palette.muted,
                            fontSize: 10,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
              final summary = Column(
                crossAxisAlignment: narrow
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.end,
                children: [
                  Text(
                    formatPeso(customer.remainingBalance),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: palette.danger,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${customer.daysPastDue} day(s) past due',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: palette.muted,
                      fontSize: 10,
                    ),
                  ),
                ],
              );
              final chevron = Icon(
                Icons.chevron_right_rounded,
                color: palette.muted,
              );

              if (narrow) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: identity),
                        const SizedBox(width: 8),
                        chevron,
                      ],
                    ),
                    const SizedBox(height: 10),
                    summary,
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: identity),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 170),
                    child: summary,
                  ),
                  const SizedBox(width: 8),
                  chevron,
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Detail page for one delayed account: the full information, the payment
/// history, and the administrator's restore action.
class DelayedAccountDetailScreen extends StatefulWidget {
  final CustomerStore store;
  final String customerId;
  final bool canEdit;

  const DelayedAccountDetailScreen({
    super.key,
    required this.store,
    required this.customerId,
    this.canEdit = false,
  });

  @override
  State<DelayedAccountDetailScreen> createState() =>
      _DelayedAccountDetailScreenState();
}

class _DelayedAccountDetailScreenState
    extends State<DelayedAccountDetailScreen> {
  bool _restoring = false;

  Customer? get _customer => widget.store.getCustomerById(widget.customerId);

  @override
  Widget build(BuildContext context) {
    final customer = _customer;
    if (customer == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Delayed Account')),
        body: const EmptyState(
          icon: Icons.person_off_outlined,
          title: 'Account not found',
          message: 'This account may have been settled or removed already.',
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Delayed Account'),
        actions: [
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
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildSummary(context, customer),
                const SizedBox(height: 16),
                _buildInfo(context, customer),
                const SizedBox(height: 16),
                _buildPaymentHistory(context, customer),
                if (widget.canEdit) ...[
                  const SizedBox(height: 20),
                  _buildRestoreAction(context, customer),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummary(BuildContext context, Customer customer) {
    final palette = AppPalette.of(context);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [palette.heroStart, palette.heroEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            customer.name,
            style: const TextStyle(
              fontFamily: 'Lora',
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            customer.id,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.82),
              fontSize: 11,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 18,
            runSpacing: 10,
            children: [
              _summaryStat(
                context,
                'BALANCE',
                formatPeso(customer.remainingBalance),
              ),
              _summaryStat(context, 'DAYS PAST DUE', '${customer.daysPastDue}'),
              _summaryStat(context, 'TOTAL DUE', formatPeso(customer.totalDue)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 16,
                color: Colors.white.withValues(alpha: 0.9),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Past due — follow up with the family or restore the account '
                  'once it is settled.',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 12,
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

  Widget _summaryStat(BuildContext context, String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.72),
            fontSize: 9.5,
            letterSpacing: 0.8,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _buildInfo(BuildContext context, Customer customer) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    Widget row(String label, String value) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 120,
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
                value.isEmpty ? '—' : value,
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

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Account details',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            row('Address', customer.address),
            row('Contact', customer.contactNumber),
            row('Package', customer.package),
            row('Package cost', formatPeso(customer.totalPackageCost)),
            row('Amount paid', formatPeso(customer.amountPaid)),
            row('Balance', formatPeso(customer.remainingBalance)),
            row('Due date', _formatDate(customer.dueDate)),
            if (customer.remarks.isNotEmpty) row('Remarks', customer.remarks),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentHistory(BuildContext context, Customer customer) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Payment history',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            StreamBuilder<List<PaymentEntry>>(
              stream: widget.store.watchPayments(customer.id),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 14),
                    child: Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  );
                }
                final payments = snapshot.data ?? const <PaymentEntry>[];
                if (payments.isEmpty) {
                  return Text(
                    'No payment records found for this account.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: palette.muted,
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final payment in payments)
                      Padding(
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
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRestoreAction(BuildContext context, Customer customer) {
    return SizedBox(
      height: 50,
      child: ElevatedButton.icon(
        onPressed: _restoring ? null : () => _restore(customer),
        icon: _restoring
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.restore_rounded, size: 19),
        label: Text(_restoring ? 'Restoring...' : 'Restore to active accounts'),
      ),
    );
  }

  Future<void> _restore(Customer customer) async {
    setState(() => _restoring = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.store.restoreToActive(customer);
      messenger.showSnackBar(
        SnackBar(
          content: Text('${customer.name} restored to active accounts'),
          backgroundColor: const Color(0xFF1565C0),
        ),
      );
      if (!mounted) return;
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/delayed');
      }
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _restoring = false);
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

  String _formatDateTime(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';
    return '${_formatDate(date)} · $hour:$minute $period';
  }
}
