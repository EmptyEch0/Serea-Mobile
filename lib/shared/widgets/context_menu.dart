/// Context menu for document actions (right-click / long-press).
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

class DocContextMenu extends StatelessWidget {
  const DocContextMenu({
    super.key,
    required this.child,
    required this.menuItems,
  });

  final Widget child;
  final List<DocContextMenuItem> menuItems;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onSecondaryTapDown: (details) {
        _showMenu(context, details.globalPosition);
      },
      onLongPressStart: (details) {
        _showMenu(context, details.globalPosition);
      },
      child: child,
    );
  }

  void _showMenu(BuildContext context, Offset position) {
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox;

    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        overlay.size.width - position.dx,
        overlay.size.height - position.dy,
      ),
      items: menuItems.map((item) {
        if (item.isDivider) {
          return PopupMenuItem<String>(
            enabled: false,
            height: 8,
            child: Divider(
              color: AppColors.divider.withValues(alpha: 0.5),
              height: 1,
            ),
          );
        }
        return PopupMenuItem<String>(
          value: item.value,
          onTap: item.onTap,
          child: Row(
            children: [
              Icon(
                item.icon,
                size: 18,
                color: item.isDestructive
                    ? AppColors.error
                    : AppColors.iconPrimary,
              ),
              const SizedBox(width: 12),
              Text(
                item.label,
                style: TextStyle(
                  color: item.isDestructive
                      ? AppColors.error
                      : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }
}

class DocContextMenuItem {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;
  final bool isDestructive;
  final bool isDivider;

  const DocContextMenuItem({
    this.label = '',
    this.value = '',
    this.icon = Icons.circle,
    this.onTap,
    this.isDestructive = false,
    this.isDivider = false,
  });

  const DocContextMenuItem.divider()
      : label = '',
        value = 'divider',
        icon = Icons.circle,
        onTap = null,
        isDestructive = false,
        isDivider = true;
}
