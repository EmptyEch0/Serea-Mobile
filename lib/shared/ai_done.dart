/// The in-app notification for when the AI finishes behind your back.
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_colors.dart';

/// Shows [message] with a button that opens [path], on whatever screen the
/// user is now. Nothing if that is [path] already: the answer is right there.
void notifyAiDone(GoRouter? router, String message, String path) {
  final delegate = router?.routerDelegate;
  final context = delegate?.navigatorKey.currentContext;
  if (router == null || delegate == null || context == null) return;
  if (delegate.currentConfiguration.lastOrNull?.matchedLocation == path) return;
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 8),
      persist: false,
      content: Row(
        children: [
          const Icon(Icons.auto_awesome_rounded, size: 20, color: AppColors.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
      action: SnackBarAction(label: 'Open', onPressed: () => router.push(path)),
    ));
}
