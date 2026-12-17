import 'package:flutter/material.dart';

import '../data/customer_store.dart';
import '../models/staff_request.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_state.dart';
import '../widgets/page_header.dart';

/// Admin-only staff accounts page: the shared staff accounts, split into
/// Active and Inactive tabs. Deactivating an account signs that staff
/// member out on their next app start and blocks their data access.
class StaffRequestsScreen extends StatefulWidget {
  final CustomerStore store;

  const StaffRequestsScreen({super.key, required this.store});

  @override
  State<StaffRequestsScreen> createState() => _StaffRequestsScreenState();
}

class _StaffRequestsScreenState extends State<StaffRequestsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  String? _busyUid;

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

  String _displayName(StaffRequest staff) {
    return staff.name.isEmpty ? staff.email : staff.name;
  }

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Staff account updated.')));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<void> _setActive(StaffRequest staff, bool active) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          active ? Icons.verified_outlined : Icons.block_rounded,
          color: active
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.error,
          size: 26,
        ),
        title: Text(
          active ? 'Activate staff account' : 'Deactivate staff account',
        ),
        content: Text(
          active
              ? 'Allow ${_displayName(staff)} to sign in again?'
              : 'Deactivate ${_displayName(staff)}? They will be signed out '
                    'and will not be able to sign in until reactivated.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: active
                ? null
                : ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(active ? 'Activate' : 'Deactivate'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busyUid = staff.uid);
    await _run(() => widget.store.setStaffActive(staff.uid, active));
    if (mounted) setState(() => _busyUid = null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final staff = widget.store.staffList;
    final active = staff.where((s) => s.active).toList();
    final inactive = staff.where((s) => !s.active).toList();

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
                  const PageHeader(icon: Icons.badge_outlined, title: 'Staff'),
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
                        Tab(text: 'Active (${active.length})'),
                        Tab(text: 'Inactive (${inactive.length})'),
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
            children: [
              _buildList(active, inactive: false),
              _buildList(inactive, inactive: true),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildList(List<StaffRequest> staff, {required bool inactive}) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 960),
        child: staff.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Card(
                    child: EmptyState(
                      icon: Icons.groups_2_rounded,
                      title: inactive
                          ? 'No inactive accounts'
                          : 'No active staff accounts',
                      message: inactive
                          ? 'Deactivated staff accounts appear here and '
                                'cannot sign in until reactivated.'
                          : 'Staff accounts created through the register '
                                'screen will appear here.',
                    ),
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.all(20),
                itemCount: staff.length,
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 14),
                itemBuilder: (context, index) =>
                    _buildStaffCard(staff[index], inactive),
              ),
      ),
    );
  }

  Widget _buildStaffCard(StaffRequest staff, bool inactive) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);
    final busy = _busyUid == staff.uid;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: inactive
                    ? palette.muted.withValues(alpha: 0.10)
                    : scheme.primary.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                inactive
                    ? Icons.person_off_outlined
                    : Icons.person_outline_rounded,
                size: 21,
                color: inactive ? palette.muted : scheme.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _displayName(staff),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: inactive
                          ? theme.colorScheme.onSurface.withValues(alpha: 0.6)
                          : scheme.onSurface,
                    ),
                  ),
                  Text(
                    [staff.email, inactive ? 'Inactive' : 'Active'].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: palette.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              onPressed: busy ? null : () => _setActive(staff, inactive),
              icon: busy
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      inactive ? Icons.verified_outlined : Icons.block_rounded,
                      size: 16,
                    ),
              label: Text(inactive ? 'Activate' : 'Deactivate'),
              style: inactive
                  ? null
                  : OutlinedButton.styleFrom(
                      foregroundColor: palette.danger,
                      side: BorderSide(
                        color: palette.danger.withValues(alpha: 0.4),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
