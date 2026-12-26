import 'package:flutter/material.dart';

/// A row of labelled figures, divided by hairlines rather than set on grey
/// cards (DESIGN.md §7.1): the Report's figures, and the Sampling report's.
///
/// Each figure takes an equal share of the row; once a share would be
/// narrower than [minFigureWidth] the figures wrap instead.
class FigureStrip extends StatelessWidget {
  const FigureStrip({super.key, required this.figures});

  /// Label, then the figure as it is shown.
  final List<(String, String)> figures;

  static const minFigureWidth = 132.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final line = BorderSide(color: theme.colorScheme.outlineVariant);

    Widget figure(int i, {double? width}) => Container(
      width: width,
      padding: EdgeInsets.fromLTRB(i == 0 ? 0 : 18, 14, 18, 14),
      decoration: BoxDecoration(border: i == 0 ? null : Border(left: line)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            figures[i].$1,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(figures[i].$2, style: theme.textTheme.titleLarge),
        ],
      ),
    );

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: line, bottom: line),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) =>
            constraints.maxWidth >= minFigureWidth * figures.length
            ? IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < figures.length; i++)
                      Expanded(child: figure(i)),
                  ],
                ),
              )
            : Wrap(
                children: [
                  for (var i = 0; i < figures.length; i++)
                    figure(i, width: minFigureWidth + 18),
                ],
              ),
      ),
    );
  }
}
