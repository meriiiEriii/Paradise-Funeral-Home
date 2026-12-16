import '../utils/formatters.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../auth/app_user.dart';
import '../models/customer.dart';
import '../data/customer_store.dart';
import '../models/payment_request.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_state.dart';

/// Detail page for one staff partial payment request: the request's
/// details and the admin's Approve / Reject actions.
class PaymentRequestDetailScreen extends StatefulWidget {
  final CustomerStore store;
  final AppUser user;
  final String requestId;

  const PaymentRequestDetailScreen({
    super.key,
    required this.store,
    required this.user,
    required this.requestId,
  });

  @override
  State<PaymentRequestDetailScreen> createState() =>
      _PaymentRequestDetailScreenState();
}

class _PaymentRequestDetailScreenState
    extends State<PaymentRequestDetailScreen> {
  bool _busy = false;

  PaymentRequest? get _request {
    for (final request in widget.store.pendingPaymentRequests) {
      if (request.id == widget.requestId) return request;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final request = _request;
    if (request == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Partial Payment')),
        body: const EmptyState(
          icon: Icons.payments_rounded,
          title: 'Request not found',
          message: 'This payment request may already have been reviewed.',
        ),
      );
    }
    final customer = widget.store.getCustomerById(request.customerId);
    final isAdmin = widget.user.isAdmin;

    return Scaffold(
      appBar: AppBar(title: const Text('Partial Payment Review')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Wide screens: the summary and the request details side by
                // side, the decision buttons below on the right.
                LayoutBuilder(
                  builder: (context, constraints) {
                    final summary = _buildSummary(context, request, customer);
                    final details = _buildDetails(context, request, customer);
                    if (constraints.maxWidth < 700) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          summary,
                          const SizedBox(height: 16),
                          details,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: summary),
                        const SizedBox(width: 16),
                        Expanded(child: details),
                      ],
                    );
                  },
                ),
                if (isAdmin) ...[
                  const SizedBox(height: 20),
                  Align(
                    alignment: Alignment.centerRight,
                    child: SizedBox(
                      width: 360,
                      child: _buildActions(context, request),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSummary(
    BuildContext context,
    PaymentRequest request,
    Customer? customer,
  ) {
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
            request.customerName.isEmpty
                ? request.customerId
                : request.customerName,
            style: const TextStyle(
              fontFamily: 'Lora',
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            request.customerId,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.82),
              fontSize: 11,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            formatPeso(request.amount),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Partial payment, waiting for approval',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (customer != null) ...[
            const SizedBox(height: 12),
            Text(
              'Balance after approval: ${formatPeso(customer.remainingBalance - request.amount)}',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.9),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDetails(
    BuildContext context,
    PaymentRequest request,
    Customer? customer,
  ) {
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
              'Request details',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            row(
              'Requested by',
              request.requestedByEmail.isEmpty
                  ? 'Staff'
                  : request.requestedByEmail,
            ),
            row('Requested at', _formatDateTime(request.requestedAt)),
            if (customer != null) ...[
              row('Package', customer.package),
              row('Total due', formatPeso(customer.totalDue)),
              row('Paid so far', formatPeso(customer.amountPaid)),
              row('Balance', formatPeso(customer.remainingBalance)),
            ],
            if (request.note.isNotEmpty) row('Note', request.note),
          ],
        ),
      ),
    );
  }

  Widget _buildActions(BuildContext context, PaymentRequest request) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 48,
          child: ElevatedButton.icon(
            onPressed: _busy ? null : () => _approve(request),
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded, size: 19),
            label: const Text('Approve partial payment'),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 48,
          child: OutlinedButton.icon(
            onPressed: _busy ? null : () => _reject(request),
            icon: const Icon(Icons.close_rounded, size: 19),
            label: const Text('Reject request'),
          ),
        ),
      ],
    );
  }

  Future<void> _approve(PaymentRequest request) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.payments_rounded,
          color: Theme.of(context).colorScheme.primary,
          size: 26,
        ),
        title: const Text('Approve payment'),
        content: Text(
          'Record a partial payment of ${formatPeso(request.amount)} for '
          '${request.customerName} (${request.customerId})?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Approve'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy = true);
    try {
      await widget.store.approvePaymentRequest(request.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Partial payment recorded.')),
      );
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/payments');
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject(PaymentRequest request) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.cancel_outlined,
          color: Theme.of(context).colorScheme.error,
          size: 26,
        ),
        title: const Text('Reject payment'),
        content: Text(
          'Reject the partial payment of ${formatPeso(request.amount)} for '
          '${request.customerName}?',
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
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy = true);
    try {
      await widget.store.rejectPaymentRequest(request.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payment request rejected.')),
      );
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/payments');
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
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
    return '${months[date.month - 1]} ${date.day}, $hour:$minute $period';
  }
}
