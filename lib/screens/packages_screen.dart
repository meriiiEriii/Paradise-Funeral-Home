import 'package:flutter/material.dart';

import '../auth/app_user.dart';
import '../utils/formatters.dart';
import '../data/customer_store.dart';
import '../models/package_template.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_state.dart';
import '../widgets/page_header.dart';
import '../widgets/package_editor_dialog.dart';

/// Admin-only catalog of pre-made packages: each package shows its total
/// and its item list, and can be created, edited, or deleted.
class PackagesScreen extends StatefulWidget {
  final CustomerStore store;
  final AppUser user;

  const PackagesScreen({super.key, required this.store, required this.user});

  @override
  State<PackagesScreen> createState() => _PackagesScreenState();
}

class _PackagesScreenState extends State<PackagesScreen> {
  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    widget.store.removeListener(_onStoreChanged);
    super.dispose();
  }

  Future<void> _createPackage() async {
    final saved = await showPackageEditorDialog(context, store: widget.store);
    if (saved == null || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Package "${saved.name}" created.')));
  }

  Future<void> _editPackage(PackageTemplate template) async {
    final saved = await showPackageEditorDialog(
      context,
      store: widget.store,
      existing: template,
    );
    if (!mounted) return;
    if (saved != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Package "${saved.name}" updated.')),
      );
    } else if (widget.store.getPackageTemplateById(template.id) == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Package "${template.name}" deleted.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final packages = widget.store.packageTemplates;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        kContentGutter,
        20,
        kContentGutter,
        28,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: kTableContentCap),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PageHeader(
                icon: Icons.inventory_2_outlined,
                title: 'Packages',
                trailing: FilledButton.tonalIcon(
                  onPressed: _createPackage,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('New package'),
                ),
              ),
              const SizedBox(height: 20),
              if (packages.isEmpty)
                Card(
                  child: EmptyState(
                    icon: Icons.inventory_2_rounded,
                    title: 'No packages yet',
                    message:
                        'Create a pre-made package with its items and prices. '
                        'Staff will see the package total - never the '
                        'per-item prices.',
                  ),
                )
              else
                for (final template in packages) ...[
                  _buildPackageRow(template),
                  const SizedBox(height: 12),
                ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPackageRow(PackageTemplate template) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final total = template.items.fold<double>(
      0,
      (sum, item) => sum + item.amount,
    );

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _editPackage(template),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: palette.accent.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.inventory_2_rounded,
                  size: 19,
                  color: palette.accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      template.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${template.items.length} item(s)',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: palette.muted,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                formatPeso(total),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: palette.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, color: palette.muted),
            ],
          ),
        ),
      ),
    );
  }
}
