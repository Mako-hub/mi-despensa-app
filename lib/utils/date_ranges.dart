import 'package:flutter/material.dart';

/// [range] con días completos: del comienzo del primero al final del último.
DateTimeRange fullDays(DateTimeRange range) => DateTimeRange(
      start: DateUtils.dateOnly(range.start),
      end: DateTime(
          range.end.year, range.end.month, range.end.day, 23, 59, 59, 999),
    );

/// Los últimos [days] días, contando el de [now].
DateTimeRange lastDays(DateTime now, int days) => fullDays(DateTimeRange(
      start: DateTime(now.year, now.month, now.day - days + 1),
      end: now,
    ));
