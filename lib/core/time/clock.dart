import 'package:timezone/data/latest.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import 'calendar_date.dart';

abstract interface class Clock {
  DateTime now();
  CalendarDate today();
}

/// Production time boundary; domain code receives Clock by constructor.
final class VietnamClock implements Clock {
  VietnamClock() {
    tz_data.initializeTimeZones();
    _location = tz.getLocation('Asia/Ho_Chi_Minh');
  }

  late final tz.Location _location;

  @override
  DateTime now() => tz.TZDateTime.now(_location);

  @override
  CalendarDate today() => CalendarDate.fromDateTime(now());
}

final class FixedClock implements Clock {
  FixedClock(DateTime instant) {
    tz_data.initializeTimeZones();
    _instant = tz.TZDateTime.from(instant, tz.getLocation('Asia/Ho_Chi_Minh'));
  }

  late final DateTime _instant;

  @override
  DateTime now() => _instant;

  @override
  CalendarDate today() => CalendarDate.fromDateTime(_instant);
}
