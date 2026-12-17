import 'package:flutter/material.dart';

import '../models/customer.dart';
import '../theme/app_theme.dart';

/// The status pill shown for an account.
///
/// The wording follows the money of the account: unpaid, partly paid,
/// delayed, fully paid - or still waiting for the admin to approve it.
///
/// The pill hugs its text instead of filling the space it is given, so a
/// short label never draws a long empty rectangle across the column.
class CustomerStatusBadge extends StatelessWidget {
  final Customer customer;

  /// Whether the pill sits on the coloured hero background.
  final bool onGradient;

  /// Whether a payment that would settle the account is still waiting for
  /// the admin's approval.
  final bool awaitingApproval;

  /// The larger presentation used on detail pages.
  final bool large;

  const CustomerStatusBadge({
    super.key,
    required this.customer,
    this.onGradient = false,
    this.awaitingApproval = false,
    this.large = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final config = _configFor(palette);

    final background = onGradient
        ? Colors.white.withValues(alpha: 0.24)
        : config.color.withValues(alpha: 0.12);
    final border = onGradient
        ? Colors.white.withValues(alpha: 0.42)
        : config.color.withValues(alpha: 0.28);
    final foreground = onGradient ? Colors.white : config.color;

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: large
            ? const EdgeInsets.symmetric(horizontal: 14, vertical: 7)
            : const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(large ? 9 : 7),
          border: Border.all(color: border),
        ),
        child: Text(
          config.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          softWrap: false,
          style: TextStyle(
            color: foreground,
            fontSize: large ? 13 : 10,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
        ),
      ),
    );
  }

  _BadgeConfig _configFor(AppPalette palette) {
    if (awaitingApproval ||
        customer.customerStatus == CustomerStatus.pendingApproval) {
      return _BadgeConfig(label: 'Pending approval', color: palette.warning);
    }
    switch (customer.customerStatus) {
      case CustomerStatus.unpaid:
        return _BadgeConfig(label: 'Unpaid', color: palette.muted);
      case CustomerStatus.partial:
        // Purple keeps it distinct from grey unpaid, amber pending
        // approval and green paid.
        return _BadgeConfig(label: 'Partial Paid', color: palette.purple);
      case CustomerStatus.delayed:
        return _BadgeConfig(label: 'Delayed', color: palette.danger);
      case CustomerStatus.pendingApproval:
        return _BadgeConfig(label: 'Pending approval', color: palette.warning);
      case CustomerStatus.paid:
        return _BadgeConfig(label: 'Fully Paid', color: palette.success);
    }
  }
}

class _BadgeConfig {
  final String label;
  final Color color;

  _BadgeConfig({required this.label, required this.color});
}
