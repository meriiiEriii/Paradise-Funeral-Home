import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../data/customer_store.dart';
import '../models/discount_request.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/empty_state.dart';
import '../widgets/page_header.dart';

class ApprovalsScreen extends StatefulWidget {
  final CustomerStore store;

  const ApprovalsScreen({super.key, required this.store});

  @override
  State<ApprovalsScreen> createState() => _ApprovalsScreenState();
}

class _ApprovalsScreenState extends State<ApprovalsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _busy = false;

  /// The request and the history row whose details are expanded; only one
  /// row per tab is open at a time.
  String? _expandedRequestId;
  String? _expandedHistoryId;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    widget.store.addListener(_onStoreChanged);
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    _tabs.dispose();
    super.dispose();
  }

  List<DiscountRequest> get _history {
    final reviewed = widget.store.discountRequests
        .where((request) => !request.isPending)
        .toList();
    reviewed.sort(
      (a, b) => (b.reviewedAt ?? b.requestedAt).compareTo(
        a.reviewedAt ?? a.requestedAt,
      ),
    );
    return reviewed;
  }

  Future<void> _approve(DiscountRequest request) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.verified_outlined, size: 26),
        title: const Text('Approve discount'),
        content: Text(
          'Apply a formatPeso(request.amount) discount to '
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
    await _run(() => widget.store.approveDiscountRequest(request.id));
  }

  Future<void> _reject(DiscountRequest request) async {
    final controller = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.cancel_outlined, size: 26),
        title: const Text('Reject discount'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Reject the formatPeso(request.amount) request for '
              '${request.customerName}?',
            ),
            const SizedBox(height: 14),
            TextField(
              controller: controller,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'Tell the staff why it was rejected',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(null),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (note == null) return;
    await _run(
      () => widget.store.rejectDiscountRequest(request.id, note: note),
    );
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Discount request updated.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final requests = widget.store.pendingDiscountRequests;
    final history = _history;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const PageHeader(
                    icon: Icons.approval_outlined,
                    title: 'Discount Approvals',
                  ),
                  const SizedBox(height: 16),
                  Container(
                    decoration: BoxDecoration(
                      color: palette.surfaceAlt,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: palette.border),
                    ),
                    child: TabBar(
                      controller: _tabs,
                      indicatorSize: TabBarIndicatorSize.tab,
                      indicator: BoxDecoration(
                        color: theme.colorScheme.primary,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      labelColor: theme.colorScheme.onPrimary,
                      unselectedLabelColor: theme.colorScheme.onSurface
                          .withValues(alpha: 0.75),
                      dividerColor: Colors.transparent,
                      tabs: [
                        Tab(text: 'Requests (${requests.length})'),
                        Tab(text: 'Discount History (${history.length})'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [_buildRequests(requests), _buildHistory(history)],
          ),
        ),
      ],
    );
  }

  Widget _buildRequests(List<DiscountRequest> requests) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: requests.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Card(
                    child: EmptyState(
                      icon: Icons.task_alt_rounded,
                      title: 'No pending requests',
                      message:
                          'When staff request a discount, it will appear here for your review.',
                      action: TextButton.icon(
                        onPressed: () => context.go('/dashboard'),
                        icon: const Icon(Icons.arrow_back_rounded, size: 18),
                        label: const Text('Back to dashboard'),
                      ),
                    ),
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.all(20),
                itemCount: requests.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 14),
                itemBuilder: (context, index) =>
                    _buildRequestRow(requests[index]),
              ),
      ),
    );
  }

  Widget _buildHistory(List<DiscountRequest> history) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: history.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(20),
                children: const [
                  Card(
                    child: EmptyState(
                      icon: Icons.history_rounded,
                      title: 'No reviewed requests yet',
                      message:
                          'Approved and rejected discount requests will be kept here with their details.',
                    ),
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.all(20),
                itemCount: history.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 14),
                itemBuilder: (context, index) =>
                    _buildHistoryRow(history[index]),
              ),
      ),
    );
  }

  /// One pending request as a compact list row; tapping it expands the
  /// reason, the requester, and the decision buttons. Only one row is
  /// open at a time.
  Widget _buildRequestRow(DiscountRequest request) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);
    final expanded = _expandedRequestId == request.id;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() {
          _expandedRequestId = expanded ? null : request.id;
        }),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.09),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.percent_rounded,
                      size: 17,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          request.customerName.isEmpty
                              ? request.customerId
                              : request.customerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          request.customerId,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: palette.muted,
                            fontSize: 9.5,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: palette.warning.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: palette.warning.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Text(
                      formatPeso(request.amount),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: palette.warning,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 160),
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 19,
                      color: palette.muted,
                    ),
                  ),
                ],
              ),
              if (expanded) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: palette.surfaceAlt,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: palette.border),
                  ),
                  child: Text(
                    request.reason,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(
                      Icons.person_outline_rounded,
                      size: 13,
                      color: palette.muted,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        request.requestedByEmail.isEmpty
                            ? 'Requested by staff'
                            : 'Requested by ${request.requestedByEmail}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: palette.muted,
                          fontSize: 10.5,
                        ),
                      ),
                    ),
                    Text(
                      _formatDateTime(request.requestedAt),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: palette.muted,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => _reject(request),
                      icon: const Icon(Icons.close_rounded, size: 16),
                      label: const Text('Reject'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.danger,
                      ),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton.icon(
                      onPressed: _busy ? null : () => _approve(request),
                      icon: const Icon(Icons.check_rounded, size: 16),
                      label: const Text('Approve'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// One reviewed request as a compact list row; tapping it expands the
  /// full details. Only one row is open at a time.
  Widget _buildHistoryRow(DiscountRequest request) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final approved = request.status == DiscountRequestStatus.approved;
    final statusColor = approved ? palette.success : palette.danger;
    final expanded = _expandedHistoryId == request.id;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() {
          _expandedHistoryId = expanded ? null : request.id;
        }),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      approved
                          ? Icons.verified_outlined
                          : Icons.cancel_outlined,
                      size: 17,
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          request.customerName.isEmpty
                              ? request.customerId
                              : request.customerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          [
                            request.customerId,
                            if (request.reviewedAt != null)
                              _formatDateTime(request.reviewedAt!),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: palette.muted,
                            fontSize: 9.5,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Text(
                      request.status.label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: statusColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 10,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 160),
                    child: Icon(
                      Icons.expand_more_rounded,
                      size: 19,
                      color: palette.muted,
                    ),
                  ),
                ],
              ),
              if (expanded) ...[
                const SizedBox(height: 12),
                _historyRow(context, 'Amount', formatPeso(request.amount)),
                _historyRow(context, 'Reason', request.reason),
                _historyRow(
                  context,
                  'Date requested',
                  _formatDateTime(request.requestedAt),
                ),
                if (request.reviewedAt != null)
                  _historyRow(
                    context,
                    approved ? 'Date approved' : 'Date rejected',
                    _formatDateTime(request.reviewedAt!),
                  ),
                if (request.requestedByEmail.isNotEmpty)
                  _historyRow(
                    context,
                    'Requested by',
                    request.requestedByEmail,
                  ),
                if (request.reviewedByEmail != null &&
                    request.reviewedByEmail!.isNotEmpty)
                  _historyRow(context, 'Reviewed by', request.reviewedByEmail!),
                if (request.reviewNote.isNotEmpty)
                  _historyRow(context, 'Note', request.reviewNote),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _historyRow(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 118,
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

  String _formatDateTime(DateTime date) {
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
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';
    return '${months[date.month - 1]} ${date.day}, $hour:$minute $period';
  }
}
