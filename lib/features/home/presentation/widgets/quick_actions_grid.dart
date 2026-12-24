/// Quick actions grid — upload, scan (future), recent, favorites shortcuts.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/routing/app_router.dart';

class QuickActionsGrid extends StatelessWidget {
  const QuickActionsGrid({super.key, this.onUpload, this.onScan});

  final VoidCallback? onUpload;

  /// Phone only: OCR Scan opens the camera scanner instead of the converter.
  final VoidCallback? onScan;

  static const _actions = [
    _QuickAction(
      icon: Icons.upload_file_rounded,
      label: 'Upload',
      color: Color(0xFF6366F1),
    ),
    _QuickAction(
      icon: Icons.edit_note_rounded,
      label: 'PDF Editor',
      color: Color(0xFF3B82F6),
      route: AppRoutes.pdfEditor,
    ),
    _QuickAction(
      icon: Icons.document_scanner_rounded,
      label: 'OCR Scan',
      color: Color(0xFF8B5CF6),
      route: AppRoutes.converter,
    ),
    _QuickAction(
      icon: Icons.merge_type_rounded,
      label: 'PDF Organize',
      color: Color(0xFFEC4899),
      route: AppRoutes.pdfOrganizer,
    ),
    _QuickAction(
      icon: Icons.transform_rounded,
      label: 'Convert',
      color: Color(0xFF10B981),
      route: AppRoutes.converter,
    ),
    _QuickAction(
      icon: Icons.access_time_rounded,
      label: 'Recent',
      color: Color(0xFF0EA5E9),
      route: AppRoutes.recent,
    ),
    _QuickAction(
      icon: Icons.star_rounded,
      label: 'Favorites',
      color: Color(0xFFF59E0B),
      route: AppRoutes.favorites,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 108,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _actions.length,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (context, index) {
          final action = _actions[index];
          return _QuickActionCard(
            action: action,
            onTap: () {
              if (action.comingSoon) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('${action.label} feature will be available in a future update!'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              } else if (action.label == 'Upload') {
                onUpload?.call();
              } else if (action.label == 'OCR Scan' && onScan != null) {
                onScan!.call();
              } else if (action.route != null) {
                context.go(action.route!);
              }
            },
          );
        },
      ),
    );
  }
}

class _QuickAction {
  final IconData icon;
  final String label;
  final Color color;
  final String? route;
  final bool comingSoon;

  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    this.route,
    this.comingSoon = false,
  });
}

class _QuickActionCard extends StatefulWidget {
  const _QuickActionCard({required this.action, this.onTap});

  final _QuickAction action;
  final VoidCallback? onTap;

  @override
  State<_QuickActionCard> createState() => _QuickActionCardState();
}

class _QuickActionCardState extends State<_QuickActionCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: AppConstants.animFast,
          curve: Curves.easeOutCubic,
          width: 108,
          transform: Matrix4.diagonal3Values(
            _isHovered ? 1.04 : 1.0,
            _isHovered ? 1.04 : 1.0,
            1.0,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _isHovered
                  ? widget.action.color.withValues(alpha: 0.5)
                  : const Color(0xFFE2E8F0),
              width: _isHovered ? 1.5 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: _isHovered
                    ? widget.action.color.withValues(alpha: 0.18)
                    : const Color(0x060F172A),
                blurRadius: _isHovered ? 16 : 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: AppConstants.animFast,
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      widget.action.color.withValues(alpha: 0.15),
                      widget.action.color.withValues(alpha: 0.08),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  widget.action.icon,
                  color: widget.action.color,
                  size: 22,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                widget.action.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: widget.action.comingSoon
                      ? AppColors.textTertiary
                      : AppColors.textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
