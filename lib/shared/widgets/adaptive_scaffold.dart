/// Adaptive scaffold that switches between bottom navigation (mobile)
/// and a navigation rail (desktop/tablet).
///
/// This is the shell for the main app, wrapping all tabbed routes.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/responsive_utils.dart';
import '../../core/routing/app_router.dart';
import '../../features/scanner/presentation/start_scan.dart';

/// Navigation destinations shared between bottom nav and rail.
const _destinations = [
  _NavItem(
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
    label: 'Home',
    path: AppRoutes.home,
  ),
  _NavItem(
    icon: Icons.edit_note_outlined,
    selectedIcon: Icons.edit_note_rounded,
    label: 'PDF Editor',
    path: AppRoutes.pdfEditor,
  ),
  _NavItem(
    icon: Icons.transform_outlined,
    selectedIcon: Icons.transform_rounded,
    label: 'Converter',
    path: AppRoutes.converter,
  ),
  _NavItem(
    icon: Icons.handyman_outlined,
    selectedIcon: Icons.handyman_rounded,
    label: 'Tools',
    path: AppRoutes.tools,
  ),
  _NavItem(
    icon: Icons.auto_awesome_outlined,
    selectedIcon: Icons.auto_awesome_rounded,
    label: 'AI Assistant',
    path: AppRoutes.aiDashboard,
  ),
  _NavItem(
    icon: Icons.access_time_outlined,
    selectedIcon: Icons.access_time_filled,
    label: 'Recent',
    path: AppRoutes.recent,
  ),
  _NavItem(
    icon: Icons.star_outline_rounded,
    selectedIcon: Icons.star_rounded,
    label: 'Favorites',
    path: AppRoutes.favorites,
  ),
  _NavItem(
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings_rounded,
    label: 'Settings',
    path: AppRoutes.settings,
  ),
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

    return _PhoneLayout(child: child);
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
                              AppColors.accentGradientEnd,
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
                      horizontal: 14,
                      vertical: 12,
                    ),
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
            child: Container(color: AppColors.background, child: child),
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
                      AppColors.accentGradientEnd,
                    ],
                  )
                : null,
            color: widget.isSelected
                ? null
                : (_isHovered ? const Color(0xFFF1F5F9) : Colors.transparent),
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
                widget.isSelected ? widget.item.selectedIcon : widget.item.icon,
                color: widget.isSelected
                    ? Colors.white
                    : (_isHovered ? AppColors.accent : AppColors.iconSecondary),
                size: 20,
              ),
              if (widget.isWide) ...[
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.item.label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: widget.isSelected
                          ? FontWeight.w700
                          : FontWeight.w500,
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

// ── Phone: Home · Tools · (camera) · AI · Files ─────────────────────

const _phoneTabs = [
  _NavItem(
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
    label: 'Home',
    path: AppRoutes.home,
  ),
  _NavItem(
    icon: Icons.handyman_outlined,
    selectedIcon: Icons.handyman_rounded,
    label: 'Tools',
    path: AppRoutes.tools,
  ),
  _NavItem(
    icon: Icons.auto_awesome_outlined,
    selectedIcon: Icons.auto_awesome_rounded,
    label: 'AI',
    path: AppRoutes.aiDashboard,
  ),
  _NavItem(
    icon: Icons.folder_outlined,
    selectedIcon: Icons.folder_rounded,
    label: 'Files',
    path: AppRoutes.recent,
  ),
];

/// Which phone tab to highlight for [location], including screens pushed
/// from a tab (e.g. the PDF editor highlights Tools).
int phoneTabIndexFor(String location) {
  const tools = {
    AppRoutes.tools,
    AppRoutes.pdfEditor,
    AppRoutes.converter,
    AppRoutes.pdfOrganizer,
  };
  const ai = {
    AppRoutes.aiDashboard,
    AppRoutes.semanticSearch,
    AppRoutes.studyBookGenerator,
    AppRoutes.questionPaperGenerator,
  };
  const files = {AppRoutes.recent, AppRoutes.favorites};
  if (tools.contains(location)) return 1;
  if (ai.contains(location)) return 2;
  if (files.contains(location)) return 3;
  return 0;
}

class _PhoneLayout extends ConsumerWidget {
  const _PhoneLayout({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = phoneTabIndexFor(GoRouterState.of(context).uri.path);
    Widget tab(int i) => Expanded(
      child: _PhoneTab(
        item: _phoneTabs[i],
        selected: i == selected,
        onTap: () => context.go(_phoneTabs[i].path),
      ),
    );
    return Scaffold(
      body: child,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          height: 68,
          margin: const EdgeInsets.fromLTRB(14, 6, 14, 10),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(34),
            border: Border.all(color: AppColors.divider),
            boxShadow: const [
              BoxShadow(
                color: AppColors.shadowMedium,
                blurRadius: 24,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Stack(
            children: [
              // The camera sits in the middle, so AI and Files are slots 3, 4.
              Positioned.fill(
                child: LiquidPill(
                  slot: selected < 2 ? selected : selected + 1,
                  slots: 5,
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: Row(
                  children: [
                    tab(0),
                    tab(1),
                    Expanded(
                      child: Center(
                        child: _CameraButton(
                          onTap: () => startScan(context, ref),
                        ),
                      ),
                    ),
                    tab(2),
                    tab(3),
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

/// The highlight behind the chosen tab. It flows like a drop: the front edge
/// runs ahead, the back edge follows, and it thins while it is stretched.
class LiquidPill extends StatefulWidget {
  const LiquidPill({super.key, required this.slot, required this.slots});

  final int slot;
  final int slots;

  @override
  State<LiquidPill> createState() => _LiquidPillState();
}

class _LiquidPillState extends State<LiquidPill>
    with SingleTickerProviderStateMixin {
  late final _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 480),
    value: 1,
  );
  late double _from = widget.slot.toDouble();

  static const _front = Interval(0, 0.65, curve: Curves.easeOutCubic);
  static const _back = Interval(0.2, 1, curve: Curves.easeOutBack);

  /// Left and right edges, counted in slots.
  (double, double) _edges() {
    final to = widget.slot.toDouble();
    double at(Curve curve) =>
        _from + (to - _from) * curve.transform(_move.value);
    return to >= _from
        ? (at(_back), at(_front) + 1)
        : (at(_front), at(_back) + 1);
  }

  @override
  void didUpdateWidget(LiquidPill old) {
    super.didUpdateWidget(old);
    if (old.slot == widget.slot) return;
    _from = old.slot.toDouble();
    if (MediaQuery.disableAnimationsOf(context)) {
      _move.value = 1;
    } else {
      _move.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => AnimatedBuilder(
      animation: _move,
      builder: (context, _) {
        final slot = box.maxWidth / widget.slots;
        final (left, right) = _edges();
        final thinner = ((right - left - 1) * 5).clamp(0.0, 12.0);
        return Stack(
          children: [
            Positioned(
              left: left * slot + 5,
              width: ((right - left) * slot - 10).clamp(0.0, box.maxWidth),
              top: 6 + thinner,
              bottom: 6 + thinner,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(28),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _PhoneTab extends StatelessWidget {
  const _PhoneTab({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.accent : AppColors.iconSecondary;
    return Semantics(
      button: true,
      selected: selected,
      child: InkResponse(
        onTap: onTap,
        highlightShape: BoxShape.rectangle,
        // The flowing pill is the feedback.
        highlightColor: Colors.transparent,
        splashColor: Colors.transparent,
        containedInkWell: true,
        borderRadius: BorderRadius.circular(28),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: selected ? 1.12 : 1,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutBack,
              child: Icon(
                selected ? item.selectedIcon : item.icon,
                color: color,
                size: 23,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              item.label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 12,
                color: color,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CameraButton extends StatelessWidget {
  const _CameraButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Scan document',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 54,
          height: 54,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [
                AppColors.accentGradientStart,
                AppColors.accentGradientEnd,
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.shadowGlow,
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: const Icon(
            Icons.document_scanner_rounded,
            color: Colors.white,
            size: 26,
          ),
        ),
      ),
    );
  }
}
