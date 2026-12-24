/// Adaptive scaffold that switches between bottom navigation (mobile)
/// and a navigation rail (desktop/tablet).
///
/// This is the shell for the main app, wrapping all tabbed routes.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/responsive_utils.dart';
import '../../core/routing/app_router.dart';

/// Navigation destinations shared between bottom nav and rail.
const _destinations = [
  _NavItem(icon: Icons.home_outlined, selectedIcon: Icons.home_rounded, label: 'Home', path: AppRoutes.home),
  _NavItem(icon: Icons.edit_note_outlined, selectedIcon: Icons.edit_note_rounded, label: 'PDF Editor', path: AppRoutes.pdfEditor),
  _NavItem(icon: Icons.transform_outlined, selectedIcon: Icons.transform_rounded, label: 'Converter', path: AppRoutes.converter),
  _NavItem(icon: Icons.handyman_outlined, selectedIcon: Icons.handyman_rounded, label: 'Tools', path: AppRoutes.tools),
  _NavItem(icon: Icons.auto_awesome_outlined, selectedIcon: Icons.auto_awesome_rounded, label: 'AI Assistant', path: AppRoutes.aiDashboard),
  _NavItem(icon: Icons.access_time_outlined, selectedIcon: Icons.access_time_filled, label: 'Recent', path: AppRoutes.recent),
  _NavItem(icon: Icons.star_outline_rounded, selectedIcon: Icons.star_rounded, label: 'Favorites', path: AppRoutes.favorites),
  _NavItem(icon: Icons.settings_outlined, selectedIcon: Icons.settings_rounded, label: 'Settings', path: AppRoutes.settings),
];

class _NavItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final String path;

  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.path,
  });
}

class AdaptiveScaffold extends StatelessWidget {
  const AdaptiveScaffold({super.key, required this.child});

  final Widget child;

  int _currentIndex(BuildContext context) {
    final location = GoRouterState.of(context).uri.path;
    for (int i = 0; i < _destinations.length; i++) {
      if (location == _destinations[i].path) return i;
    }
    return 0;
  }

  void _onDestinationSelected(BuildContext context, int index) {
    context.go(_destinations[index].path);
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = isDesktopLayout(context);
    final selectedIndex = _currentIndex(context);

    if (isDesktop) {
      return _DesktopLayout(
        selectedIndex: selectedIndex,
        onDestinationSelected: (i) => _onDestinationSelected(context, i),
        child: child,
      );
    }

    return _MobileLayout(
      selectedIndex: selectedIndex,
      onDestinationSelected: (i) => _onDestinationSelected(context, i),
      child: child,
    );
  }
}

// ── Desktop: Fluent Glass Sidebar + Content ──────────────────────────────

class _DesktopLayout extends StatelessWidget {
  const _DesktopLayout({
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.child,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 1200;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: Row(
        children: [
          // Sleek Acrylic Windows Sidebar
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: isWide ? 240 : 76,
            decoration: const BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Color(0x080F172A),
                  blurRadius: 24,
                  offset: Offset(4, 0),
                ),
              ],
              border: Border(
                right: BorderSide(color: Color(0xFFE2E8F0), width: 1),
              ),
            ),
            child: Column(
              children: [
                // Top Header with App Logo Badge
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [
                              AppColors.accentGradientStart,
                              AppColors.accentGradientEnd
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: const [
                            BoxShadow(
                              color: AppColors.shadowGlow,
                              blurRadius: 12,
                              offset: Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.description_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ),
                      if (isWide) ...[
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Serea',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                  letterSpacing: -0.5,
                                ),
                              ),
                              Text(
                                'AI Document Suite',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.textTertiary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),

                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                const SizedBox(height: 12),

                // Nav Items List
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: _destinations.length,
                    itemBuilder: (context, index) {
                      final item = _destinations[index];
                      final isSelected = index == selectedIndex;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: _SidebarTile(
                          item: item,
                          isSelected: isSelected,
                          isWide: isWide,
                          onTap: () => onDestinationSelected(index),
                        ),
                      );
                    },
                  ),
                ),

                // Bottom Status Footer Card (AI Status)
                if (isWide)
                  Container(
                    margin: const EdgeInsets.all(12),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.success,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.success,
                                blurRadius: 6,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Offline AI Ready',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                'Qwen 2.5 Engine',
                                style: TextStyle(
                                  fontSize: 10,
                                  color: AppColors.textTertiary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          // Main Screen Content Area
          Expanded(
            child: Container(
              color: AppColors.background,
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarTile extends StatefulWidget {
  const _SidebarTile({
    required this.item,
    required this.isSelected,
    required this.isWide,
    required this.onTap,
  });

  final _NavItem item;
  final bool isSelected;
  final bool isWide;
  final VoidCallback onTap;

  @override
  State<_SidebarTile> createState() => _SidebarTileState();
}

class _SidebarTileState extends State<_SidebarTile> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 44,
          decoration: BoxDecoration(
            gradient: widget.isSelected
                ? const LinearGradient(
                    colors: [
                      AppColors.accentGradientStart,
                      AppColors.accentGradientEnd
                    ],
                  )
                : null,
            color: widget.isSelected
                ? null
                : (_isHovered
                    ? const Color(0xFFF1F5F9)
                    : Colors.transparent),
            borderRadius: BorderRadius.circular(12),
            boxShadow: widget.isSelected
                ? const [
                    BoxShadow(
                      color: AppColors.shadowGlow,
                      blurRadius: 10,
                      offset: Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              const SizedBox(width: 14),
              Icon(
                widget.isSelected
                    ? widget.item.selectedIcon
                    : widget.item.icon,
                color: widget.isSelected
                    ? Colors.white
                    : (_isHovered
                        ? AppColors.accent
                        : AppColors.iconSecondary),
                size: 20,
              ),
              if (widget.isWide) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.item.label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          widget.isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: widget.isSelected
                          ? Colors.white
                          : (_isHovered
                              ? AppColors.textPrimary
                              : AppColors.textSecondary),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Mobile: Bottom Navigation + Content ─────────────────────────────

class _MobileLayout extends StatelessWidget {
  const _MobileLayout({
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.child,
  });

  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: child,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: AppColors.card,
          border: Border(
            top: BorderSide(
              color: AppColors.divider.withValues(alpha: 0.5),
              width: 0.5,
            ),
          ),
        ),
        child: NavigationBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          indicatorColor: AppColors.surface,
          selectedIndex: selectedIndex,
          onDestinationSelected: onDestinationSelected,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          height: 72,
          destinations: _destinations.map((d) {
            return NavigationDestination(
              icon: Icon(d.icon, color: AppColors.iconSecondary),
              selectedIcon: Icon(d.selectedIcon, color: AppColors.accent),
              label: d.label,
            );
          }).toList(),
        ),
      ),
    );
  }
}
