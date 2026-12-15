import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

class DateTimeUtils {
  DateTimeUtils._();

  static final DateFormat _dateKeyFormat = DateFormat('yyyy-MM-dd');
  static final DateFormat _shortDateFormat = DateFormat('MMM d, yyyy');
  static final DateFormat _longDateFormat = DateFormat('d MMMM yyyy');
  static final DateFormat _weekdayShortFormat = DateFormat('EEE, MMM d');

  static String toDateKey(DateTime date) =>
      _dateKeyFormat.format(DateTime(date.year, date.month, date.day));

  static DateTime fromDateKey(String dateKey) {
    final parts = dateKey.split('-');
    if (parts.length != 3) return DateTime.now();
    return DateTime(
      int.tryParse(parts[0]) ?? DateTime.now().year,
      int.tryParse(parts[1]) ?? DateTime.now().month,
      int.tryParse(parts[2]) ?? DateTime.now().day,
    );
  }

  static String todayDateKey() => toDateKey(DateTime.now());

  static String formatShortDate(DateTime date) => _shortDateFormat.format(date);

  static String formatLongDate(DateTime date) => _longDateFormat.format(date);

  static String formatWeekdayDate(DateTime date) =>
      _weekdayShortFormat.format(date);

  static String formatDateKeyReadable(String dateKey) {
    final today = todayDateKey();
    if (dateKey == today) return 'Today';
    final tomorrow = toDateKey(DateTime.now().add(const Duration(days: 1)));
    if (dateKey == tomorrow) return 'Tomorrow';
    final yesterday = toDateKey(
      DateTime.now().subtract(const Duration(days: 1)),
    );
    if (dateKey == yesterday) return 'Yesterday';
    return formatShortDate(fromDateKey(dateKey));
  }

  static int minutesFromTimeOfDay(TimeOfDay time) =>
      time.hour * 60 + time.minute;

  static TimeOfDay timeOfDayFromMinutes(int totalMinutes) {
    final clamped = totalMinutes.clamp(0, 23 * 60 + 59);
    return TimeOfDay(hour: clamped ~/ 60, minute: clamped % 60);
  }

  static String formatMinutes(int totalMinutes) {
    final safeMinutes = totalMinutes.clamp(0, 24 * 60 - 1);
    final hour24 = safeMinutes ~/ 60;
    final minute = safeMinutes % 60;
    final period = hour24 >= 12 ? 'PM' : 'AM';
    final hour12 = hour24 == 0
        ? 12
        : hour24 > 12
        ? hour24 - 12
        : hour24;
    final hStr = hour12.toString().padLeft(2, '0');
    final mStr = minute.toString().padLeft(2, '0');
    return '$hStr:$mStr $period';
  }

  static String formatTimeRange(int startMinutes, int endMinutes) {
    return '${formatMinutes(startMinutes)} – ${formatMinutes(endMinutes)}';
  }

  static String formatDuration(int minutes) {
    if (minutes < 60) return '$minutes min';
    final hrs = minutes ~/ 60;
    final mins = minutes % 60;
    if (mins == 0) return '$hrs hr';
    return '$hrs hr $mins min';
  }
}
