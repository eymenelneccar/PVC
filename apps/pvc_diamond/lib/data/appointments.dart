import 'package:drift/drift.dart';

import 'database.dart';
import 'order_repository.dart';

/// What the team goes to do (#85).
enum AppointmentKind {
  measure('قياس'),
  delivery('تسليم'),
  install('تركيب');

  const AppointmentKind(this.label);
  final String label;
}

/// Where an appointment stands. Only upcoming ones count in alerts and
/// overlap warnings.
enum AppointmentStatus {
  upcoming('قادم'),
  done('تم'),
  postponed('أُجّل');

  const AppointmentStatus(this.label);
  final String label;
}

/// Arabic month names as said in Syria (Levantine names).
const arabicMonths = [
  'كانون الثاني',
  'شباط',
  'آذار',
  'نيسان',
  'أيار',
  'حزيران',
  'تموز',
  'آب',
  'أيلول',
  'تشرين الأول',
  'تشرين الثاني',
  'كانون الأول',
];

/// Week days from Saturday (the workshop's first day of the week).
const arabicWeekdays = [
  'السبت',
  'الأحد',
  'الاثنين',
  'الثلاثاء',
  'الأربعاء',
  'الخميس',
  'الجمعة',
];

/// Index of [d] in [arabicWeekdays] (Saturday = 0).
int saturdayIndex(DateTime d) => (d.weekday + 1) % 7;

/// The Saturday that starts the week of [d] (midnight, local).
DateTime weekStart(DateTime d) {
  final day = DateTime(d.year, d.month, d.day);
  return DateTime(day.year, day.month, day.day - saturdayIndex(day));
}

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

/// «السبت 13 شباط 2027».
String dayLabel(DateTime d, {bool year = true}) =>
    '${arabicWeekdays[saturdayIndex(d)]} ${d.day} ${arabicMonths[d.month - 1]}'
    '${year ? ' ${d.year}' : ''}';

/// «9:30 صباحاً» / «4:00 مساءً».
String timeLabel(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  return '$h:$m ${d.hour < 12 ? 'صباحاً' : 'مساءً'}';
}

/// «ساعة ونص», «3 ساعات» …
String durationLabel(int minutes) {
  final h = minutes ~/ 60;
  final m = minutes % 60;
  final hours = switch (h) {
    0 => '',
    1 => 'ساعة',
    2 => 'ساعتين',
    _ when h <= 10 => '$h ساعات',
    _ => '$h ساعة',
  };
  if (m == 0) return hours;
  if (h == 0) return '$m دقيقة';
  if (m == 30) return '$hours ونص';
  return '$hours و$m دقيقة';
}

/// One appointment. [startsAt] is the workshop's wall-clock time (stored as
/// local `YYYY-MM-DDTHH:MM`, so a device time-zone change never moves it).
class Appointment {
  Appointment({
    required this.id,
    required this.orderId,
    required this.kind,
    required this.startsAt,
    required this.durationMinutes,
    required this.team,
    required this.address,
    required this.notes,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });
  final int id;
  final int orderId;
  final AppointmentKind kind;
  final DateTime startsAt;
  final int durationMinutes;
  final String team;
  final String address;
  final String notes;
  final AppointmentStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;

  DateTime get endsAt => startsAt.add(Duration(minutes: durationMinutes));
}

/// An appointment with its order and customer, for lists and sharing.
class AppointmentView {
  const AppointmentView(
    this.appointment, {
    required this.orderTitle,
    required this.customerId,
    required this.customerName,
    required this.customerPhone,
  });
  final Appointment appointment;
  final String orderTitle;
  final int customerId;
  final String customerName;
  final String customerPhone;
  int get id => appointment.id;
}

/// Same team, compared without case and extra spaces. Empty means nobody is
/// named, so it never clashes.
String teamKey(String team) =>
    team.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

/// Upcoming appointments of the same team whose times overlap.
bool clash(Appointment a, Appointment b) =>
    a.id != b.id &&
    a.status == AppointmentStatus.upcoming &&
    b.status == AppointmentStatus.upcoming &&
    teamKey(a.team).isNotEmpty &&
    teamKey(a.team) == teamKey(b.team) &&
    a.startsAt.isBefore(b.endsAt) &&
    b.startsAt.isBefore(a.endsAt);

/// The short text for the customer («مشاركة الموعد»). No prices, no notes.
String appointmentShareText(AppointmentView v) {
  final a = v.appointment;
  final hello = v.customerName.trim().isEmpty
      ? 'مرحباً،'
      : 'مرحباً ${v.customerName.trim()}،';
  final address = a.address.trim().isEmpty ? '' : '\nالعنوان: ${a.address}';
  return '$hello\nموعد ${a.kind.label} شبابيكم يوم ${dayLabel(a.startsAt)} '
      'الساعة ${timeLabel(a.startsAt)}.$address';
}

String _wall(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_pad(d.month)}-${_pad(d.day)}'
    'T${_pad(d.hour)}:${_pad(d.minute)}';
String _pad(int v) => v.toString().padLeft(2, '0');
final _wallPattern = RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$');

DateTime _fromWall(String s) {
  if (!_wallPattern.hasMatch(s)) throw const FormatException('time');
  final d = DateTime.parse(s);
  if (_wall(d) != s) throw const FormatException('time');
  return d;
}

/// The appointments of the orders (raw SQL table `appointments`, schema 10).
/// Deleting an order deletes its appointments.
class AppointmentRepository {
  AppointmentRepository(this.db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;
  final AppDatabase db;
  final DateTime Function() _clock;

  static const minMinutes = 15;
  static const maxMinutes = 24 * 60;

  static Future<void> createTable(AppDatabase db) async {
    await db.customStatement(
      'CREATE TABLE IF NOT EXISTS appointments ('
      'id INTEGER PRIMARY KEY AUTOINCREMENT, '
      'order_id INTEGER NOT NULL REFERENCES orders(id) ON DELETE CASCADE, '
      "kind TEXT NOT NULL CHECK(kind IN ('measure','delivery','install')), "
      'starts_at TEXT NOT NULL CHECK(length(starts_at) = 16), '
      'duration_min INTEGER NOT NULL '
      'CHECK(duration_min BETWEEN $minMinutes AND $maxMinutes), '
      'team TEXT NOT NULL, '
      'address TEXT NOT NULL, '
      'notes TEXT NOT NULL, '
      'status TEXT NOT NULL '
      "CHECK(status IN ('upcoming','done','postponed')), "
      'created_at INTEGER NOT NULL, '
      'updated_at INTEGER NOT NULL)',
    );
    await db.customStatement(
      'CREATE INDEX IF NOT EXISTS appointments_starts ON appointments '
      '(starts_at)',
    );
  }

  static String _text(String v, int max, String label) {
    final t = v.trim();
    if (t.length > max) {
      throw FormatException('$label أطول من $max حرفاً.');
    }
    return t;
  }

  /// A team name is one line with single spaces, so «فريق  سامي» and
  /// «فريق سامي» are stored (and shown) the same.
  static String _oneLine(String v) => v.trim().replaceAll(RegExp(r'\s+'), ' ');

  static void _checkMinutes(int minutes) {
    if (minutes < minMinutes || minutes > maxMinutes) {
      throw const FormatException('مدة الموعد بين ربع ساعة و24 ساعة.');
    }
  }

  Future<int> create({
    required int orderId,
    required AppointmentKind kind,
    required DateTime startsAt,
    required int durationMinutes,
    String team = '',
    String address = '',
    String notes = '',
    AppointmentStatus status = AppointmentStatus.upcoming,
  }) async {
    await OrderRepository(db).order(orderId);
    _checkMinutes(durationMinutes);
    final now = _clock().millisecondsSinceEpoch;
    return db.customInsert(
      'INSERT INTO appointments (order_id, kind, starts_at, duration_min, '
      'team, address, notes, status, created_at, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      variables: [
        Variable.withInt(orderId),
        Variable.withString(kind.name),
        Variable.withString(_wall(startsAt)),
        Variable.withInt(durationMinutes),
        Variable.withString(_text(_oneLine(team), 80, 'اسم الفريق')),
        Variable.withString(_text(address, 200, 'العنوان')),
        Variable.withString(_text(notes, 1000, 'الملاحظات')),
        Variable.withString(status.name),
        Variable.withInt(now),
        Variable.withInt(now),
      ],
    );
  }

  Future<void> update(
    int id, {
    required int orderId,
    required AppointmentKind kind,
    required DateTime startsAt,
    required int durationMinutes,
    required String team,
    required String address,
    required String notes,
    required AppointmentStatus status,
  }) async {
    await OrderRepository(db).order(orderId);
    _checkMinutes(durationMinutes);
    final n = await db.customUpdate(
      'UPDATE appointments SET order_id = ?, kind = ?, starts_at = ?, '
      'duration_min = ?, team = ?, address = ?, notes = ?, status = ?, '
      'updated_at = ? WHERE id = ?',
      variables: [
        Variable.withInt(orderId),
        Variable.withString(kind.name),
        Variable.withString(_wall(startsAt)),
        Variable.withInt(durationMinutes),
        Variable.withString(_text(_oneLine(team), 80, 'اسم الفريق')),
        Variable.withString(_text(address, 200, 'العنوان')),
        Variable.withString(_text(notes, 1000, 'الملاحظات')),
        Variable.withString(status.name),
        Variable.withInt(_clock().millisecondsSinceEpoch),
        Variable.withInt(id),
      ],
      updateKind: UpdateKind.update,
    );
    if (n != 1) throw const FormatException('الموعد غير موجود.');
  }

  Future<void> setStatus(int id, AppointmentStatus status) async {
    final n = await db.customUpdate(
      'UPDATE appointments SET status = ?, updated_at = ? WHERE id = ?',
      variables: [
        Variable.withString(status.name),
        Variable.withInt(_clock().millisecondsSinceEpoch),
        Variable.withInt(id),
      ],
      updateKind: UpdateKind.update,
    );
    if (n != 1) throw const FormatException('الموعد غير موجود.');
  }

  Future<void> delete(int id) =>
      db.customStatement('DELETE FROM appointments WHERE id = ?', [id]);

  static Appointment _fromRow(Map<String, Object?> r) => Appointment(
    id: r['id']! as int,
    orderId: r['order_id']! as int,
    kind: AppointmentKind.values.byName(r['kind']! as String),
    startsAt: _fromWall(r['starts_at']! as String),
    durationMinutes: r['duration_min']! as int,
    team: r['team']! as String,
    address: r['address']! as String,
    notes: r['notes']! as String,
    status: AppointmentStatus.values.byName(r['status']! as String),
    createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at']! as int),
    updatedAt: DateTime.fromMillisecondsSinceEpoch(r['updated_at']! as int),
  );

  static const _select =
      'SELECT a.*, o.title AS order_title, c.id AS customer_id_, '
      'c.name AS customer_name, c.phone AS customer_phone '
      'FROM appointments a JOIN orders o ON o.id = a.order_id '
      'JOIN customers c ON c.id = o.customer_id ';

  Future<List<AppointmentView>> _views(String where, List<Object> args) async {
    final rows = await db
        .customSelect(
          '$_select$where ORDER BY a.starts_at, a.id',
          variables: [
            for (final a in args)
              a is int ? Variable.withInt(a) : Variable.withString('$a'),
          ],
        )
        .get();
    return [
      for (final r in rows)
        AppointmentView(
          _fromRow(r.data),
          orderTitle: r.data['order_title']! as String,
          customerId: r.data['customer_id_']! as int,
          customerName: r.data['customer_name']! as String,
          customerPhone: r.data['customer_phone']! as String,
        ),
    ];
  }

  Future<AppointmentView> view(int id) async {
    final v = await _views('WHERE a.id = ?', [id]);
    if (v.isEmpty) throw const FormatException('الموعد غير موجود.');
    return v.single;
  }

  /// Appointments starting on the days from [from] up to (not including)
  /// [to] (both taken as calendar days).
  Future<List<AppointmentView>> between(DateTime from, DateTime to) => _views(
    'WHERE a.starts_at >= ? AND a.starts_at < ?',
    [_wall(dayOf(from)), _wall(dayOf(to))],
  );

  Future<List<AppointmentView>> forOrder(int orderId) =>
      _views('WHERE a.order_id = ?', [orderId]);

  /// The order's next upcoming appointment from the start of today.
  Future<AppointmentView?> nextForOrder(int orderId) async {
    final list = await _views(
      "WHERE a.order_id = ? AND a.status = 'upcoming' AND a.starts_at >= ?",
      [orderId, _wall(dayOf(_clock()))],
    );
    return list.isEmpty ? null : list.first;
  }

  /// Other upcoming appointments of the same team overlapping [a] (a draft
  /// with id 0 while it is being written).
  Future<List<AppointmentView>> clashes(Appointment a) async {
    if (teamKey(a.team).isEmpty || a.status != AppointmentStatus.upcoming) {
      return [];
    }
    final near = await between(
      a.startsAt.subtract(const Duration(days: 1)),
      a.endsAt.add(const Duration(days: 1)),
    );
    return [
      for (final v in near)
        if (clash(a, v.appointment)) v,
    ];
  }

  /// Ids of the appointments in [list] that clash with another one.
  static Set<int> clashing(List<AppointmentView> list) => {
    for (final a in list)
      for (final b in list)
        if (clash(a.appointment, b.appointment)) a.id,
  };

  /// Upcoming appointments today and tomorrow (home alerts).
  Future<({int today, int tomorrow})> soon(DateTime now) async {
    final today = dayOf(now);
    final list = await between(today, today.add(const Duration(days: 2)));
    var t = 0;
    var m = 0;
    for (final v in list) {
      if (v.appointment.status != AppointmentStatus.upcoming) continue;
      if (dayOf(v.appointment.startsAt) == today) {
        t++;
      } else {
        m++;
      }
    }
    return (today: t, tomorrow: m);
  }

  // ------------------------------------------------------------- backups

  Future<List<Map<String, Object?>>> exportRows() async {
    final rows = await db
        .customSelect('SELECT * FROM appointments ORDER BY id')
        .get();
    return [
      for (final r in rows)
        {
          'id': r.data['id'],
          'orderId': r.data['order_id'],
          'kind': r.data['kind'],
          'startsAt': r.data['starts_at'],
          'durationMinutes': r.data['duration_min'],
          'team': r.data['team'],
          'address': r.data['address'],
          'notes': r.data['notes'],
          'status': r.data['status'],
          'createdAt': r.data['created_at'],
          'updatedAt': r.data['updated_at'],
        },
    ];
  }

  static const _keys = {
    'id',
    'orderId',
    'kind',
    'startsAt',
    'durationMinutes',
    'team',
    'address',
    'notes',
    'status',
    'createdAt',
    'updatedAt',
  };

  /// Strictly parses [raw] from [exportRows]: every appointment belongs to
  /// an order in the same file. Throws [FormatException].
  static List<Map<String, Object?>> parseRows(
    Object? raw, {
    required Set<int> orderIds,
  }) {
    try {
      final ids = <int>{};
      final out = <Map<String, Object?>>[];
      for (final r in raw! as List) {
        final m = r! as Map<String, Object?>;
        if (m.length != _keys.length || !m.keys.every(_keys.contains)) {
          throw const FormatException('keys');
        }
        final id = m['id']! as int;
        if (id <= 0 || !ids.add(id)) throw const FormatException('id');
        if (!orderIds.contains(m['orderId']! as int)) {
          throw const FormatException('order');
        }
        AppointmentKind.values.byName(m['kind']! as String);
        AppointmentStatus.values.byName(m['status']! as String);
        _fromWall(m['startsAt']! as String);
        _checkMinutes(m['durationMinutes']! as int);
        for (final (k, max) in [
          ('team', 80),
          ('address', 200),
          ('notes', 1000),
        ]) {
          final v = m[k]! as String;
          if (v.length > max || v != v.trim()) {
            throw const FormatException('text');
          }
        }
        for (final k in ['createdAt', 'updatedAt']) {
          if ((m[k]! as int) < 0) throw const FormatException('time');
        }
        out.add(Map.of(m));
      }
      return out;
    } on Object {
      throw const FormatException('بيانات المواعيد غير صالحة.');
    }
  }

  Future<void> clear() => db.customStatement('DELETE FROM appointments');

  Future<void> insertRows(List<Map<String, Object?>> rows) async {
    for (final m in rows) {
      await db.customInsert(
        'INSERT INTO appointments (id, order_id, kind, starts_at, '
        'duration_min, team, address, notes, status, created_at, updated_at) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        variables: [
          Variable.withInt(m['id']! as int),
          Variable.withInt(m['orderId']! as int),
          Variable.withString(m['kind']! as String),
          Variable.withString(m['startsAt']! as String),
          Variable.withInt(m['durationMinutes']! as int),
          Variable.withString(m['team']! as String),
          Variable.withString(m['address']! as String),
          Variable.withString(m['notes']! as String),
          Variable.withString(m['status']! as String),
          Variable.withInt(m['createdAt']! as int),
          Variable.withInt(m['updatedAt']! as int),
        ],
      );
    }
  }

  Future<bool> isEmpty() async =>
      (await db.customSelect('SELECT 1 FROM appointments LIMIT 1').get())
          .isEmpty;
}
