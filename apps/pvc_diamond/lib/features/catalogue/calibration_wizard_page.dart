import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../../app/theme.dart';
import '../../data/catalogue_repository.dart';
import '../designer/design_state.dart' show normalizeDigits;

/// Which part of the window a step is about (drawn highlighted).
enum _Part { frame, sash, glass, mullion, none }

/// W1.10: «معايرة من شباك مقصوص». The master measures one window he
/// already cut, step by step; the app works the deductions back and saves
/// them as a NEW experimental version with the window as its examples.
class CalibrationWizardPage extends StatefulWidget {
  const CalibrationWizardPage({
    required this.repository,
    required this.versionKey,
    super.key,
  });
  final CatalogueRepository repository;
  final SystemVersionKey versionKey;

  @override
  State<CalibrationWizardPage> createState() => _CalibrationWizardPageState();
}

class _CalibrationWizardPageState extends State<CalibrationWizardPage> {
  int step = 0;
  bool knowsWeld = false;
  bool hasMullion = false;
  final c = {
    for (final k in const [
      'frameW',
      'frameH',
      'frameCut',
      'weld',
      'sashW',
      'sashH',
      'glassW',
      'glassH',
      'mullionH',
      'mullionCut',
      'version',
      'source',
    ])
      k: TextEditingController(),
  };
  WindowCalibration? result;
  String? error;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final d = DateTime.now();
    c['version']!.text =
        'معايرة-${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    c['source']!.text = 'شباك مقصوص في الورشة';
  }

  @override
  void dispose() {
    for (final x in c.values) {
      x.dispose();
    }
    super.dispose();
  }

  int? _mm(String key) {
    final t = normalizeDigits(c[key]!.text.trim());
    return t.isEmpty ? null : int.tryParse(t);
  }

  static const _titles = [
    'قبل البدء',
    'الحلق',
    'الضلفة',
    'الزجاج',
    'القاطع (اختياري)',
    'النتيجة',
  ];

  _Part get _part => switch (step) {
    1 => _Part.frame,
    2 => _Part.sash,
    3 => _Part.glass,
    4 => _Part.mullion,
    _ => _Part.none,
  };

  /// Missing fields of the current step, in Arabic; null when complete.
  String? _missing() {
    bool bad(String k) => _mm(k) == null || _mm(k)! <= 0;
    return switch (step) {
      1 when bad('frameW') || bad('frameH') =>
        'أدخل عرض الحلق وارتفاعه بعد اللحام.',
      1 when knowsWeld && _mm('weld') == null => 'أدخل سماحية اللحام لكل طرف.',
      1 when !knowsWeld && bad('frameCut') =>
        'أدخل طول قص الحلق الأفقي قبل اللحام.',
      2 when bad('sashW') || bad('sashH') =>
        'أدخل طولي قص الضلفة: الأفقي والعمودي.',
      3 when bad('glassW') || bad('glassH') => 'أدخل عرض الزجاج وارتفاعه.',
      4 when hasMullion && (bad('mullionH') || bad('mullionCut')) =>
        'أدخل ارتفاع الشباك وطول القاطع، أو أطفئ «فيه قاطع».',
      _ => null,
    };
  }

  void _next() {
    final miss = _missing();
    if (miss != null) {
      setState(() => error = miss);
      return;
    }
    if (step == 4) {
      try {
        final r = calibrateFromWindow(
          WindowCalibrationInput(
            frameWidthMm: _mm('frameW')!,
            frameHeightMm: _mm('frameH')!,
            frameCutWidthMm: knowsWeld ? null : _mm('frameCut'),
            weldPerEndMm: knowsWeld ? _mm('weld') : null,
            sashCutWidthMm: _mm('sashW')!,
            sashCutHeightMm: _mm('sashH')!,
            glassWidthMm: _mm('glassW')!,
            glassHeightMm: _mm('glassH')!,
            mullionFrameHeightMm: hasMullion ? _mm('mullionH') : null,
            mullionCutMm: hasMullion ? _mm('mullionCut') : null,
          ),
        );
        setState(() {
          result = r;
          error = null;
          step = 5;
        });
      } on CalibrationException catch (e) {
        setState(() => error = e.messageAr);
      }
      return;
    }
    setState(() {
      error = null;
      step++;
    });
  }

  Future<void> _save() async {
    final r = result!;
    final version = c['version']!.text.trim();
    final source = c['source']!.text.trim();
    if (version.isEmpty || source.isEmpty) {
      setState(() => error = 'أدخل اسم الإصدار والمصدر.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final cat = await widget.repository.load();
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final next = cat.applyCalibration(
        widget.versionKey,
        r,
        newVersion: version,
        source: source,
        profileIds: {
          for (final p in cat.profilesOf(widget.versionKey))
            p.id: 'cal${stamp}_${p.id}',
        },
      );
      await widget.repository.save(next);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('حُفظ الإصدار «$version» من المعايرة.')),
      );
      Navigator.pop(context, true);
    } on ArgumentError {
      if (mounted) {
        setState(() => error = 'اسم الإصدار موجود أو غير صالح؛ غيّره.');
      }
    } catch (_) {
      if (mounted) setState(() => error = 'تعذّر الحفظ. أعد المحاولة.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget _field(String key, String label, {String? hint}) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: TextField(
      key: ValueKey('cal-$key'),
      controller: c[key],
      keyboardType: TextInputType.number,
      textDirection: TextDirection.ltr,
      onChanged: (_) => setState(() => error = null),
      decoration: InputDecoration(
        labelText: label,
        helperText: hint,
        suffixText: 'مم',
      ),
    ),
  );

  Widget _body() => switch (step) {
    0 => const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'خذ شباكاً بضلفة واحدة قصّه المعلّم من هذا القطاع. نحتاج قياسات '
          'قليلة بالمليمتر، والبرنامج يستخرج الخصومات وحده.',
        ),
        SizedBox(height: 8),
        Text('• المقاس الخارجي للحلق بعد اللحام (بالشريط).'),
        Text('• أطوال القص كما قصّها المعلّم قبل اللحام (من ورقته).'),
        Text('• مقاس لوح الزجاج.'),
        Text('• اختياري: شباك فيه قاطع، لخصم القاطع.'),
        SizedBox(height: 8),
        Text(
          'النتيجة إصدار تجريبي جديد؛ النظام الحالي لا يتغير.',
          style: TextStyle(color: Palette.muted),
        ),
      ],
    ),
    1 => Column(
      children: [
        _field('frameW', 'عرض الحلق بعد اللحام'),
        _field('frameH', 'ارتفاع الحلق بعد اللحام'),
        SwitchListTile(
          key: const ValueKey('cal-knows-weld'),
          contentPadding: EdgeInsets.zero,
          title: const Text('المعلّم يعرف سماحية اللحام'),
          value: knowsWeld,
          onChanged: (v) => setState(() {
            knowsWeld = v;
            error = null;
          }),
        ),
        if (knowsWeld)
          _field('weld', 'سماحية اللحام لكل طرف')
        else
          _field(
            'frameCut',
            'طول قص الحلق الأفقي قبل اللحام',
            hint: 'منه نحسب كم يأكل اللحام',
          ),
      ],
    ),
    2 => Column(
      children: [
        _field('sashW', 'طول قص الضلفة الأفقية'),
        _field('sashH', 'طول قص الضلفة العمودية'),
      ],
    ),
    3 => Column(
      children: [
        _field('glassW', 'عرض لوح الزجاج'),
        _field('glassH', 'ارتفاع لوح الزجاج'),
      ],
    ),
    4 => Column(
      children: [
        SwitchListTile(
          key: const ValueKey('cal-has-mullion'),
          contentPadding: EdgeInsets.zero,
          title: const Text('عندي شباك فيه قاطع عمودي'),
          value: hasMullion,
          onChanged: (v) => setState(() {
            hasMullion = v;
            error = null;
          }),
        ),
        if (hasMullion) ...[
          _field('mullionH', 'ارتفاع ذلك الشباك (الحلق بعد اللحام)'),
          _field('mullionCut', 'طول قص القاطع'),
        ] else
          const Text(
            'بدون قاطع يبقى خصم القاطع كما هو في الإصدار الحالي.',
            style: TextStyle(color: Palette.muted),
          ),
      ],
    ),
    _ => _resultView(),
  };

  Widget _resultView() {
    final r = result!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('الخصومات المستخرجة من الشباك:'),
        const SizedBox(height: 8),
        for (final s in r.steps)
          Card(
            key: ValueKey('cal-result-${s.key}'),
            child: ListTile(
              title: Text('${s.labelAr}: ${s.mm} مم'),
              subtitle: Text(
                s.workingAr,
                textDirection: TextDirection.rtl,
                style: const TextStyle(color: Palette.muted),
              ),
            ),
          ),
        for (final w in r.warningsAr)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.warning_amber, color: Palette.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    w,
                    key: const ValueKey('cal-warning'),
                    style: const TextStyle(color: Palette.warning),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        const Text(
          'خصم الضلفة والقاطع عند قاطع آخر والزجاج الثابت لا تُقاس هنا؛ '
          'تبقى كما في الإصدار الحالي.',
          style: TextStyle(color: Palette.muted, fontSize: 13),
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('cal-version'),
          controller: c['version'],
          decoration: const InputDecoration(labelText: 'اسم الإصدار الجديد'),
        ),
        TextField(
          key: const ValueKey('cal-source'),
          controller: c['source'],
          decoration: const InputDecoration(
            labelText: 'المصدر (أي شباك، ومن قاسه، ومتى)',
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('معايرة من شباك مقصوص')),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'الخطوة ${step + 1} من ${_titles.length}: ${_titles[step]}',
              key: const ValueKey('cal-step-title'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            LinearProgressIndicator(value: (step + 1) / _titles.length),
            const SizedBox(height: 12),
            if (step >= 1 && step <= 4)
              SizedBox(
                height: 180,
                child: CustomPaint(
                  key: const ValueKey('cal-drawing'),
                  painter: _WindowPartPainter(_part, mullion: step == 4),
                ),
              ),
            const SizedBox(height: 12),
            _body(),
            if (error case final e?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  e,
                  key: const ValueKey('cal-error'),
                  style: const TextStyle(color: Palette.danger),
                ),
              ),
            const SizedBox(height: 16),
            OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              spacing: 8,
              overflowSpacing: 8,
              children: [
                if (step > 0)
                  TextButton(
                    key: const ValueKey('cal-back'),
                    onPressed: busy
                        ? null
                        : () => setState(() {
                            error = null;
                            step--;
                          }),
                    child: const Text('السابق'),
                  )
                else
                  const SizedBox.shrink(),
                if (step < 5)
                  FilledButton(
                    key: const ValueKey('cal-next'),
                    onPressed: _next,
                    child: Text(step == 4 ? 'احسب الخصومات' : 'التالي'),
                  )
                else
                  FilledButton.icon(
                    key: const ValueKey('cal-save'),
                    onPressed: busy ? null : _save,
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('حفظ كإصدار جديد'),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

/// A one-sash window with the part being measured in colour and arrows for
/// its width and height. Drawn left-to-right like a drawing.
class _WindowPartPainter extends CustomPainter {
  _WindowPartPainter(this.part, {this.mullion = false});
  final _Part part;
  final bool mullion;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height - 24;
    final w = h * 0.8;
    final left = (size.width - w) / 2;
    final frame = Rect.fromLTWH(left, 4, w, h);
    const highlight = Palette.selection;
    Paint stroke(bool on, double width) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = on ? highlight : Palette.muted;

    canvas.drawRect(frame, stroke(part == _Part.frame, 8));
    if (mullion) {
      final x = frame.center.dx;
      canvas.drawLine(
        Offset(x, frame.top),
        Offset(x, frame.bottom),
        stroke(part == _Part.mullion, 8),
      );
      _arrow(canvas, Offset(x + 14, frame.top), Offset(x + 14, frame.bottom));
      return;
    }
    final sash = frame.deflate(14);
    canvas.drawRect(sash, stroke(part == _Part.sash, 7));
    final glass = sash.deflate(12);
    canvas.drawRect(
      glass,
      Paint()
        ..color = (part == _Part.glass ? highlight : Palette.glass).withValues(
          alpha: part == _Part.glass ? 0.45 : 1,
        ),
    );
    final r = switch (part) {
      _Part.frame => frame,
      _Part.sash => sash,
      _Part.glass => glass,
      _ => null,
    };
    if (r == null) return;
    _arrow(
      canvas,
      Offset(r.left, r.bottom + 12),
      Offset(r.right, r.bottom + 12),
    );
    _arrow(canvas, Offset(r.right + 12, r.top), Offset(r.right + 12, r.bottom));
  }

  void _arrow(Canvas canvas, Offset a, Offset b) {
    final p = Paint()
      ..color = Palette.primary
      ..strokeWidth = 1.5;
    canvas.drawLine(a, b, p);
    canvas.drawCircle(a, 3, p);
    canvas.drawCircle(b, 3, p);
  }

  @override
  bool shouldRepaint(_WindowPartPainter old) =>
      old.part != part || old.mullion != mullion;
}
