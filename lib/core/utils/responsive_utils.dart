/// Responsive layout utilities for DocFusion AI.
///
/// Provides breakpoint detection and an [AdaptiveBuilder] widget
/// that renders different layouts for mobile, tablet, and desktop.
import 'package:flutter/material.dart';

import '../constants/app_constants.dart';

/// Device form factor categories.
enum DeviceType { mobile, tablet, desktop }

/// Detects the current device type based on screen width.
DeviceType getDeviceType(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  if (width >= AppConstants.breakpointDesktop) return DeviceType.desktop;
  if (width >= AppConstants.breakpointTablet) return DeviceType.tablet;
  return DeviceType.mobile;
}

/// Returns `true` when the layout should show desktop navigation (rail + side panel).
bool isDesktopLayout(BuildContext context) {
  return MediaQuery.sizeOf(context).width >= AppConstants.breakpointTablet;
}

/// Returns the appropriate page padding for the current device type.
double getPagePadding(BuildContext context) {
  switch (getDeviceType(context)) {
    case DeviceType.desktop:
      return AppConstants.pagePaddingDesktop;
    case DeviceType.tablet:
      return AppConstants.pagePaddingTablet;
    case DeviceType.mobile:
      return AppConstants.pagePaddingMobile;
  }
}

/// Returns the number of grid columns for document grids.
int getGridColumns(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  if (width >= 1400) return AppConstants.gridColumnsWide;
  if (width >= AppConstants.breakpointDesktop) {
    return AppConstants.gridColumnsDesktop;
  }
  if (width >= AppConstants.breakpointTablet) {
    return AppConstants.gridColumnsTablet;
  }
  return AppConstants.gridColumnsMobile;
}

/// Adaptive builder widget that renders different content based on screen size.
///
/// Provide at minimum [mobile]. If [tablet] or [desktop] are null,
/// the next smaller breakpoint builder is used as fallback.
class AdaptiveBuilder extends StatelessWidget {
  const AdaptiveBuilder({
    super.key,
    required this.mobile,
    this.tablet,
    this.desktop,
  });

  final Widget Function(BuildContext context) mobile;
  final Widget Function(BuildContext context)? tablet;
  final Widget Function(BuildContext context)? desktop;

  @override
  Widget build(BuildContext context) {
    switch (getDeviceType(context)) {
      case DeviceType.desktop:
        return (desktop ?? tablet ?? mobile)(context);
      case DeviceType.tablet:
        return (tablet ?? mobile)(context);
      case DeviceType.mobile:
        return mobile(context);
    }
  }
}
