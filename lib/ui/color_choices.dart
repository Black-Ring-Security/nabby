import 'package:flutter/material.dart';

/// Wrap swatches in balanced rows, keeping the entire 48 px cell tappable.
class ColorChoices extends StatelessWidget {
  const ColorChoices({
    super.key,
    required this.colors,
    required this.selected,
    required this.onSelected,
    required this.label,
    this.noneLabel,
  });

  final List<int> colors;
  final int? selected;
  final ValueChanged<int?> onSelected;
  final String label;
  final String? noneLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final options = [if (noneLabel != null) null, ...colors];
    return LayoutBuilder(
      builder: (context, bounds) {
        final capacity = (bounds.maxWidth / 48).floor().clamp(
          1,
          options.length,
        );
        final rows = (options.length / capacity).ceil();
        final columns = (options.length / rows).ceil();
        return Center(
          child: SizedBox(
            width: columns * 48.0,
            child: Wrap(
              alignment: WrapAlignment.center,
              children: [
                for (final value in options)
                  Semantics(
                    selected: selected == value,
                    button: true,
                    label: value == null
                        ? noneLabel
                        : '$label ${colors.indexOf(value) + 1}',
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => onSelected(value),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor: value == null
                              ? scheme.surfaceContainerHighest
                              : Color(value),
                          child: selected == value
                              ? Icon(
                                  Icons.check,
                                  size: 20,
                                  color: value == null
                                      ? scheme.onSurface
                                      : Color(value).computeLuminance() > .18
                                      ? Colors.black
                                      : Colors.white,
                                )
                              : value == null
                              ? const Icon(Icons.block, size: 17)
                              : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
