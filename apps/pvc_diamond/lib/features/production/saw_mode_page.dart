import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pvc_engine/pvc_engine.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../data/production_repository.dart';
import 'production_page.dart' show cutAngles;
import '../help/help_widgets.dart';
import '../help/help_texts.dart';

/// One piece in cutting order: material plan, bar, cut.
typedef SawPiece = (CuttingPlan plan, BarPlan bar, CutPlacement cut);

List<SawPiece> sawPieces(StoredCutJob job) => [
  for (final p in job.plans)
    for (final b in p.bars)
      for (final c in b.cuts) (p, b, c),
];

/// Keeps the screen on (`true`) or lets it sleep again (`false`).
/// Replaceable in tests.
typedef KeepScreenOn = Future<void> Function(bool on);

/// `wakelock_plus`: Android/iOS keep the screen on while the saw screen is
/// open; Windows keeps the display from turning off.
Future<void> keepScreenOnWithPlugin(bool on) => WakelockPlus.toggle(enable: on);

/// Opens a saved cut plan on the saw.
Future<void> openSawMode(
  BuildContext context,
  ProductionRepository repository,
  StoredCutJob job,
) => Navigator.push(
  context,
  MaterialPageRoute<void>(
    builder: (_) =>
        SawModePage(repository: repository, signature: job.signature),
  ),
);

/// «وضع المنشار» (AGENT-013 part 3): one piece at a time in very large text,
/// for the person at the saw. Reads and writes only the cut plan's existing
/// marks in the local database, so it works offline and a restart resumes at
/// the first piece not cut. Shows no customer, price or money.
///
/// The screen is kept on while this page is open (wakelock_plus) and
/// allowed to sleep again when it closes; a failure there is ignored, the
/// device's own sleep setting then applies. Full screen hides the system
/// bars where the platform allows it.
class SawModePage extends StatefulWidget {
  const SawModePage({
    required this.repository,
    required this.signature,
    this.keepScreenOn = keepScreenOnWithPlugin,
    super.key,
  });
  final ProductionRepository repository;
  final String signature;
  final KeepScreenOn keepScreenOn;
  @override
  State<SawModePage> createState() => _SawModePageState();
}

class _SawModePageState extends State<SawModePage> {
  StoredCutJob? job;
  bool loading = true;
  bool writing = false;
  String? error;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    screenOn(true);
    load();
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    screenOn(false);
    super.dispose();
  }

  /// Best effort: the saw still works when the platform refuses.
  Future<void> screenOn(bool on) async {
    try {
      await widget.keepScreenOn(on);
    } on Object {
      // The device's sleep setting applies; nothing to show the worker.
    }
  }

  Future<void> load() async {
    try {
      final j = await widget.repository.findJob(widget.signature);
      if (mounted) {
        setState(() {
          job = j;
          loading = false;
          if (j == null) error = 'خطة القص غير موجودة.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          error = 'تعذّر فتح خطة القص.';
        });
      }
    }
  }

  Future<void> mark(String key, bool value) async {
    final j = job;
    if (j == null || writing) return;
    setState(() {
      writing = true;
      error = null;
    });
    try {
      final updated = await widget.repository.mark(j, key, value);
      if (mounted) setState(() => job = updated);
    } catch (_) {
      if (mounted) setState(() => error = 'تعذّر حفظ تأشير القطعة.');
    } finally {
      if (mounted) setState(() => writing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final j = job;
    if (loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (j == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('وضع المنشار')),
        body: Center(child: Text(error ?? '')),
      );
    }
    final pieces = sawPieces(j);
    final done = pieces
        .where((p) => j.checked.contains(cutMark(p.$1, p.$2, p.$3)))
        .length;
    final index = pieces.indexWhere(
      (p) => !j.checked.contains(cutMark(p.$1, p.$2, p.$3)),
    );
    final current = index < 0 ? null : pieces[index];
    final next = index < 0
        ? null
        : pieces
              .skip(index + 1)
              .where((p) => !j.checked.contains(cutMark(p.$1, p.$2, p.$3)))
              .firstOrNull;
    // The last piece marked in cutting order, for «تراجع».
    final last = pieces.lastIndexWhere(
      (p) => j.checked.contains(cutMark(p.$1, p.$2, p.$3)),
    );
    final big = theme.textTheme.displayLarge!.copyWith(
      fontWeight: FontWeight.bold,
      fontSize: 96,
    );
    final mid = theme.textTheme.headlineMedium!;

    Widget piecePanel() {
      if (current == null) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.check_circle,
              size: 96,
              color: theme.colorScheme.primary,
            ),
            Text(
              j.confirmed
                  ? 'تم تأكيد هذه الخطة.'
                  : 'قُصّت كل القطع. أكّد القص من شاشة الإنتاج ليُخصم من المخزن.',
              key: const ValueKey('saw-all-done'),
              textAlign: TextAlign.center,
              style: mid,
            ),
          ],
        );
      }
      final (plan, bar, cut) = current;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'عود ${bar.index} من ${plan.bars.length} · ${plan.materialCode} ${plan.colour}'
            '${bar.source == BarSource.offcut ? ' · من باقٍ' : ''} · طول العود ${bar.lengthMm} مم',
            key: const ValueKey('saw-bar'),
            textAlign: TextAlign.center,
            style: mid,
          ),
          FittedBox(
            child: Text(
              '${cut.lengthMm}',
              key: const ValueKey('saw-length'),
              style: big,
            ),
          ),
          Text('مم', style: mid),
          Text(
            'الزوايا: ${cutAngles(cut)}',
            key: const ValueKey('saw-angles'),
            style: mid,
            textAlign: TextAlign.center,
          ),
          Text(
            'القطعة ${cut.number} · ${cut.label}',
            key: const ValueKey('saw-label'),
            style: mid,
            textAlign: TextAlign.center,
          ),
        ],
      );
    }

    Widget actions() => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'قُصّ $done من ${pieces.length}',
          key: const ValueKey('saw-progress'),
          textAlign: TextAlign.center,
          style: mid,
        ),
        if (next != null)
          Text(
            'التالية: ${next.$3.lengthMm} مم · ${cutAngles(next.$3)}'
            '${next.$2 != current!.$2 ? ' · عود ${next.$2.index}' : ''}',
            key: const ValueKey('saw-next'),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
        const SizedBox(height: 16),
        SizedBox(
          height: 120,
          child: FilledButton(
            key: const ValueKey('saw-cut'),
            onPressed: current == null || j.confirmed || writing
                ? null
                : () => mark(cutMark(current.$1, current.$2, current.$3), true),
            child: Text(
              'قُصّت',
              style: theme.textTheme.displaySmall!.copyWith(
                color: theme.colorScheme.onPrimary,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          key: const ValueKey('saw-undo'),
          onPressed: last < 0 || j.confirmed || writing
              ? null
              : () {
                  final (p, b, c) = pieces[last];
                  mark(cutMark(p, b, c), false);
                },
          child: const Text('تراجع عن آخر قطعة'),
        ),
        if (j.confirmed)
          const Text(
            'هذه الخطة مؤكدة؛ للقراءة فقط.',
            key: ValueKey('saw-locked'),
            textAlign: TextAlign.center,
          ),
        if (error != null)
          Text(
            error!,
            key: const ValueKey('saw-error'),
            textAlign: TextAlign.center,
            style: TextStyle(color: theme.colorScheme.error),
          ),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('وضع المنشار'),
        toolbarHeight: 48,
        actions: const [HelpButton(HelpTopic.saw)],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth > box.maxHeight;
            final panel = Padding(
              padding: const EdgeInsets.all(16),
              child: piecePanel(),
            );
            final buttons = Padding(
              padding: const EdgeInsets.all(16),
              child: actions(),
            );
            return wide
                ? Row(
                    children: [
                      // The whole piece stays readable on a phone on its side:
                      // scale down rather than scroll or overflow.
                      Expanded(
                        flex: 3,
                        child: Center(
                          child: FittedBox(fit: BoxFit.scaleDown, child: panel),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Center(
                          child: SingleChildScrollView(child: buttons),
                        ),
                      ),
                    ],
                  )
                : SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [panel, buttons],
                    ),
                  );
          },
        ),
      ),
    );
  }
}
