import 'package:flutter/material.dart';

import 'app_label.dart';

/// One option in an [AppSegmentedTabs].
class AppTab<T> {
  const AppTab({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// A pill-shaped tab switcher with a sliding, animated indicator.
class AppSegmentedTabs<T> extends StatelessWidget {
  const AppSegmentedTabs({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onChanged,
    this.duration = const Duration(milliseconds: 280),
    this.height = 48,
  });

  final List<AppTab<T>> tabs;
  final T selected;

  /// Called with the tapped value. Pass `null` to disable the tabs.
  final ValueChanged<T>? onChanged;
  final Duration duration;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final enabled = onChanged != null;
    final index = tabs.indexWhere((t) => t.value == selected).clamp(0, 999);
    final count = tabs.length;
    const padding = 4.0;

    return AnimatedOpacity(
      duration: duration,
      opacity: enabled ? 1 : 0.6,
      child: Container(
        height: height,
        padding: const EdgeInsets.all(padding),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(height / 2),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Sliding thumb.
            AnimatedAlign(
              duration: duration,
              curve: Curves.easeOutCubic,
              alignment: AlignmentDirectional(
                count == 1 ? 0 : -1 + 2 * index / (count - 1),
                0,
              ).resolve(Directionality.of(context)),
              child: FractionallySizedBox(
                widthFactor: 1 / count,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(height / 2),
                    boxShadow: [
                      BoxShadow(
                        color: scheme.primary.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Labels.
            Row(
              children: [
                for (final tab in tabs)
                  Expanded(
                    child: _TabItem(
                      tab: tab,
                      isSelected: tab.value == selected,
                      duration: duration,
                      radius: height / 2,
                      onTap: enabled && tab.value != selected
                          ? () => onChanged!(tab.value)
                          : null,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TabItem<T> extends StatelessWidget {
  const _TabItem({
    required this.tab,
    required this.isSelected,
    required this.duration,
    required this.radius,
    required this.onTap,
  });

  final AppTab<T> tab;
  final bool isSelected;
  final Duration duration;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = isSelected ? scheme.onPrimary : scheme.onSurfaceVariant;

    return Semantics(
      selected: isSelected,
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: TweenAnimationBuilder<Color?>(
          duration: duration,
          tween: ColorTween(end: color),
          builder: (context, c, _) => Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (tab.icon != null) ...[
                Icon(tab.icon, size: 18, color: c),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: AppLabel(
                  tab.label,
                  style: theme.textTheme.labelLarge,
                  color: c,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textHeightBehavior: const TextHeightBehavior(
                    leadingDistribution: TextLeadingDistribution.even,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
