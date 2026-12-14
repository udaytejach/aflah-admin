import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../theme/app_theme.dart';

void showToast(BuildContext context, String message, {IconData? icon}) {
  final m = ScaffoldMessenger.maybeOf(context);
  if (m == null) return;
  m.hideCurrentSnackBar();
  m.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 3),
      content: Row(
        children: [
          Icon(icon ?? LucideIcons.circleCheck, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    ),
  );
}

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
  bool destructive = true,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: AppText.serif(22)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Text(message, style: AppText.sans(14, height: 1.5)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: destructive
              ? ElevatedButton.styleFrom(backgroundColor: AppColors.error)
              : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Page title row with actions that wrap below on narrow screens.
class PageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> actions;
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions = const [],
  });

  @override
  Widget build(BuildContext context) {
    final mobile = Breakpoints.isMobile(context);
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppText.serif(mobile ? 26 : 32)),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: AppText.sans(14, color: AppColors.textSecondary),
          ),
        ],
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: 16,
        runSpacing: 14,
        children: [
          text,
          if (actions.isNotEmpty)
            Wrap(spacing: 10, runSpacing: 10, children: actions),
        ],
      ),
    );
  }
}

/// White rounded card with optional title row.
class Panel extends StatelessWidget {
  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;
  const Panel({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(18),
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title != null) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title!,
                      style: AppText.sans(16, weight: FontWeight.w700),
                    ),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 14),
            ],
            child,
          ],
        ),
      ),
    );
  }
}

class StatusChip extends StatelessWidget {
  final String label;
  final Color color;
  final bool dense;
  const StatusChip(this.label, this.color, {super.key, this.dense = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 8 : 10,
        vertical: dense ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.sans(
                dense ? 11.5 : 12.5,
                weight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class KpiTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final String? note;
  final Color color;
  final VoidCallback? onTap;
  const KpiTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.note,
    this.color = AppColors.primary,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 21),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.sans(12.5, color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        value,
                        style: AppText.sans(21, weight: FontWeight.w800),
                      ),
                    ),
                    if (note != null)
                      Text(
                        note!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.sans(
                          11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Grid of equal-width children: [mobile] / [tablet] / [desktop] columns.
class ResponsiveGrid extends StatelessWidget {
  final List<Widget> children;
  final int mobile;
  final int tablet;
  final int desktop;
  final double spacing;
  const ResponsiveGrid({
    super.key,
    required this.children,
    this.mobile = 1,
    this.tablet = 2,
    this.desktop = 4,
    this.spacing = 14,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth < 560
            ? mobile
            : (c.maxWidth < 900 ? tablet : desktop);
        final w = (c.maxWidth - spacing * (cols - 1)) / cols;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [for (final ch in children) SizedBox(width: w, child: ch)],
        );
      },
    );
  }
}

/// "Export" button with Excel and PDF choices.
class ExportMenu extends StatelessWidget {
  final VoidCallback onExcel;
  final VoidCallback onPdf;
  final String label;
  const ExportMenu({
    super.key,
    required this.onExcel,
    required this.onPdf,
    this.label = 'Export',
  });

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      menuChildren: [
        MenuItemButton(
          leadingIcon: const Icon(
            LucideIcons.fileSpreadsheet,
            size: 18,
            color: Color(0xFF15803D),
          ),
          onPressed: onExcel,
          child: const Text('Download Excel (.xlsx)'),
        ),
        MenuItemButton(
          leadingIcon: const Icon(
            LucideIcons.fileText,
            size: 18,
            color: AppColors.error,
          ),
          onPressed: onPdf,
          child: const Text('Download PDF'),
        ),
      ],
      builder: (context, controller, _) => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        ),
        onPressed: () =>
            controller.isOpen ? controller.close() : controller.open(),
        icon: const Icon(LucideIcons.download, size: 17),
        label: Text(label),
      ),
    );
  }
}

class NetThumb extends StatelessWidget {
  final String url;
  final double size;
  final double radius;
  const NetThumb(this.url, {super.key, this.size = 44, this.radius = 8});

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      color: AppColors.primarySoft,
      alignment: Alignment.center,
      child: const Icon(LucideIcons.image, size: 18, color: AppColors.primary),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: url.isEmpty
            ? fallback
            : Image.network(
                url,
                // Shown as a plain <img> when the host does not allow CORS.
                webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
                loadingBuilder: (c, child, p) => p == null ? child : fallback,
              ),
      ),
    );
  }
}

class SearchField extends StatelessWidget {
  final String hint;
  final ValueChanged<String> onChanged;
  final double width;
  final String initial;
  const SearchField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.width = 280,
    this.initial = '',
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: Breakpoints.isMobile(context) ? double.infinity : width,
      child: TextFormField(
        initialValue: initial,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(LucideIcons.search, size: 18),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
      child: Column(
        children: [
          Icon(icon, size: 40, color: AppColors.textSecondary),
          const SizedBox(height: 12),
          Text(title, style: AppText.sans(16, weight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppText.sans(13.5, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

// --------------------------------------------------------------- Tables ---

class TableCol<T> {
  final String label;
  final double flex;
  final bool alignEnd;

  /// Fixed width in pixels; overrides [flex] (use for icon-button columns).
  final double? width;
  final Widget Function(T item) cell;
  const TableCol(
    this.label,
    this.cell, {
    this.flex = 1,
    this.alignEnd = false,
    this.width,
  });
}

/// Data table that becomes a list of cards on phones. Rows are tappable and
/// optionally selectable.
class AdminTable<T> extends StatelessWidget {
  final List<T> items;
  final List<TableCol<T>> columns;
  final Widget Function(T item) mobileCard;
  final void Function(T item)? onTap;
  final Set<String>? selected;
  final String Function(T item)? idOf;
  final void Function(T item, bool value)? onSelect;
  final void Function(bool value)? onSelectAll;
  final double minWidth;

  const AdminTable({
    super.key,
    required this.items,
    required this.columns,
    required this.mobileCard,
    this.onTap,
    this.selected,
    this.idOf,
    this.onSelect,
    this.onSelectAll,
    this.minWidth = 860,
  });

  bool get _selectable => selected != null && idOf != null && onSelect != null;

  Widget _cell(int i, Widget child) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Align(
      alignment: columns[i].alignEnd
          ? Alignment.centerRight
          : Alignment.centerLeft,
      child: child,
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (Breakpoints.isMobile(context)) {
      return Column(
        children: [
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Material(
                color: AppColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: _selectable && selected!.contains(idOf!(item))
                        ? AppColors.primary
                        : AppColors.border,
                  ),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onTap == null ? null : () => onTap!(item),
                  onLongPress: _selectable
                      ? () => onSelect!(item, !selected!.contains(idOf!(item)))
                      : null,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: mobileCard(item),
                  ),
                ),
              ),
            ),
        ],
      );
    }

    final allSelected =
        _selectable &&
        items.isNotEmpty &&
        items.every((i) => selected!.contains(idOf!(i)));

    Widget row(
      List<Widget> cells, {
      Widget? lead,
      bool header = false,
      VoidCallback? tap,
      bool highlight = false,
    }) {
      return InkWell(
        onTap: tap,
        child: Container(
          color: header
              ? AppColors.background
              : (highlight
                    ? AppColors.primarySoft.withValues(alpha: 0.6)
                    : null),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          constraints: BoxConstraints(minHeight: header ? 44 : 60),
          child: Row(
            children: [
              if (_selectable) SizedBox(width: 40, child: lead),
              for (var i = 0; i < columns.length; i++)
                if (columns[i].width != null)
                  SizedBox(width: columns[i].width, child: _cell(i, cells[i]))
                else
                  Expanded(
                    flex: (columns[i].flex * 10).round(),
                    child: _cell(i, cells[i]),
                  ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, c) {
        final table = Column(
          children: [
            row(
              [
                for (final col in columns)
                  Text(
                    col.label.toUpperCase(),
                    style: AppText.sans(
                      11.5,
                      weight: FontWeight.w700,
                      color: AppColors.textSecondary,
                      letterSpacing: 0.6,
                    ),
                  ),
              ],
              header: true,
              lead: _selectable
                  ? Checkbox(
                      value: allSelected,
                      onChanged: (v) => onSelectAll?.call(v ?? false),
                    )
                  : null,
            ),
            for (final item in items) ...[
              const Divider(height: 1),
              row(
                [for (final col in columns) col.cell(item)],
                tap: onTap == null ? null : () => onTap!(item),
                highlight: _selectable && selected!.contains(idOf!(item)),
                lead: _selectable
                    ? Checkbox(
                        value: selected!.contains(idOf!(item)),
                        onChanged: (v) => onSelect!(item, v ?? false),
                      )
                    : null,
              ),
            ],
          ],
        );
        final body = c.maxWidth >= minWidth
            ? table
            : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(width: minWidth, child: table),
              );
        return Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: body,
        );
      },
    );
  }
}

/// "Showing 1–20 of 240" with previous / next.
class Pager extends StatelessWidget {
  final int page;
  final int pageSize;
  final int total;
  final ValueChanged<int> onPage;
  const Pager({
    super.key,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.onPage,
  });

  int get pages => total == 0 ? 1 : (total / pageSize).ceil();

  @override
  Widget build(BuildContext context) {
    if (total <= pageSize) return const SizedBox(height: 8);
    final start = page * pageSize + 1;
    final end = ((page + 1) * pageSize).clamp(0, total);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Showing $start–$end of $total',
              style: AppText.sans(13, color: AppColors.textSecondary),
            ),
          ),
          IconButton(
            tooltip: 'Previous page',
            onPressed: page > 0 ? () => onPage(page - 1) : null,
            icon: const Icon(LucideIcons.chevronLeft),
          ),
          Text(
            '${page + 1} / $pages',
            style: AppText.sans(13, weight: FontWeight.w600),
          ),
          IconButton(
            tooltip: 'Next page',
            onPressed: page < pages - 1 ? () => onPage(page + 1) : null,
            icon: const Icon(LucideIcons.chevronRight),
          ),
        ],
      ),
    );
  }
}

/// Scrollable page body with consistent padding and max width.
class PageBody extends StatelessWidget {
  final List<Widget> children;
  const PageBody({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final pad = Breakpoints.value(
      context,
      mobile: 16.0,
      tablet: 24.0,
      desktop: 32.0,
    );
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(pad, pad, pad, 48),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1400),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}

class AflahLogo extends StatelessWidget {
  final double height;
  const AflahLogo({super.key, this.height = 48});

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/images/aflah_logo_transparent.png',
    height: height,
    filterQuality: FilterQuality.medium,
  );
}

class FilterDropdown<T> extends StatelessWidget {
  final T value;
  final Map<T, String> items;
  final IconData icon;
  final ValueChanged<T> onChanged;
  const FilterDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.icon,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          icon: const Icon(LucideIcons.chevronDown, size: 16),
          style: AppText.sans(13.5, weight: FontWeight.w600),
          borderRadius: BorderRadius.circular(10),
          items: [
            for (final e in items.entries)
              DropdownMenuItem(
                value: e.key,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 15, color: AppColors.textSecondary),
                    const SizedBox(width: 8),
                    Text(e.value),
                  ],
                ),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}
