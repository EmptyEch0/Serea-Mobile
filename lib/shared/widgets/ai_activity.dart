/// What the AI is doing right now: a liquid orb with moving dots while it
/// thinks, then the answer as it is being written.
import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'markdown_text.dart';

class AiActivity extends StatefulWidget {
  const AiActivity({super.key, this.label = 'Thinking', this.answer = ''});

  /// Shown until [answer] has text.
  final String label;
  final String answer;

  @override
  State<AiActivity> createState() => _AiActivityState();
}

class _AiActivityState extends State<AiActivity>
    with SingleTickerProviderStateMixin {
  late final _motion =
      AnimationController(vsync: this, duration: const Duration(seconds: 4));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // "Remove animations" in the phone's accessibility settings.
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.stop();
    } else if (!_motion.isAnimating) {
      _motion.repeat();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final answering = widget.answer.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RepaintBoundary(
            child: CustomPaint(size: const Size.square(36), painter: _Orb(_motion)),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              alignment: Alignment.topLeft,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(4),
                    topRight: Radius.circular(20),
                    bottomLeft: Radius.circular(20),
                    bottomRight: Radius.circular(20),
                  ),
                ),
                child: answering
                    ? MarkdownText(widget.answer, dense: true)
                    : Semantics(
                        liveRegion: true,
                        label: widget.label,
                        excludeSemantics: true,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                widget.label,
                                style: const TextStyle(
                                    fontSize: 13,
                                    color: AppColors.textSecondary),
                              ),
                            ),
                            const SizedBox(width: 8),
                            RepaintBoundary(
                              child: CustomPaint(
                                  size: const Size(26, 14),
                                  painter: _Dots(_motion)),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The AI failed. Says so, and never shows something else in its place.
class AiFailed extends StatelessWidget {
  const AiFailed(this.message, {super.key, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded,
                size: 48, color: AppColors.error),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
            ),
          ],
        ),
      );
}

/// A drop that keeps changing shape. Every term repeats a whole number of
/// times per cycle, so the loop has no jump.
class _Orb extends CustomPainter {
  _Orb(this.motion) : super(repaint: motion);

  final Animation<double> motion;

  @override
  void paint(Canvas canvas, Size size) {
    final t = motion.value * 2 * pi;
    final center = size.center(Offset.zero);
    Path drop(double radius, double phase) {
      final points = [
        for (var i = 0; i < 60; i++)
          () {
            final a = i / 60 * 2 * pi;
            final r = radius *
                (1 +
                    0.10 * sin(3 * a + 2 * t + phase) +
                    0.07 * sin(2 * a - 3 * t + phase));
            return center + Offset(cos(a), sin(a)) * r;
          }(),
      ];
      return Path()..addPolygon(points, true);
    }

    final radius = size.shortestSide * 0.36;
    canvas.drawPath(
      drop(radius * 1.22, 1.5),
      Paint()..color = AppColors.secondaryAccent.withValues(alpha: 0.25),
    );
    canvas.drawPath(
      drop(radius, 0),
      Paint()
        ..shader = LinearGradient(
          colors: const [AppColors.secondaryAccent, AppColors.accentGradientEnd],
          transform: GradientRotation(t),
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  @override
  bool shouldRepaint(_Orb old) => old.motion != motion;
}

class _Dots extends CustomPainter {
  _Dots(this.motion) : super(repaint: motion);

  final Animation<double> motion;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < 3; i++) {
      final up = max(0.0, sin(motion.value * 8 * pi - i * 0.8));
      canvas.drawCircle(
        Offset(3.0 + i * 10, size.height - 4 - up * 6),
        2.6,
        Paint()..color = AppColors.accent.withValues(alpha: 0.45 + 0.55 * up),
      );
    }
  }

  @override
  bool shouldRepaint(_Dots old) => old.motion != motion;
}
