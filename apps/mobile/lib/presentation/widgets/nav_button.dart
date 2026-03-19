/// A single navigation button used within the [MinimalNavigation] bar.
///
/// Renders a rounded [IconButton] with configurable background/foreground
/// colors and a tooltip for accessibility.
library;

import 'package:flutter/material.dart';

/// Rounded icon button for bottom navigation bar items.
class NavButton extends StatelessWidget {
  const NavButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.background,
    required this.foreground,
    required this.tooltip,
  });

  /// The icon displayed inside the button.
  final IconData icon;

  /// Callback invoked on tap; null disables the button.
  final VoidCallback? onPressed;

  /// Background color of the button.
  final Color background;

  /// Icon color of the button.
  final Color foreground;

  /// Accessibility tooltip describing the button's action.
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Flexible(
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
        style: ButtonStyle(
          minimumSize: WidgetStateProperty.all(const Size(40, 40)),
          padding: WidgetStateProperty.all(const EdgeInsets.all(10)),
          iconColor: WidgetStateProperty.all(foreground),
          backgroundColor: WidgetStateProperty.all(background),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
          ),
        ),
      ),
    );
  }
}
