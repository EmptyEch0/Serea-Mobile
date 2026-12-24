/// Date formatting utilities for DocFusion AI.
///
/// Provides human-friendly date strings like "Today", "Yesterday",
/// "3 days ago", and standard formatted dates.
import 'package:intl/intl.dart';

abstract final class AppDateUtils {
  /// Formats a date relative to now: "Today", "Yesterday", "3 days ago", etc.
  static String relativeDate(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final diff = today.difference(target).inDays;

    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    if (diff < 7) return '$diff days ago';
    if (diff < 30) {
      final weeks = (diff / 7).floor();
      return weeks == 1 ? '1 week ago' : '$weeks weeks ago';
    }
    if (diff < 365) {
      final months = (diff / 30).floor();
      return months == 1 ? '1 month ago' : '$months months ago';
    }
    return DateFormat.yMMMd().format(date);
  }

  /// Returns a formatted date string like "Jul 6, 2026".
  static String formatDate(DateTime date) {
    return DateFormat.yMMMd().format(date);
  }

  /// Returns date + time: "Jul 6, 2026 at 3:45 PM".
  static String formatDateTime(DateTime date) {
    return '${DateFormat.yMMMd().format(date)} at ${DateFormat.jm().format(date)}';
  }

  /// Returns a time-based greeting ("Good Morning", "Good Afternoon", etc.).
  static String greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  /// Returns today's date in a nice format: "Sunday, July 6".
  static String todayFormatted() {
    return DateFormat('EEEE, MMMM d').format(DateTime.now());
  }
}
