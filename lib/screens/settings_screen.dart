import 'package:flutter/material.dart';

import '../auth/app_user.dart';
import '../data/app_preferences.dart';
import '../data/customer_store.dart';
import '../models/overdue_reminder.dart';
import '../theme/app_theme.dart';
import '../widgets/app_logo.dart';
import '../widgets/page_header.dart';

/// Working settings page: account details, appearance, notifications,
/// system data, about, and sign out.
class SettingsScreen extends StatefulWidget {
  final AppUser user;
  final CustomerStore store;
  final AppPreferences? preferences;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onSetThemeMode;
  final double textScale;
  final ValueChanged<double> onTextScaleChanged;
  final VoidCallback onSignOut;

  const SettingsScreen({
    super.key,
    required this.user,
    required this.store,
    this.preferences,
    required this.themeMode,
    required this.onSetThemeMode,
    required this.textScale,
    required this.onTextScaleChanged,
    required this.onSignOut,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  /// The slider's live position; the app-wide scale follows on release.
  double _textScaleDraft = 1.15;
  late bool _emailNotifications;
  late bool _inAppNotifications;
  late final List<OverdueReminderDay> _reminderDays;
  late final List<TextEditingController> _reminderCtrls;
  final _newReminderCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _textScaleDraft = widget.textScale;
    _emailNotifications = widget.preferences?.loadEmailNotifications() ?? true;
    _inAppNotifications = widget.preferences?.loadInAppNotifications() ?? true;
    final stored = widget.store.reminderConfig.days.isNotEmpty
        ? widget.store.reminderConfig.days
        : OverdueReminderConfig.defaults.days;
    _reminderDays = [...stored];
    _reminderCtrls = [
      for (final day in _reminderDays)
        TextEditingController(text: day.day.toString()),
    ];
  }

  @override
  void dispose() {
    for (final controller in _reminderCtrls) {
      controller.dispose();
    }
    _newReminderCtrl.dispose();
    super.dispose();
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.logout_rounded,
          color: Theme.of(context).colorScheme.error,
          size: 28,
        ),
        title: const Text('Logout'),
        content: const Text(
          'Are you sure you want to logout of the management console?',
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
            child: const Text('Logout'),
          ),
        ],
      ),
    );
    if (confirmed == true) widget.onSignOut();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final scheme = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      child: Center(
        child: ResponsiveWidth(
          maxCap: kSettingsContentCap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const PageHeader(
                icon: Icons.settings_outlined,
                title: 'Settings',
              ),
              const SizedBox(height: 20),
              _sectionCard(
                context,
                icon: Icons.person_outline_rounded,
                title: 'Account',
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: palette.brandSoft,
                      child: Text(
                        _initial(widget.user.name),
                        style: TextStyle(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                          fontSize: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.user.name,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.user.email,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: palette.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: palette.brandSoft,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: scheme.primary.withValues(alpha: 0.2),
                        ),
                      ),
                      child: Text(
                        widget.user.role.label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _sectionCard(
                context,
                icon: Icons.dark_mode_outlined,
                title: 'Appearance',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: _themeOption(context, ThemeMode.light)),
                        const SizedBox(width: 10),
                        Expanded(child: _themeOption(context, ThemeMode.dark)),
                      ],
                    ),
                    const Divider(height: 20),
                    Text(
                      'Text size',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Affects this device only.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.muted,
                        fontSize: 11,
                      ),
                    ),
                    Row(
                      children: [
                        const SizedBox(
                          width: 40,
                          child: Text('A', textAlign: TextAlign.center),
                        ),
                        Expanded(
                          child: Slider(
                            // The thumb moves live; the whole-app rebuild
                            // happens on release so dragging never lags.
                            value: _textScaleDraft,
                            min: 1.0,
                            max: 1.35,
                            divisions: 7,
                            label: '${(_textScaleDraft * 100).round()}%',
                            onChanged: (value) {
                              if (value == _textScaleDraft) return;
                              setState(() => _textScaleDraft = value);
                            },
                            onChangeEnd: (value) {
                              _textScaleDraft = value;
                              widget.onTextScaleChanged(value);
                            },
                          ),
                        ),
                        SizedBox(
                          width: 48,
                          child: Text(
                            'A',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.titleLarge,
                          ),
                        ),
                        SizedBox(
                          width: 46,
                          child: Text(
                            '${(_textScaleDraft * 100).round()}%',
                            textAlign: TextAlign.right,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: palette.muted,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _sectionCard(
                context,
                icon: Icons.notifications_outlined,
                title: 'Notifications',
                child: Column(
                  children: [
                    _toggleRow(
                      context,
                      'In-app notifications',
                      'Discount requests, staff registrations, and paid '
                          'accounts.',
                      value: _inAppNotifications,
                      onChanged: (value) {
                        setState(() => _inAppNotifications = value);
                        widget.preferences?.saveInAppNotifications(value);
                      },
                    ),
                    const Divider(height: 20),
                    _toggleRow(
                      context,
                      'Email notifications',
                      'Also send notifications to your email address.',
                      value: _emailNotifications,
                      onChanged: (value) {
                        setState(() => _emailNotifications = value);
                        widget.preferences?.saveEmailNotifications(value);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (widget.user.isAdmin) ...[
                _buildReminderCard(context),
                const SizedBox(height: 16),
              ],
              _sectionCard(
                context,
                icon: Icons.donut_small_rounded,
                title: 'System data',
                child: Row(
                  children: [
                    _dataStat(
                      context,
                      'Active',
                      widget.store.activeCustomers.length,
                    ),
                    _dataStat(
                      context,
                      'Delayed',
                      widget.store.delayedCustomers.length,
                    ),
                    _dataStat(context, 'Paid', widget.store.paidCustomerCount),
                    _dataStat(
                      context,
                      'Archived',
                      widget.store.completedCustomers.length,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _sectionCard(
                context,
                icon: Icons.info_outline_rounded,
                title: 'About',
                child: Column(
                  children: [
                    Row(
                      children: [
                        const AppLogo(size: 52),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Paradise Funeral Home',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontFamily: 'Lora',
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                'Management System · Version 1.0.0',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: palette.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Customer registry, payments, discount approvals, staff '
                      'administration, and QR receipts for Paradise Funeral '
                      'Home.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: palette.muted,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Developed by MeriByte',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: palette.muted,
                        fontSize: 10.5,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: palette.danger,
                        side: BorderSide(
                          color: palette.danger.withValues(alpha: 0.4),
                        ),
                      ),
                      onPressed: _confirmSignOut,
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: const Text('Sign out'),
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

  Widget _themeOption(BuildContext context, ThemeMode mode) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final selected = widget.themeMode == mode;
    final isDark = mode == ThemeMode.dark;

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => widget.onSetThemeMode(mode),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? palette.brandSoft : palette.surfaceAlt,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? Theme.of(context).colorScheme.primary
                : palette.border,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
              size: 20,
              color: selected
                  ? Theme.of(context).colorScheme.primary
                  : palette.muted,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                isDark ? 'Dark' : 'Light',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
            if (selected)
              Icon(
                Icons.check_circle_rounded,
                size: 18,
                color: Theme.of(context).colorScheme.primary,
              ),
          ],
        ),
      ),
    );
  }

  /// The administrator's overdue reminder schedule: which day-marks fire a
  /// reminder to the admin and to all staff. The three shipped marks can be
  /// edited or switched off, but never removed; custom marks can be
  /// removed again.
  Widget _buildReminderCard(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return _sectionCard(
      context,
      icon: Icons.notifications_active_outlined,
      title: 'Overdue reminders',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Reminders go to you and to all staff when an account is this '
            'many days past its due date. Every active reminder works at '
            'the same time.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: palette.muted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          for (var index = 0; index < _reminderDays.length; index++) ...[
            Row(
              children: [
                SizedBox(
                  width: 70,
                  child: TextField(
                    controller: _reminderCtrls[index],
                    keyboardType: const TextInputType.numberWithOptions(),
                    textAlign: TextAlign.center,
                    decoration: InputDecoration(
                      isDense: true,
                      suffixText: 'd',
                      suffixStyle: theme.textTheme.labelSmall?.copyWith(
                        color: palette.muted,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (value) {
                      final day = int.tryParse(value);
                      if (day == null || day < 1) return;
                      setState(
                        () => _reminderDays[index] = _reminderDays[index]
                            .copyWith(day: day),
                      );
                      _saveReminders();
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  'days overdue',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: _reminderDays[index].active
                        ? theme.colorScheme.onSurface
                        : palette.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                if (!_reminderDays[index].builtIn)
                  IconButton(
                    tooltip: 'Remove this reminder',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close_rounded, size: 17),
                    onPressed: () => _removeReminderDay(index),
                  ),
                Switch(
                  value: _reminderDays[index].active,
                  onChanged: (value) {
                    setState(
                      () => _reminderDays[index] = _reminderDays[index]
                          .copyWith(active: value),
                    );
                    _saveReminders();
                  },
                ),
              ],
            ),
            if (index != _reminderDays.length - 1) const Divider(height: 12),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              SizedBox(
                width: 70,
                child: TextField(
                  controller: _newReminderCtrl,
                  keyboardType: const TextInputType.numberWithOptions(),
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Day',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              TextButton.icon(
                onPressed: _addReminderDay,
                icon: const Icon(Icons.add_rounded, size: 17),
                label: const Text('Add reminder'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _saveReminders() {
    widget.store
        .saveReminderConfig(OverdueReminderConfig(days: List.of(_reminderDays)))
        .catchError((Object error) {
          if (!mounted) return;
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(error.toString())));
        });
  }

  void _addReminderDay() {
    final day = int.tryParse(_newReminderCtrl.text.trim());
    if (day == null || day < 1) return;
    if (_reminderDays.any((d) => d.day == day)) {
      _newReminderCtrl.clear();
      return;
    }
    setState(() {
      _reminderDays.add(OverdueReminderDay(day: day));
      _reminderCtrls.add(TextEditingController(text: day.toString()));
      _newReminderCtrl.clear();
    });
    _saveReminders();
  }

  void _removeReminderDay(int index) {
    setState(() {
      _reminderDays.removeAt(index);
      _reminderCtrls.removeAt(index).dispose();
    });
    _saveReminders();
  }

  Widget _toggleRow(
    BuildContext context,
    String label,
    String description, {
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: palette.muted,
                  fontSize: 11.5,
                ),
              ),
            ],
          ),
        ),
        Switch.adaptive(value: value, onChanged: onChanged),
      ],
    );
  }

  Widget _dataStat(BuildContext context, String label, int count) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Expanded(
      child: Column(
        children: [
          Text(
            '$count',
            style: theme.textTheme.titleMedium?.copyWith(
              fontFamily: 'Lora',
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: palette.muted,
              fontSize: 9.5,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required Widget child,
  }) {
    final theme = Theme.of(context);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 17, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }

  String _initial(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'U';
    return trimmed[0].toUpperCase();
  }
}
