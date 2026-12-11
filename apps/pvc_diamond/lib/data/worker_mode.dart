import 'package:flutter/foundation.dart';

import 'database.dart';
import 'device_settings.dart';

/// «وضع العامل» (AGENT-016 part 4): a per-device switch. When on, the home
/// screen shows only the orders (read only), the measurement sheet, the cut
/// plans with the saw mode and the appointments; every screen and section
/// with money checks [WorkerMode.of] through `NotForWorker` and shows
/// nothing of it. Turning it on needs the owner PIN to be set (it locks the
/// owner screens at once); leaving it needs the PIN typed.
///
/// Kept in `device_settings` (never in a backup): a restored backup on a
/// workshop computer does not switch it into worker mode, and the reverse.
class WorkerMode {
  WorkerMode._(this.db);
  static final _modes = Expando<WorkerMode>('worker mode');

  /// One per open database = per app session.
  factory WorkerMode.of(AppDatabase db) => _modes[db] ??= WorkerMode._(db);

  static const key = 'worker_mode';
  final AppDatabase db;

  /// Null until [load] read the device setting.
  final ValueNotifier<bool?> active = ValueNotifier(null);

  /// Reads the device setting once. Anything but a clean «off» reads as on,
  /// so a damaged row never shows money on a worker's device.
  Future<bool> load() async {
    final known = active.value;
    if (known != null) return known;
    bool on;
    try {
      final j = await DeviceSettings(db).read(key);
      on =
          j != null &&
          !(j.length == 2 && j['version'] == 1 && j['on'] == false);
    } on FormatException {
      on = true;
    }
    active.value = on;
    return on;
  }

  /// Turns worker mode on and locks the owner screens. Refused without an
  /// owner PIN: there would be no way to keep a worker from leaving.
  Future<void> enable() async {
    final lock = OwnerLock.of(db);
    if (!await lock.hasPin()) {
      throw const FormatException(
        'عيّن رمز صاحب الورشة أولاً؛ بدونه يستطيع أي أحد الخروج من وضع العامل.',
      );
    }
    await DeviceSettings(db).write(key, {'version': 1, 'on': true});
    lock.lock();
    active.value = true;
  }

  /// Leaves worker mode; the caller asks for the PIN first
  /// (`requireOwner`). Refused while the owner screens are locked.
  Future<void> disable() async {
    if (!await OwnerLock.of(db).isOpen()) {
      throw const FormatException(
        'الخروج من وضع العامل يحتاج رمز صاحب الورشة.',
      );
    }
    await DeviceSettings(db).write(key, {'version': 1, 'on': false});
    active.value = false;
  }
}
