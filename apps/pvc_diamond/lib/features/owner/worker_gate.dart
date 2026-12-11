import 'package:flutter/material.dart';

import '../../data/database.dart';
import '../../data/device_settings.dart';
import '../../data/worker_mode.dart';
import 'owner_pin.dart';

/// The one check every money screen and money section goes through
/// (AGENT-016 part 4): [child] is built only when this device is not in
/// worker mode. In worker mode, and while the setting is still being read,
/// [blocked] is shown instead (nothing, for a section).
class NotForWorker extends StatefulWidget {
  const NotForWorker({
    required this.db,
    required this.child,
    this.blocked = const SizedBox.shrink(),
    this.loading = const SizedBox.shrink(),
    super.key,
  });

  /// A whole screen: in worker mode a plain page that says it is the
  /// owner's, with no data of it.
  const NotForWorker.page({required this.db, required this.child, super.key})
    : blocked = const _BlockedPage(),
      loading = const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );

  final AppDatabase db;
  final Widget child;
  final Widget blocked;

  /// Shown while the device setting is read (never the child).
  final Widget loading;

  @override
  State<NotForWorker> createState() => _NotForWorkerState();
}

class _NotForWorkerState extends State<NotForWorker> {
  @override
  Widget build(BuildContext context) => WorkerModeBuilder(
    db: widget.db,
    builder: (context, worker) => switch (worker) {
      false => widget.child,
      true => widget.blocked,
      null => widget.loading,
    },
  );
}

/// Builds with this device's worker mode: null while it is read, then true
/// or false, again whenever it changes. The single place screens learn the
/// mode; [NotForWorker] is built on it.
class WorkerModeBuilder extends StatefulWidget {
  const WorkerModeBuilder({required this.db, required this.builder, super.key});
  final AppDatabase db;
  final Widget Function(BuildContext context, bool? worker) builder;
  @override
  State<WorkerModeBuilder> createState() => _WorkerModeBuilderState();
}

class _WorkerModeBuilderState extends State<WorkerModeBuilder> {
  late final mode = WorkerMode.of(widget.db);

  @override
  void initState() {
    super.initState();
    if (mode.active.value == null) mode.load();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool?>(
    valueListenable: mode.active,
    builder: (context, worker, _) => widget.builder(context, worker),
  );
}

class _BlockedPage extends StatelessWidget {
  const _BlockedPage();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('لصاحب الورشة')),
    body: const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Text(
          'هذه الشاشة لصاحب الورشة فقط. هذا الجهاز في وضع العامل.',
          key: ValueKey('worker-blocked'),
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );
}

/// What a money section shows in worker mode: one line, no data.
class WorkerBlockedText extends StatelessWidget {
  const WorkerBlockedText({super.key});
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(24),
    child: Text(
      'هذا القسم لصاحب الورشة فقط.',
      key: ValueKey('worker-blocked'),
      textAlign: TextAlign.center,
    ),
  );
}

/// «وضع العامل» in the settings (owner only): turns this device into a
/// worker's device. Needs the owner PIN set and typed; going back needs the
/// PIN from the worker home screen.
class WorkerModeTile extends StatefulWidget {
  const WorkerModeTile({required this.db, super.key});
  final AppDatabase db;
  @override
  State<WorkerModeTile> createState() => _WorkerModeTileState();
}

class _WorkerModeTileState extends State<WorkerModeTile> {
  String? error;

  Future<void> turnOn() async {
    setState(() => error = null);
    if (!await OwnerLock.of(widget.db).hasPin()) {
      setState(
        () => error =
            'عيّن رمز صاحب الورشة أولاً (فوق)؛ بدونه يستطيع أي أحد الخروج من وضع العامل.',
      );
      return;
    }
    if (!mounted || !await requireOwner(context, widget.db)) return;
    try {
      await WorkerMode.of(widget.db).enable();
      if (mounted) Navigator.popUntil(context, (r) => r.isFirst);
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      children: [
        ListTile(
          key: const ValueKey('worker-mode-tile'),
          leading: const Icon(Icons.engineering_outlined),
          title: const Text('وضع العامل على هذا الجهاز'),
          subtitle: const Text(
            'تظهر للعامل الطلبيات للقراءة وورقة القياس وخطط القص والمنشار '
            'والمواعيد فقط، بلا أسعار ولا تكاليف ولا ديون. الخروج برمز صاحب الورشة.',
          ),
          trailing: FilledButton(
            key: const ValueKey('worker-mode-on'),
            onPressed: turnOn,
            child: const Text('تشغيل'),
          ),
          isThreeLine: true,
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              error!,
              key: const ValueKey('worker-mode-error'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    ),
  );
}
