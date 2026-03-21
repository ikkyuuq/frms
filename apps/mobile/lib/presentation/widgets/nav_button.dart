import 'package:flutter/material.dart';

class NavButton extends StatelessWidget {
  const NavButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.background,
    required this.foreground,
    required this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final Color background;
  final Color foreground;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Flexible(
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, size: 20),
        style: ButtonStyle(
          // Keep a guaranteed minimum hit target for one-handed use in the
          // bottom navigation bar.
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
