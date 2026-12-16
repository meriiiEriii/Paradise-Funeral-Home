import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../auth/app_user.dart';
import '../data/customer_store.dart';
import '../models/app_notification.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_state.dart';

class NotificationsScreen extends StatefulWidget {
  final CustomerStore store;
  final AppUser user;

  const NotificationsScreen({
    super.key,
    required this.store,
    required this.user,
  });

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  /// How many notifications each tab currently shows; "See previous
  /// notifications" grows these by [pageSize].
  static const int pageSize = 20;
  int _unreadLimit = pageSize;
  int _readLimit = pageSize;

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

  List<AppNotification> get _visible =>
      widget.store.notificationsFor(widget.user);

  Future<void> _setRead(AppNotification notification, bool read) async {
    final isRead = notification.isReadBy(widget.user);
    try {
      if (read && !isRead) {
        await widget.store.markNotificationRead(
          notification.id,
          widget.user.uid,
        );
      } else if (!read && isRead) {
        await widget.store.markNotificationUnread(
          notification.id,
          widget.user.uid,
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update the notification: $error')),
      );
    }
  }

  Future<void> _markAllRead() async {
    for (final notification in _visible) {
      if (!notification.isReadBy(widget.user)) {
        await widget.store.markNotificationRead(
          notification.id,
          widget.user.uid,
        );
      }
    }
  }

  void _markReadQuietly(AppNotification notification) {
    if (!notification.isReadBy(widget.user)) {
      widget.store
          .markNotificationRead(notification.id, widget.user.uid)
          .catchError((_) {});
    }
  }

  /// Navigates to [location] unless a page for it is already on the
  /// navigation stack.
  ///
  /// go_router derives every page key from the matched path, so pushing a
  /// route that is already open (for example tapping a staff notification
  /// while the Staff page sits beneath the Notifications screen) crashes with
  /// "keyReservation.contains(key)". In that case the Notifications screen is
  /// simply popped, revealing the page that is already open.
  void _pushUnique(String location) {
    final config = GoRouter.of(context).routerDelegate.currentConfiguration;
    final alreadyOpen = config.matches.any(
      (match) => match.matchedLocation == location,
    );
    if (alreadyOpen) {
      if (context.canPop()) context.pop();
      return;
    }
    context.push(location);
  }

  /// Staff registration notifications go straight to the Staff page.
  ///
  /// Uses [GoRouter.go] rather than [GoRouter.push]: replacing the stack can
  /// never produce duplicate page keys, no matter what is underneath.
  void _openStaffRequest(AppNotification notification) {
    _markReadQuietly(notification);
    context.go('/staff-requests');
  }

  /// Discount request notifications go straight to the Discount Approvals
  /// page, where the request can be reviewed and approved or rejected.
  void _openApprovals(AppNotification notification) {
    _markReadQuietly(notification);
    context.go('/approvals');
  }

  /// Fully paid accounts go straight to the Paid tab for review.
  void _openPaid(AppNotification notification) {
    _markReadQuietly(notification);
    context.go('/paid');
  }

  /// New-customer announcements and discount/payment decision results open
  /// the customer's profile directly - for admin and staff alike.
  void _openCustomer(AppNotification notification) {
    _markReadQuietly(notification);
    if (widget.store.getCustomerById(notification.customerId) != null) {
      _pushUnique('/customer/${notification.customerId}');
    }
  }

  Future<void> _delete(AppNotification notification) async {
    try {
      await widget.store.deleteNotification(notification.id);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete the notification: $error')),
      );
    }
  }

  Future<void> _deleteAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.delete_sweep_rounded,
          color: Theme.of(context).colorScheme.error,
          size: 26,
        ),
        title: const Text('Delete all notifications'),
        content: const Text(
          'Remove every notification you can see - both unread and read? '
          'This cannot be undone.',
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
            child: const Text('Delete all'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.store.deleteAllNotifications(widget.user);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    final unreadList = _visible
        .where((notification) => !notification.isReadBy(widget.user))
        .toList();
    final readList = _visible
        .where((notification) => notification.isReadBy(widget.user))
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (unreadList.isNotEmpty)
            TextButton.icon(
              onPressed: _markAllRead,
              icon: const Icon(Icons.done_all_rounded, size: 18),
              label: const Text('Mark all read'),
            ),
          if (_visible.isNotEmpty)
            TextButton.icon(
              onPressed: _deleteAll,
              icon: const Icon(Icons.delete_sweep_rounded, size: 18),
              label: const Text('Delete all'),
            ),
          const SizedBox(width: 8),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: 'Unread (${unreadList.length})'),
            Tab(text: 'Read (${readList.length})'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildList(
            unreadList,
            limit: _unreadLimit,
            onSeePrevious: () => setState(() => _unreadLimit += pageSize),
            icon: Icons.notifications_none_rounded,
            title: 'You are all caught up',
            message:
                'New discount requests, staff registrations, and account '
                'updates will appear here.',
          ),
          _buildList(
            readList,
            limit: _readLimit,
            onSeePrevious: () => setState(() => _readLimit += pageSize),
            icon: Icons.done_all_rounded,
            title: 'No read notifications',
            message: 'Notifications you have read will be kept here.',
          ),
        ],
      ),
    );
  }

  Widget _buildList(
    List<AppNotification> notifications, {
    required int limit,
    required VoidCallback onSeePrevious,
    required IconData icon,
    required String title,
    required String message,
  }) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: notifications.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(20),
                child: Card(
                  child: EmptyState(icon: icon, title: title, message: message),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                // The latest notifications first, pageSize at a time.
                itemCount:
                    (notifications.length > limit
                        ? limit
                        : notifications.length) +
                    (notifications.length > limit ? 1 : 0),
                separatorBuilder: (context, index) =>
                    const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  if (index >= limit || index >= notifications.length) {
                    return Center(
                      child: TextButton.icon(
                        onPressed: onSeePrevious,
                        icon: const Icon(Icons.expand_more_rounded, size: 18),
                        label: const Text('See previous notifications'),
                      ),
                    );
                  }
                  final notification = notifications[index];
                  return _buildTile(notification);
                },
              ),
      ),
    );
  }

  Widget _buildTile(AppNotification notification) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final palette = AppPalette.of(context);
    final unread = !notification.isReadBy(widget.user);
    final config = _iconConfig(notification.type, palette);

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openTarget(notification),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: config.color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(config.icon, size: 19, color: config.color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                notification.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: unread
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ),
                            if (unread)
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: scheme.primary,
                                  shape: BoxShape.circle,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          notification.message,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: palette.muted,
                            fontSize: 12,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _formatDateTime(notification.createdAt),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: palette.muted,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  PopupMenuButton<String>(
                    tooltip: 'Notification options',
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.more_vert_rounded,
                      size: 18,
                      color: palette.muted,
                    ),
                    onSelected: (value) {
                      if (value == 'toggle') {
                        _setRead(notification, unread);
                      } else if (value == 'delete') {
                        _delete(notification);
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'toggle',
                        child: Row(
                          children: [
                            Icon(
                              unread
                                  ? Icons.done_rounded
                                  : Icons.mark_email_unread_rounded,
                              size: 17,
                            ),
                            const SizedBox(width: 10),
                            Text(unread ? 'Mark as read' : 'Mark as unread'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete_outline_rounded, size: 17),
                            SizedBox(width: 10),
                            Text('Delete'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Every notification type navigates straight to its destination page -
  /// the same behavior in the admin and staff roles.
  void _openTarget(AppNotification notification) {
    switch (notification.type) {
      case AppNotificationType.staffRegistered:
        _openStaffRequest(notification);
        break;
      case AppNotificationType.discountRequested:
      case AppNotificationType.paymentRequested:
        _openApprovals(notification);
        break;
      case AppNotificationType.paymentCompleted:
        _openPaid(notification);
        break;
      case AppNotificationType.discountApproved:
      case AppNotificationType.discountRejected:
      case AppNotificationType.paymentApproved:
      case AppNotificationType.paymentRejected:
      case AppNotificationType.customerAdded:
      case AppNotificationType.customerOverdue:
        _openCustomer(notification);
        break;
    }
  }

  _NotificationIcon _iconConfig(AppNotificationType type, AppPalette palette) {
    switch (type) {
      case AppNotificationType.discountRequested:
        return _NotificationIcon(Icons.percent_rounded, palette.warning);
      case AppNotificationType.discountApproved:
        return _NotificationIcon(Icons.verified_outlined, palette.success);
      case AppNotificationType.discountRejected:
        return _NotificationIcon(Icons.cancel_outlined, palette.danger);
      case AppNotificationType.paymentCompleted:
        return _NotificationIcon(Icons.task_alt_rounded, palette.success);
      case AppNotificationType.paymentRequested:
        return _NotificationIcon(Icons.payments_rounded, palette.warning);
      case AppNotificationType.paymentApproved:
        return _NotificationIcon(Icons.verified_outlined, palette.success);
      case AppNotificationType.paymentRejected:
        return _NotificationIcon(Icons.cancel_outlined, palette.danger);
      case AppNotificationType.staffRegistered:
        return _NotificationIcon(
          Icons.person_add_alt_1_rounded,
          palette.warning,
        );
      case AppNotificationType.customerAdded:
        return _NotificationIcon(Icons.group_add_rounded, palette.accent);
      case AppNotificationType.customerOverdue:
        return _NotificationIcon(Icons.warning_amber_rounded, palette.danger);
    }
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

class _NotificationIcon {
  final IconData icon;
  final Color color;

  _NotificationIcon(this.icon, this.color);
}
