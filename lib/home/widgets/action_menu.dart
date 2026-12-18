import 'package:material_ui/material_ui.dart';

/// Something a menu offers to do.
class MenuAction {
  const new({
    required this.icon,
    required this.label,
    required this.onSelected,
    this.destructive = false,
    this.dividerAbove = false,
  });

  final IconData icon;
  final String label;

  /// What choosing it does. `null` shows it greyed out.
  final VoidCallback? onSelected;

  /// Whether it takes something away for good, and is shown as a warning.
  final bool destructive;

  /// Whether it is set apart from the actions before it.
  final bool dividerAbove;
}

/// An icon button that opens a menu of [actions].
///
/// The menu is a route of its own, so the back button closes it.
class ActionMenuButton extends StatelessWidget {
  const new({
    required this.tooltip,
    required this.icon,
    required this.actions,
    this.enabled = true,
    this.tonal = false,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final List<MenuAction> actions;
  final bool enabled;

  /// Whether the button stands out on a tonal background.
  final bool tonal;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return PopupMenuButton<VoidCallback>(
      tooltip: tooltip,
      enabled: enabled,
      icon: Icon(icon),
      position: PopupMenuPosition.under,
      style: tonal
          ? IconButton.styleFrom(
              backgroundColor: colorScheme.secondaryContainer,
              foregroundColor: colorScheme.onSecondaryContainer,
              disabledBackgroundColor: colorScheme.onSurface.withValues(
                alpha: 0.12,
              ),
            )
          : null,
      onSelected: (action) => action(),
      itemBuilder: (context) => [
        for (final action in actions) ...[
          if (action.dividerAbove) const PopupMenuDivider(),
          PopupMenuItem(
            value: action.onSelected,
            enabled: action.onSelected != null,
            child: _MenuRow(action),
          ),
        ],
      ],
    );
  }
}

class _MenuRow extends StatelessWidget {
  const new(this.action);

  final MenuAction action;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = switch (action) {
      MenuAction(onSelected: null) => colorScheme.onSurface.withValues(
        alpha: 0.38,
      ),
      MenuAction(destructive: true) => colorScheme.error,
      _ => null,
    };

    return Row(
      children: [
        Icon(action.icon, color: color ?? colorScheme.onSurfaceVariant),
        const SizedBox(width: 12),
        Text(action.label, style: TextStyle(color: color)),
      ],
    );
  }
}
