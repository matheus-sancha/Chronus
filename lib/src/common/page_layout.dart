import 'package:flutter/material.dart';

import '../app/tokens.dart';

/// The pieces every page outside the Timing and Report tabs is built from, so
/// those pages read as the two the redesign started with (DESIGN.md §12.6).

/// One step of a header's path; a link when it has somewhere to go.
class HeaderStep {
  const HeaderStep(this.label, {this.onTap});

  final String label;
  final VoidCallback? onTap;
}

/// Where a page is, as a header says it: every step muted but the last, which
/// is the page itself. A study's header draws its path with this too.
///
/// Every step yields room rather than overflowing; the names ellipsize.
class HeaderPath extends StatelessWidget {
  const HeaderPath(this.steps, {super.key});

  final List<HeaderStep> steps;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.titleSmall?.copyWith(
      color: scheme.onSurfaceVariant,
      fontWeight: FontWeight.w400,
    );
    final strong = theme.textTheme.titleSmall?.copyWith(
      color: scheme.onSurface,
      fontWeight: FontWeight.w600,
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0)
            Flexible(
              child: Text('  /  ', style: muted, maxLines: 1, softWrap: false),
            ),
          _Step(step: steps[i], style: i == steps.length - 1 ? strong : muted),
        ],
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.step, required this.style});

  final HeaderStep step;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      step.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    final onTap = step.onTap;
    // Weighted above the separators, which are only ever a few pixels wide.
    if (onTap == null) return Flexible(flex: 10, child: text);
    return Flexible(
      flex: 10,
      child: Semantics(
        link: true,
        child: InkWell(onTap: onTap, child: text),
      ),
    );
  }
}

/// A page's one header row (DESIGN.md §12.6): its path on the left, its
/// actions on the right, a hairline under it. The row a study's header is, less
/// the tabs, so moving between a study and the catalog changes the words and
/// not the furniture.
///
/// The page's main action is a [FilledButton] here, never a floating button.
class PageHeader extends StatelessWidget implements PreferredSizeWidget {
  const PageHeader({super.key, required this.path, this.actions = const []});

  final List<HeaderStep> path;
  final List<Widget> actions;

  /// As tall as a study's header row.
  static const height = 56.0;

  /// The room around a page's content, the Report's.
  static const bodyPadding = EdgeInsets.fromLTRB(32, 28, 32, 32);

  @override
  Size get preferredSize => const Size.fromHeight(height + 1);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: height,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: Row(children: [Flexible(child: HeaderPath(path))]),
                  ),
                  for (final action in actions) ...[
                    const SizedBox(width: 8),
                    action,
                  ],
                ],
              ),
            ),
          ),
          const Divider(height: 1),
        ],
      ),
    );
  }
}

/// A section's heading on a page, the Report's.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
    ),
  );
}

/// A table's column headings: muted labels over the one full hairline, as the
/// Timing and Report tables have them. [children] are laid out in a row, so
/// they size exactly as the [PageRow]s under them do.
class PageTableHeader extends StatelessWidget {
  const PageTableHeader({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 8),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Palette.line)),
    ),
    child: DefaultTextStyle.merge(
      style: Theme.of(
        context,
      ).textTheme.labelMedium?.copyWith(color: Palette.inkMuted),
      child: Row(children: children),
    ),
  );
}

/// One row of a list on a page: a name over a muted line, what belongs at its
/// right, and a parting on the lighter step under it, as the Timing and Report
/// tables part theirs. Not a card and not a tile with an icon in front: the
/// name is what is scanned for.
class PageRow extends StatelessWidget {
  const PageRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing = const [],
    this.onTap,
    this.enabled = true,
  });

  final Widget title;
  final String? subtitle;

  /// Drawn before the title, such as a drag handle.
  final Widget? leading;
  final List<Widget> trailing;
  final VoidCallback? onTap;

  /// False greys the row and takes its tap away, as a disabled tile did.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = enabled ? Palette.ink : theme.disabledColor;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          ?leading,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DefaultTextStyle.merge(
                  style: theme.textTheme.bodyMedium?.copyWith(color: ink),
                  child: title,
                ),
                if (subtitle case final subtitle?)
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: enabled ? Palette.inkMuted : theme.disabledColor,
                    ),
                  ),
              ],
            ),
          ),
          ...trailing,
        ],
      ),
    );
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Palette.surface2)),
      ),
      child: onTap == null || !enabled
          ? row
          : InkWell(onTap: onTap, child: row),
    );
  }
}

/// The ⋯ of a row, holding what the row does besides opening: the Timing
/// table's menu.
class RowMenu<T> extends StatelessWidget {
  const RowMenu({
    super.key,
    required this.itemBuilder,
    required this.onSelected,
  });

  final PopupMenuItemBuilder<T> itemBuilder;
  final PopupMenuItemSelected<T> onSelected;

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
    icon: const Icon(Icons.more_horiz, color: Palette.inkMuted),
    itemBuilder: itemBuilder,
    onSelected: onSelected,
  );
}

/// A page of fields: the page's padding, and the fields held to a width that
/// reads at its left rather than stretched across a wide window.
class FormPage extends StatelessWidget {
  const FormPage({super.key, required this.children, this.maxWidth = 560});

  final List<Widget> children;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => ListView(
    padding: PageHeader.bodyPadding,
    children: [
      Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ],
  );
}
