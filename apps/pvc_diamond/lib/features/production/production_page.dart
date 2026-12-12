import '../pricing/quote_page.dart';
import 'dart:convert';
import '../../data/production_repository.dart';
import '../../widgets/decimal_amount.dart';
import '../finance/finance_widgets.dart' show ReasonDialog;
import '../library/saved_designs_page.dart' show confirm;
import '../library/saved_designs_page.dart' show askTitle;
import 'package:flutter/material.dart';
import 'saw_mode_page.dart';
import 'package:pvc_engine/pvc_engine.dart';
import '../../data/catalogue_repository.dart';
import '../../data/design_preview.dart';
import '../../data/design_repository.dart';
import '../../data/workshop_settings.dart';
import 'workshop_settings_page.dart';
import 'glass_order_panel.dart';
import '../../data/pricing_models.dart' show moneyText;
import '../owner/worker_gate.dart';

/// Cosmetic labels, approval and provenance must not erase saw progress.
Object? cuttingIdentity(Object? value) {
  const cosmetic = {
    'name',
    'nameAr',
    'companyName',
    'systemName',
    'approval',
    'approvedBy',
    'provenance',
    'derivedFrom',
    'examples',
    'formulas',
    'reviewedBy',
    'imageAssetId',
  };
  if (value is Map<String, Object?>) {
    return {
      for (final key in (value.keys.toList()..sort()))
        if (!cosmetic.contains(key)) key: cuttingIdentity(value[key]),
    };
  }
  if (value is List) {
    return [for (final item in value) cuttingIdentity(item)];
  }
  return value;
}

class ProductionPage extends StatefulWidget {
  const ProductionPage({
    required this.catalogueRepository,
    required this.designRepository,
    required this.calculation,
    this.initialSettings,
    this.currentSavedId,
    this.glassSpec,
    this.currentTitle,
    this.initialSelection,
    super.key,
  });
  final CatalogueRepository catalogueRepository;
  final DesignRepository designRepository;
  final GridWindowCalculation calculation;
  final WorkshopSettings? initialSettings;
  final int? currentSavedId;
  final String? glassSpec;
  final String? currentTitle;

  /// Other saved designs to cut together with the current one (an order's
  /// designs). Overrides the selection remembered for the current design.
  final Set<int>? initialSelection;
  @override
  State<ProductionPage> createState() => _ProductionPageState();
}

class _ProductionPageState extends State<ProductionPage> {
  /// Inside profile colour of the current design (accessories that follow
  /// the profile colour are bought in it); null when never chosen.
  String? profileColour;
  WorkshopCatalogue? catalogue;
  WorkshopSettings? settings;
  String? error;
  List<DesignSummary> saved = [];
  final selected = <int>{};
  final _appliedSelection = <int>{};
  final offcuts = <StockOffcut>[];
  final offcutSources = <String, String>{};
  StoredCutJob? _job;
  bool _jobLoading = false;
  String? _failedSignature;
  bool _writing = false;
  final String _draftSession = DateTime.now().microsecondsSinceEpoch.toString();
  ProductionRepository get repository =>
      ProductionRepository(widget.designRepository.db);
  List<(String, GridWindowCalculation)> calculations = [];
  final glassSpecs = <String, String>{};
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final c = await widget.catalogueRepository.load();
      final s = widget.initialSettings ?? await repository.settings();
      final d = await widget.designRepository.list();
      final storedOffcuts = await repository.inventory();
      final specs = <String, String>{
        'الحالي':
            widget.glassSpec ??
            (widget.currentSavedId == null
                ? ''
                : await repository.glassSpec(widget.currentSavedId!)),
      };
      final preview = widget.currentSavedId == null
          ? null
          : await DesignPreviewRepository(
              widget.designRepository.db,
            ).saved(widget.currentSavedId!);
      profileColour = preview?.inside.label;
      final context =
          widget.initialSelection != null || widget.currentSavedId == null
          ? null
          : await repository.record('selection:${widget.currentSavedId}');
      if (widget.initialSelection case final ids?) {
        selected
          ..clear()
          ..addAll(ids);
      } else if (context != null) {
        selected
          ..clear()
          ..addAll((context['ids'] as List).cast<int>());
      }
      final list = <(String, GridWindowCalculation)>[
        ('الحالي', widget.calculation),
      ];
      selected.removeWhere(
        (id) =>
            id == widget.currentSavedId || !d.any((entry) => entry.id == id),
      );
      for (final id in (selected.toList()..sort())) {
        final (title, snapshot) = await widget.designRepository.load(id);
        specs['$title (#$id)'] = await repository.glassSpec(id);
        list.add((
          '$title (#$id)',
          calculateGridWindow(
            snapshot.design,
            snapshot.system,
            formulas: snapshot.formulas,
          ),
        ));
      }

      if (mounted) {
        setState(() {
          catalogue = c;
          settings = s;
          saved = d
              .where((entry) => entry.id != widget.currentSavedId)
              .toList();
          calculations = list;
          glassSpecs
            ..clear()
            ..addAll(specs);
          _appliedSelection
            ..clear()
            ..addAll(selected);
          offcuts
            ..clear()
            ..addAll(storedOffcuts.map((r) => r.offcut));
          offcutSources
            ..clear()
            ..addEntries(
              storedOffcuts.map((r) => MapEntry(r.offcut.id, r.source)),
            );
          _job = null;
          _failedSignature = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'تعذّر فتح الكتالوج أو إعدادات الورشة.');
      }
    }
  }

  Future<void> combine() async {
    try {
      final specs = <String, String>{'الحالي': glassSpecs['الحالي'] ?? ''};
      final list = <(String, GridWindowCalculation)>[
        ('الحالي', widget.calculation),
      ];
      for (final id in (selected.toList()..sort())) {
        final (title, snapshot) = await widget.designRepository.load(id);
        specs['$title (#$id)'] = await repository.glassSpec(id);
        list.add((
          '$title (#$id)',
          calculateGridWindow(
            snapshot.design,
            snapshot.system,
            formulas: snapshot.formulas,
          ),
        ));
      }
      if (widget.currentSavedId != null) {
        await repository.putRecord('selection:${widget.currentSavedId}', {
          'ids': selected.toList()..sort(),
        });
      }
      if (mounted) {
        setState(() {
          calculations = list;
          glassSpecs
            ..clear()
            ..addAll(specs);
          _appliedSelection
            ..clear()
            ..addAll(selected);
          _job = null;
          _failedSignature = null;
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => error = 'تصميم محدد لا يمكن حسابه. لم تتغيّر خطة القص.');
      }
    }
  }

  Future<void> addOffcut() async {
    final code = await askTitle(context, 'كود مادة الباقي', '');
    if (code == null || !mounted) return;
    final length = await askTitle(context, 'طول الباقي مم', '');
    if (length == null || !mounted) return;
    final source = await askTitle(context, 'مرجع الباقي أو ملصقه', '');
    if (source == null || !mounted) return;
    try {
      final item = StockOffcut(
        id: source,
        materialCode: code,
        lengthMm: int.parse(length),
      );
      if (offcuts.any((o) => o.id == source)) {
        throw ArgumentError('Duplicate');
      }
      await repository.addOffcut(item, source);
      await repository.resetUnstartedJob(signature());
      setState(() {
        offcuts.add(item);
        offcutSources[item.id] = source;
        _job = null;
      });
    } catch (_) {
      setState(() => error = 'بيانات الباقي غير صالحة أو المرجع مكرر.');
    }
  }

  String signature() => jsonEncode(
    cuttingIdentity({
      'format': 2,
      'design': widget.currentSavedId ?? 'draft:$_draftSession',
      'additional': _appliedSelection.toList()..sort(),
      'inputs': [
        for (final e in calculations)
          {
            'width': e.$2.measuredWidthMm,
            'height': e.$2.measuredHeightMm,
            'quantity': e.$2.windowQuantity,
            'system': systemReferenceToJson(e.$2.system),
            'cells': [
              for (final cell in e.$2.cells)
                {
                  'column': cell.column,
                  'row': cell.row,
                  'opening': cell.opening.name,
                  'width': cell.spanWidthMm,
                  'height': cell.spanHeightMm,
                },
            ],
          },
      ],
      'catalogue': [
        for (final e in calculations)
          {
            'system': catalogue!
                .system(e.$2.system.id, e.$2.system.version)
                ?.toJson(),
            'profiles': [
              for (final p in catalogue!.profilesOf(
                SystemVersionKey(e.$2.system.id, e.$2.system.version),
              ))
                p.toJson(),
            ],
          },
      ],
      'settings': Map<String, Object?>.from(settings!.toJson())
        ..remove('minimumGlassAreaMm2')
        ..remove('minimumGlassAreaSource'),
    }),
  );
  Future<void> syncJob(String signature, List<CuttingPlan> plans) async {
    if (_jobLoading) return;
    _jobLoading = true;
    try {
      var job = await repository.ensureJob(signature, plans);
      job = await repository.rebuildUnstartedAnglelessJob(job, plans);
      if (mounted && this.signature() == signature) setState(() => _job = job);
    } catch (_) {
      if (mounted) {
        setState(() {
          _failedSignature = signature;
          error = 'تعذّر حفظ خطة القص. لم يُسجّل أي قص أو باقٍ.';
        });
      }
    } finally {
      _jobLoading = false;
    }
  }

  Future<void> mark(StoredCutJob job, String id, bool value) async {
    setState(() => _writing = true);
    try {
      final updated = await repository.mark(job, id, value);
      if (mounted) setState(() => _job = updated);
    } catch (_) {
      if (mounted) setState(() => error = 'تعذّر حفظ تأشير القطعة.');
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  Future<void> complete(StoredCutJob job) async {
    final ok = await confirm(
      context,
      title: 'تأكيد أن القص تم',
      message:
          'سيتم تأكيد قص جميع قطع هذه الخطة، وخصم الأعواد الجديدة من المخزن، واستهلاك البواقي المستخدمة، وإضافة البواقي القابلة للحفظ إلى المخزون. لا تؤكد قبل القص الفعلي.',
      action: 'تم القص فعلياً',
    );
    if (!ok || !mounted) return;
    setState(() => _writing = true);
    try {
      final updated = await repository.confirm(job);
      final stock = await repository.inventory();
      if (mounted) {
        setState(() {
          _job = updated;
          offcuts
            ..clear()
            ..addAll(stock.map((e) => e.offcut));
          offcutSources
            ..clear()
            ..addEntries(stock.map((e) => MapEntry(e.offcut.id, e.source)));
        });
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => error = 'لم يتم تأكيد الخطة: ${e.message}');
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'لم يتم تأكيد الخطة: باقٍ مستخدم لم يعد متاحاً أو تعذّر الحفظ. راجع المخزون.',
        );
      }
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  /// Amendment: undoes a confirmed cut by reversing its stock movements.
  Future<void> undoConfirm(StoredCutJob job) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => ReasonDialog(
        title: 'إلغاء تأكيد القص',
        message:
            'تُعكس حركات خصم الأعواد من المخزن (لا تُحذف)، وتعود البواقي المستعملة، وتخرج البواقي الناتجة، وتُمسح علامات القص لإعادة بناء الخطة.',
        onSave: (reason) => repository.unconfirm(job, reason),
      ),
    );
    if (ok != true || !mounted) return;
    final updated = await repository.findJob(job.signature);
    final stock = await repository.inventory();
    if (mounted) {
      setState(() {
        _job = updated;
        offcuts
          ..clear()
          ..addAll(stock.map((e) => e.offcut));
        offcutSources
          ..clear()
          ..addEntries(stock.map((e) => MapEntry(e.offcut.id, e.source)));
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (catalogue == null || settings == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('المواد والشراء والقص')),
        body: Center(
          child: error == null
              ? const CircularProgressIndicator()
              : Text(error!),
        ),
      );
    }
    final c = catalogue!;
    final s = settings!;
    final calc = widget.calculation;
    final key = SystemVersionKey(calc.system.id, calc.system.version);
    MaterialsCalculation? materials;
    String? problem;
    try {
      materials = c.materialsFor(key, calc, profileColour: profileColour);
    } catch (_) {
      problem = 'إصدار التصميم غير موجود بالكتالوج؛ المواد غير محسوبة.';
    }
    final purchase = materials == null
        ? null
        : purchaseList(
            calc,
            materials,
            conversions: s.conversions,
            saws: s.saws,
          );
    final requests = <CutRequest>[];
    final unresolved = <String>[];
    for (final (origin, calculation) in calculations) {
      try {
        final m = c.materialsFor(
          SystemVersionKey(calculation.system.id, calculation.system.version),
          calculation,
        );
        unresolved.addAll(m.unresolved.map((e) => '$origin: $e'));
        requests.addAll(cutRequestsFor(calculation, m, origin: origin));
      } catch (_) {
        unresolved.add('$origin: تعذّر حساب المواد.');
      }
    }
    final setups = <String, CuttingSetup>{};
    for (final r in requests) {
      final conversion = s.conversions[r.materialCode];
      if (conversion == null || conversion.usageUnit != UsageUnit.metre) {
        continue;
      }
      final length = conversion.usagePerPurchase * Rational.fromInt(1000);
      final steel = calculations.any((entry) {
        try {
          return c
              .materialsFor(
                SystemVersionKey(entry.$2.system.id, entry.$2.system.version),
                entry.$2,
              )
              .steel
              .any((line) => line.steelCode == r.materialCode);
        } catch (_) {
          return false;
        }
      });
      final saw = s.saws[steel ? CutMaterial.steel : CutMaterial.pvcProfile];
      if (saw == null || !length.isInteger) continue;
      if (steel) {
        unresolved.add(
          '${r.materialCode}: زوايا قطع الحديد غير محددة في عقد النتائج؛ خطة أطوال الحديد تجريبية.',
        );
      }
      final angleProblems = steel
          ? <String>[]
          : calculations.expand((e) => saw.anglesProblems(e.$2)).toList();
      if (angleProblems.isNotEmpty) {
        unresolved.addAll(angleProblems);
        continue;
      }
      setups[r.materialCode] = CuttingSetup(
        barLengthMm: length.numerator.toInt(),
        saw: saw,
      );
    }
    var plans = <CuttingPlan>[];
    var missing = <String>[];
    try {
      final planned = planAll(requests, setups: setups, offcuts: offcuts);
      plans = planned.$1;
      missing = planned.$2;
    } catch (_) {
      unresolved.add(
        'تعذّر تخطيط القص؛ راجع أطوال الأعواد والقطع وإعدادات المنشار.',
      );
    }

    final sig = signature();
    final job = _job?.signature == sig ? _job : null;
    final showAngles = job == null || !planPredatesAngles(job);
    if (job != null) {
      plans = job.plans;
      missing = [];
    } else if (widget.currentSavedId != null &&
        plans.isNotEmpty &&
        missing.isEmpty &&
        plans.every((p) => p.unplaced.isEmpty) &&
        !_jobLoading &&
        _failedSignature != sig) {
      final candidates = List<CuttingPlan>.of(plans);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) syncJob(sig, candidates);
      });
    }
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('التصنيع'),
          actions: [
            IconButton(
              tooltip: 'إعدادات الورشة',
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => WorkshopSettingsPage(
                      settings: s,
                      repository: repository,
                    ),
                  ),
                );
                await load();
              },
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'مواد'),
              Tab(text: 'شراء'),
              Tab(text: 'قص'),
              Tab(text: 'زجاج'),
              Tab(text: 'السعر'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'تجريبي — المواد وفق قواعد الإصدار المختار، وليست اعتماداً للتصنيع.',
                ),
                if (problem != null) Text(problem),
                if (materials != null) ...[
                  for (final p in materials.profiles)
                    ListTile(
                      title: Text('${p.code} · ${p.name}'),
                      subtitle: Text(
                        '${p.pieces} قطعة · ${p.totalCutLengthMm} مم',
                      ),
                    ),
                  for (final st in materials.steel)
                    ListTile(
                      title: Text('${st.steelCode} · ${st.steelName}'),
                      subtitle: Text(
                        '${steelPlaceAr(st)}${st.lengthMm} مم × '
                        '${st.quantity} · المصدر: ${st.provenance.source}',
                      ),
                    ),
                  for (final a in materials.accessories)
                    ListTile(
                      key: ValueKey('accessory-line-${a.ruleId}'),
                      title: Text(
                        a.colour == null
                            ? a.nameAr
                            : '${a.nameAr} · ${a.colour}',
                      ),
                      subtitle: Text(
                        '${a.quantity} ${a.unitAr} · القاعدة ${a.ruleId}: '
                        '${a.expression} · ${a.conditionsAr}\n'
                        'المصدر: ${a.provenance.source}'
                        '${a.provenance.isVerified ? '' : ' (غير موثّق)'}',
                      ),
                      isThreeLine: true,
                    ),
                  for (final c in materials.consumables)
                    ListTile(
                      key: ValueKey('consumable-line-${c.ruleId}'),
                      title: Text(
                        c.colour == null
                            ? c.nameAr
                            : '${c.nameAr} · ${c.colour}',
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DecimalAmount(
                            value: c.quantity,
                            unit: c.usageUnit.labelAr,
                          ),
                          Text(
                            'القاعدة ${c.ruleId}: ${c.expression} · '
                            '${c.conditionsAr}',
                          ),
                          Text(
                            'المصدر: ${c.provenance.source}'
                            '${c.provenance.isVerified ? '' : ' (غير موثّق)'}',
                          ),
                        ],
                      ),
                    ),
                  if (materials.unresolved.isNotEmpty)
                    const Text(
                      'غير محسوب',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                  for (final message in materials.unresolved) Text(message),
                ],
              ],
            ),
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (purchase == null)
                  Text(problem ?? 'غير محسوب')
                else ...[
                  for (final line in purchase.lines)
                    ListTile(
                      key: ValueKey(
                        'purchase-${line.kind.name}-${line.materialCode}',
                      ),
                      title: Text(
                        '${line.materialCode} · ${line.purchaseCount} ${line.purchaseUnitAr}',
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (line.kind == PurchaseKind.consumable)
                            Text(line.nameAr),
                          DecimalAmount(
                            value: line.usage,
                            unit: line.usageUnit.labelAr,
                          ),
                          if (line.kind == PurchaseKind.consumable)
                            Text(
                              'المصدر: ${consumableSources(materials!, line.materialCode)}',
                            ),
                          if (line.isLowerBound)
                            const Text('حد أدنى — قبل تحسين القص'),
                        ],
                      ),
                    ),
                  for (final message in purchase.unresolved) Text(message),
                  NotForWorker(
                    db: widget.designRepository.db,
                    blocked: const WorkerBlockedText(),
                    child: MaterialCostPanel(cost: purchaseCost(purchase)),
                  ),
                ],
              ],
            ),
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'تجريبي — تحقق من إعدادات المنشار والمصدر قبل القص. تأشير القطع محفوظ. البواقي الناتجة لا تدخل المخزون إلا بعد تأكيد القص.',
                ),
                OutlinedButton(
                  onPressed: _writing ? null : addOffcut,
                  child: const Text('إضافة باقٍ للمخزون بمصدر'),
                ),
                for (final offcut in offcuts)
                  Text(
                    '${offcut.materialCode} · ${offcut.lengthMm} مم · ${offcutSources[offcut.id] ?? 'مخزون متاح'}',
                  ),
                if (widget.currentSavedId == null)
                  const Text(
                    'احفظ التصميم أولاً لتأشير القص وتأكيده واستعادة الخطة بعد إعادة التشغيل.',
                  ),
                if (job != null) ...[
                  OutlinedButton.icon(
                    key: const ValueKey('open-saw-mode'),
                    onPressed: () async {
                      await openSawMode(context, repository, job);
                      final fresh = await repository.findJob(job.signature);
                      if (mounted && fresh != null) {
                        setState(() => _job = fresh);
                      }
                    },
                    icon: const Icon(Icons.fullscreen),
                    label: const Text('وضع المنشار'),
                  ),
                  if (job.confirmed) ...[
                    const Text(
                      'تم تأكيد القص، وخُصمت الأعواد من المخزن، وحُفظت البواقي',
                      key: ValueKey('cut-confirmed'),
                    ),
                    OutlinedButton(
                      key: const ValueKey('unconfirm-cut'),
                      onPressed: _writing ? null : () => undoConfirm(job),
                      child: const Text('إلغاء تأكيد القص (تعديل)'),
                    ),
                  ] else
                    FilledButton(
                      key: const ValueKey('confirm-cut'),
                      onPressed: _writing ? null : () => complete(job),
                      child: const Text('تأكيد القص وحفظ البواقي'),
                    ),
                ],
                if (_writing || _jobLoading) const LinearProgressIndicator(),
                if (error != null) Text(error!),
                ExpansionTile(
                  title: const Text('تصاميم إضافية مع التصميم الحالي'),
                  children: [
                    for (final d in saved)
                      CheckboxListTile(
                        value: selected.contains(d.id),
                        title: Text(d.title),
                        onChanged: (v) => setState(() {
                          if (v == true) {
                            selected.add(d.id);
                          } else {
                            selected.remove(d.id);
                          }
                        }),
                      ),
                    FilledButton(
                      onPressed: combine,
                      child: const Text('تحديث الخطة المجمعة'),
                    ),
                  ],
                ),
                for (final message in unresolved) Text(message),
                for (final code in missing) Text('$code: إعداد القص غير محسوب'),
                for (final plan in plans) ...[
                  Text(
                    '${plan.materialCode} · ضبط المنشار ${plan.angleSettings} مرة · أعواد جديدة ${plan.newBars} · بواقٍ مستخدمة ${plan.offcutsUsed} · هالك ${plan.wasteMicrometres / 1000} مم · ${job?.confirmed == true ? 'بواقٍ محفوظة' : 'بواقٍ قابلة للحفظ'} ${plan.keptOffcutsMm.join('، ')} ${plan.provablyMinimal && plan.unplaced.isEmpty ? '· مثالي مثبت' : ''}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  for (final bar in plan.bars)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'عود ${bar.index} · ${bar.lengthMm} مم ${bar.source == BarSource.offcut ? '· من باقٍ' : ''} ${bar.highWaste ? '· هالك كبير' : ''}',
                            ),
                            const Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'بداية العود ←',
                                textDirection: TextDirection.ltr,
                              ),
                            ),
                            BarDiagram(bar: bar, showAngles: showAngles),
                            for (final cut in bar.cuts)
                              CheckboxListTile(
                                key: ValueKey(
                                  'cut-${plan.materialCode}-${bar.index}-${cut.number}',
                                ),
                                value:
                                    job?.checked.contains(
                                      cutMark(plan, bar, cut),
                                    ) ??
                                    false,
                                onChanged:
                                    job == null || job.confirmed || _writing
                                    ? null
                                    : (v) => mark(
                                        job,
                                        cutMark(plan, bar, cut),
                                        v ?? false,
                                      ),
                                title: Text(
                                  '${cut.number} · ${cut.lengthMm} مم · ${cut.label}',
                                ),
                                subtitle: Text(
                                  '${cut.origin}${showAngles ? ' · ${cutAngles(cut)}' : ''}',
                                ),
                              ),
                            Text('المتبقي: ${bar.remainderMm} مم'),
                          ],
                        ),
                      ),
                    ),
                  for (final request in plan.unplaced)
                    Text('لم توضع: ${request.label} · ${request.lengthMm} مم'),
                ],
              ],
            ),
            GlassOrderPanel(
              order: glassOrder([
                for (final (origin, calculation) in calculations)
                  ...glassRequestsFor(
                    calculation,
                    origin: origin == 'الحالي'
                        ? (widget.currentTitle ?? origin)
                        : origin,
                    spec: glassSpecs[origin] ?? '',
                  ),
              ], minimumChargeableAreaMm2: s.minimumGlassAreaMm2),
              minimumSource: s.minimumGlassAreaSource,
            ),
            widget.currentSavedId == null
                ? const Center(
                    child: Text('احفظ التصميم أولاً لإعداد عرض السعر.'),
                  )
                : QuotePage(
                    designId: widget.currentSavedId!,
                    designs: widget.designRepository,
                  ),
          ],
        ),
      ),
    );
  }
}

class BarDiagram extends StatelessWidget {
  const BarDiagram({required this.bar, this.showAngles = true, super.key});
  final BarPlan bar;

  /// False for a plan saved before angles existed: its cuts have no angle
  /// data at all, so «غير محدد / غير محدد» would be misleading.
  final bool showAngles;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 40,
    child: LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final total = bar.lengthMm * 1000;
        return Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            children: [
              Container(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
              ),
              for (final cut in bar.cuts)
                Positioned(
                  left:
                      width *
                      (bar.trimMm * 1000 + cut.startMicrometres) /
                      total,
                  width: width * cut.lengthMm * 1000 / total,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    color: cut.number.isEven
                        ? Theme.of(context).colorScheme.primaryContainer
                        : Theme.of(context).colorScheme.secondaryContainer,
                    child: Center(
                      child: FittedBox(
                        child: Text(
                          showAngles
                              ? '${cut.number}\n${cutAngles(cut)}'
                              : '${cut.number}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ),
              if (bar.remainderMicrometres > 0)
                Positioned(
                  right: 0,
                  width: width * bar.remainderMicrometres / total,
                  top: 0,
                  bottom: 0,
                  child: Container(
                    color: bar.remainderKind == RemainderKind.waste
                        ? Theme.of(context).colorScheme.errorContainer
                        : Theme.of(context).colorScheme.tertiaryContainer,
                    child: const Center(
                      child: Text('باقٍ', overflow: TextOverflow.clip),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );
}

String cutAngles(CutPlacement cut) =>
    '${cut.startAngleDegrees == null ? 'غير محدد' : '${cut.startAngleDegrees}°'} / ${cut.endAngleDegrees == null ? 'غير محدد' : '${cut.endAngleDegrees}°'}';

/// Where a steel piece goes, e.g. «ضلفة · أفقي · ».
String steelPlaceAr(SteelLine st) {
  final role = switch (st.role) {
    PieceRole.frame => 'حلق',
    PieceRole.sash => 'ضلفة',
    PieceRole.mullion => 'قاطع',
    null => null,
  };
  final axis = switch (st.axis) {
    PieceAxis.horizontal => 'أفقي',
    PieceAxis.vertical => 'عمودي',
    null => null,
  };
  return [role, axis].nonNulls.map((t) => '$t · ').join();
}

/// The distinct sources of the consumable rules that make up [code].
String consumableSources(MaterialsCalculation m, String code) => {
  for (final c in m.consumables)
    if (c.materialCode == code)
      '${c.provenance.source}${c.provenance.isVerified ? '' : ' (غير موثّق)'}',
}.join('، ');

/// Material cost from purchase prices (W1.7): one line per priced purchase,
/// totals per currency, and every material without a price named under
/// «بلا سعر» (never counted as zero). Owner only: wrapped in [NotForWorker].
class MaterialCostPanel extends StatelessWidget {
  const MaterialCostPanel({required this.cost, super.key});
  final PurchaseCost cost;

  @override
  Widget build(BuildContext context) => Card(
    key: const ValueKey('material-cost'),
    margin: const EdgeInsets.only(top: 16),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'تكلفة المواد من أسعار الشراء',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          for (final line in cost.priced)
            Text(
              '${line.nameAr}: ${line.purchaseCount} × '
              '${moneyText(line.unitPrice!)} = ${moneyText(line.cost!)}',
            ),
          if (cost.totals.isEmpty)
            const Text('لا مادة مسعّرة بعد.', key: ValueKey('cost-no-total'))
          else
            for (final total in cost.totals.values)
              Text(
                'المجموع: ${moneyText(total)}',
                key: ValueKey('cost-total-${total.currency.name}'),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
          if (cost.totals.length > 1)
            const Text('العملات منفصلة؛ لا يُطبَّق سعر صرف هنا.'),
          if (cost.isLowerBound) const Text('حد أدنى: الأعواد قبل تحسين القص.'),
          if (cost.unpriced.isNotEmpty) ...[
            const SizedBox(height: 8),
            const Text(
              'بلا سعر (غير محسوبة في المجموع):',
              key: ValueKey('cost-unpriced'),
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            for (final line in cost.unpriced)
              Text('${line.nameAr} (${line.materialCode})'),
          ],
          if (cost.notCosted.isNotEmpty)
            Text(
              'لم تُحسب تكلفة ${cost.notCosted.length} بند بلا تحويل شراء '
              '(انظر الرسائل أعلاه).',
              key: const ValueKey('cost-not-costed'),
            ),
          if (!cost.isComplete)
            const Text('المجموع ناقص حتى تُدخل الأسعار والتحويلات الناقصة.'),
        ],
      ),
    ),
  );
}
