import 'dart:async';
import '../../data/draft_repository.dart';
import '../production/production_page.dart';
import '../../data/catalogue_repository.dart';
import '../../data/template_repository.dart';
import '../catalogue/catalogue_page.dart';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../../app/theme.dart';
import '../../data/design_preview.dart';
import '../../data/order_quote_repository.dart';
import '../../data/pricing_models.dart';
import '../../data/quote_repository.dart';
import '../../data/worker_mode.dart';
import 'elevation_scene.dart';
import '../../data/storage.dart';
import '../../documents/cut_sheet_pdf.dart';
import '../../documents/cut_sheet_preview_page.dart';
import '../library/saved_designs_page.dart';
import '../orders/orders_page.dart';
import '../../data/order_repository.dart';
import 'calculation_panel.dart';
import 'design_state.dart';
import 'templates_page.dart';
import 'window_painter.dart';
import '../help/help_widgets.dart';
import '../help/help_texts.dart';

final sampleSystem = experimentalAtlantik750.reference;

/// Where a NEW design goes when it is first saved: an order line with its
/// place, asked once before the designer opens (AGENT-013 part 1).
class OrderTarget {
  const OrderTarget({
    required this.orderId,
    required this.orderTitle,
    this.location = '',
  });
  final int orderId;
  final String orderTitle;
  final String location;
}

class DesignerPage extends StatefulWidget {
  const DesignerPage({this.storage, this.orderTarget, super.key});

  /// `null` when this device has no durable storage (e.g. web preview).
  final AppStorage? storage;

  /// Set when drawing a new line of an order: the first save adds the
  /// design to that order and closes the designer. No draft is kept in this
  /// mode (the single draft slot stays with the free designer).
  final OrderTarget? orderTarget;
  @override
  State<DesignerPage> createState() => _DesignerPageState();
}

class _DesignerPageState extends State<DesignerPage> {
  final _width = TextEditingController(text: '1200');
  final _height = TextEditingController(text: '1500');
  final _glassSpec = TextEditingController();
  final _drawingFocus = FocusNode(debugLabel: 'Drawing keyboard');
  Boundary? _selectedBoundary;
  final _undo = <String>[];
  final _redo = <String>[];
  String _historyCurrent = '';
  bool _restoringHistory = false;
  final _quantity = TextEditingController(text: '1');
  final _quickColumns = TextEditingController(text: '2');
  final _quickRows = TextEditingController(text: '1');
  final List<EditableColumn> _columns = [];
  (int, int) _selected = (0, 0);

  /// Bumped on structural edits so editors rebuild with fresh controllers.
  int _revision = 0;
  ResolvedLayout? _lastValid;

  /// Size of the drawing canvas from the last layout pass.
  Size _canvas = Size.zero;
  _Drag? _drag;

  // Saved state. [_savedJson] is the design JSON at the last save/open.
  int? _savedId;
  String? _savedTitle;
  String? _savedJson;
  bool _saving = false;
  Timer? _draftTimer;
  Future<void> _draftWrites = Future.value();
  bool _recoveringDraft = true;
  late final AppLifecycleListener _lifecycle;

  SystemDefinition _activeSystem = experimentalAtlantik750;
  SystemDefinition _preferredSystem = experimentalAtlantik750;

  /// Authored formulas of the active catalogue version (W1.5); null means
  /// the system's fixed numbers.
  FormulaSet? _activeFormulas;
  FormulaSet? _preferredFormulas;

  /// Item editor panels (customer journey step 3): profile colours chosen
  /// here (saved with the design's colour preview), the catalogue for the
  /// accessory list, and the pricing settings for the live price.
  ProfileColour _inside = ProfileColour.white;
  ProfileColour _outside = ProfileColour.white;
  bool _coloursChosen = false;
  WorkshopCatalogue? _catalogue;
  Fields? _pricing;
  bool _worker = true;
  bool _preferenceReady = false;
  bool _preferenceLoadFailed = false;
  SystemReference get sampleSystem => _activeSystem.reference;

  @override
  void initState() {
    super.initState();
    _applyPreset(layoutPresets.first, notify: false);
    _savedJson = _designJson(_resolve());
    _historyCurrent = _captureEditor();
    _lifecycle = AppLifecycleListener(onInactive: () => _flushDraft());
    _restorePreference();
    _loadPanels();
  }

  /// Catalogue, pricing settings and worker mode for the side panels. Any
  /// failure just leaves that panel explaining what is missing.
  Future<void> _loadPanels() async {
    final storage = widget.storage;
    if (storage == null) return;
    final db = storage.repository.db;
    WorkshopCatalogue? catalogue;
    Fields? pricing;
    var worker = true;
    try {
      catalogue = await CatalogueRepository(db).load();
    } on Object {
      catalogue = null;
    }
    try {
      pricing = await QuoteRepository(db).settings();
    } on Object {
      pricing = null;
    }
    try {
      worker = await WorkerMode.of(db).load();
    } on Object {
      worker = true;
    }
    if (!mounted) return;
    setState(() {
      _catalogue = catalogue;
      _pricing = pricing;
      _worker = worker;
    });
  }

  Future<void> _restorePreference() async {
    try {
      final preferred = await widget.storage?.production.preferredSystem();
      final formulas = preferred == null ? null : await _formulasOf(preferred);
      if (!mounted) return;
      setState(() {
        _preferredSystem = preferred ?? experimentalAtlantik750;
        _activeSystem = _preferredSystem;
        _preferredFormulas = formulas;
        _activeFormulas = formulas;
        _savedJson = _designJson(_resolve());
        _preferenceReady = true;
      });
      if (widget.orderTarget == null) {
        await _checkDraft();
      } else {
        _recoveringDraft = false;
      }
    } catch (_) {
      _recoveringDraft = false;
      if (mounted) {
        setState(() {
          _preferenceReady = true;
          _preferenceLoadFailed = true;
        });
      }
    }
  }

  /// Formulas saved in the catalogue for [system]'s version. A broken set
  /// (two formulas for one target) is reported and the fixed numbers apply.
  Future<FormulaSet?> _formulasOf(SystemDefinition system) async {
    final storage = widget.storage;
    if (storage == null) return null;
    try {
      return await CatalogueRepository(
        storage.repository.db,
      ).formulasFor(system.reference);
    } on FormulaSetException catch (e) {
      _toast('${e.messageAr} يُحسب بالأرقام الثابتة.');
      return null;
    } catch (_) {
      return null;
    }
  }

  bool _sameVersion(SystemDefinition a, SystemDefinition b) =>
      a.reference.id == b.reference.id &&
      a.reference.version == b.reference.version;

  void _scheduleDraft() {
    if (_recoveringDraft ||
        widget.storage == null ||
        widget.orderTarget != null) {
      return;
    }
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 650), _flushDraft);
  }

  Future<void> _flushDraft() {
    if (_recoveringDraft ||
        widget.storage == null ||
        widget.orderTarget != null ||
        !mounted) {
      return Future.value();
    }
    _draftTimer?.cancel();
    final repo = DraftRepository(widget.storage!.repository.db);
    final dirty = _isDirty(_resolve());
    final data = <String, Object?>{
      'editor': _captureEditor(),
      'system': systemDefinitionToJson(_activeSystem),
      if (_activeFormulas case final f?) 'formulas': f.toJson(),
      'savedId': _savedId,
      'savedTitle': _savedTitle,
      'savedJson': _savedJson ?? '',
      'editedAt': DateTime.now().toUtc().toIso8601String(),
    };
    _draftWrites = _draftWrites
        .then((_) async {
          if (dirty) {
            await repo.write(data);
          } else {
            await repo.clear();
          }
        })
        .catchError((Object _) {
          if (mounted) {
            _toast('تعذّر حفظ المسودة تلقائياً. احفظ التصميم يدوياً.');
          }
        });
    return _draftWrites;
  }

  Future<void> _checkDraft() async {
    final storage = widget.storage;
    if (storage == null) {
      _recoveringDraft = false;
      return;
    }
    final repo = DraftRepository(storage.repository.db);
    try {
      final data = await repo.read();
      if (!mounted) return;
      if (data != null) {
        validateDraft(data);
        final recover = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            title: const Text('وُجدت مسودة غير محفوظة'),
            content: const Text(
              'يمكن استرجاعها دون استبدال التصميم المحفوظ حتى تضغط حفظ.',
            ),
            actions: [
              TextButton(
                key: const ValueKey('discard-draft'),
                onPressed: () => Navigator.pop(context, false),
                child: const Text('تجاهل'),
              ),
              FilledButton(
                key: const ValueKey('recover-draft'),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('استرجاع'),
              ),
            ],
          ),
        );
        if (!mounted) return;
        if (recover == true) {
          var savedId = data['savedId'] as int?;
          if (savedId != null &&
              !(await storage.repository.list()).any((d) => d.id == savedId)) {
            savedId = null;
          }
          if (!mounted) return;
          setState(() {
            _activeSystem = systemDefinitionFromJson(
              Map<String, Object?>.from(data['system'] as Map),
            );
            _activeFormulas = data['formulas'] == null
                ? null
                : FormulaSet.fromJson(data['formulas']);
            _restoreEditor(data['editor'] as String);
            _savedId = savedId;
            _savedTitle = data['savedTitle'] as String?;
            _savedJson = data['savedJson'] as String;
            _clearHistory();
          });
        } else {
          await repo.clear();
        }
      }
    } catch (_) {
      if (mounted) _toast('تعذّر قراءة المسودة؛ لم يتغيّر التصميم المحفوظ.');
    }
    _recoveringDraft = false;
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    _lifecycle.dispose();
    _drawingFocus.dispose();
    _glassSpec.dispose();
    _width.dispose();
    _height.dispose();
    _quantity.dispose();
    _quickColumns.dispose();
    _quickRows.dispose();
    for (final c in _columns) {
      c.dispose();
    }
    super.dispose();
  }

  ResolvedLayout _resolve() {
    final layout = resolveLayout(
      width: _width.text,
      height: _height.text,
      quantity: _quantity.text,
      columns: _columns,
    );
    if (layout.isValid) _lastValid = layout;
    return layout;
  }

  int get _w => parseLength(_width.text) ?? 1200;
  int get _h => parseLength(_height.text) ?? 1500;

  /// Switches the typing unit and rewrites every length field in it.
  void _setUnit(LengthUnit next) {
    final prev = lengthUnit.value;
    if (prev == next) return;
    String convert(String text) => switch (parseLength(text, unit: prev)) {
      final mm? => formatLength(mm, next),
      null => text,
    };
    _edit(() {
      for (final c in [_width, _height]) {
        c.text = convert(c.text);
      }
      for (final col in _columns) {
        col.width.text = convert(col.width.text);
        for (final r in col.rows) {
          r.height.text = convert(r.height.text);
        }
      }
      lengthUnit.value = next;
    });
  }

  String _captureEditor() => jsonEncode({
    'width': _width.text,
    'height': _height.text,
    'quantity': _quantity.text,
    'glass': _glassSpec.text,
    'unit': lengthUnit.value.index,
    'columns': [
      for (final c in _columns)
        {
          'size': c.width.text,
          'entered': c.entered,
          'locked': c.locked,
          'rows': [
            for (final r in c.rows)
              {
                'size': r.height.text,
                'entered': r.entered,
                'locked': r.locked,
                'opening': r.opening.index,
              },
          ],
        },
    ],
  });
  void _clearHistory() {
    _undo.clear();
    _redo.clear();
    _selectedBoundary = null;
    _historyCurrent = _captureEditor();
  }

  void _checkpoint() {
    if (_restoringHistory || _historyCurrent.isEmpty) return;
    _undo.add(_historyCurrent);
    if (_undo.length > 100) _undo.removeAt(0);
    _redo.clear();
  }

  void _restoreEditor(String text) {
    final j = jsonDecode(text) as Map;
    _restoringHistory = true;
    lengthUnit.value = LengthUnit.values[j['unit'] as int];
    _width.text = j['width'] as String;
    _height.text = j['height'] as String;
    _quantity.text = j['quantity'] as String;
    _glassSpec.text = j['glass'] as String;
    _replaceColumns([
      for (final c in j['columns'] as List)
        EditableColumn(0, [
            for (final r in c['rows'] as List)
              EditableRow(0, OpeningMode.values[r['opening'] as int])
                ..height.text = r['size'] as String
                ..entered = r['entered'] as bool
                ..locked = r['locked'] as bool,
          ])
          ..width.text = c['size'] as String
          ..entered = c['entered'] as bool
          ..locked = c['locked'] as bool,
    ]);
    _selected = (0, 0);
    _selectedBoundary = null;
    _drag = null;
    _lastValid = null;
    _resolve();
    _revision++;
    _historyCurrent = text;
    _restoringHistory = false;
  }

  void _historyStep(bool redo) {
    final from = redo ? _redo : _undo;
    final to = redo ? _undo : _redo;
    if (from.isEmpty) return;
    setState(() {
      to.add(_captureEditor());
      _restoreEditor(from.removeLast());
    });
    _scheduleDraft();
  }

  void _typed([EditableSpan? span]) {
    _checkpoint();
    setState(() {
      if (span != null) span.entered = true;
      _historyCurrent = _captureEditor();
    });
    _scheduleDraft();
  }

  KeyEventResult _drawingKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final control =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    if (control && key == LogicalKeyboardKey.keyZ) {
      _historyStep(false);
      return KeyEventResult.handled;
    }
    if (control && key == LogicalKeyboardKey.keyY) {
      _historyStep(true);
      return KeyEventResult.handled;
    }
    final b = _selectedBoundary;
    if (b == null) return KeyEventResult.ignored;
    final delta = b.vertical
        ? (key == LogicalKeyboardKey.arrowRight
              ? 10
              : key == LogicalKeyboardKey.arrowLeft
              ? -10
              : 0)
        : (key == LogicalKeyboardKey.arrowDown
              ? 10
              : key == LogicalKeyboardKey.arrowUp
              ? -10
              : 0);
    if (delta == 0) return KeyEventResult.ignored;
    final layout = _resolve();
    if (!layout.isValid ||
        b.column >= _columns.length ||
        b.index + 1 >=
            (b.vertical ? _columns.length : _columns[b.column].rows.length)) {
      return KeyEventResult.handled;
    }
    final spans = b.vertical
        ? _columns as List<EditableSpan>
        : _columns[b.column].rows;
    final sizes = b.vertical
        ? layout.columnWidths
        : layout.rowHeights[b.column];
    final i = b.index;
    final last = spans.length - 1;
    if (spans[i].locked || (i + 1 != last && spans[i + 1].locked)) {
      _toast('القاطع مقفل؛ افتح القفل أولاً.');
      return KeyEventResult.handled;
    }
    final a = sizes[i] + delta;
    final other = sizes[i + 1] - delta;
    if (a < minSpanMm || other < minSpanMm) return KeyEventResult.handled;
    _edit(() {
      spans[i].size.text = formatLength(a);
      spans[i].entered = true;
      if (i + 1 != last) {
        spans[i + 1].size.text = formatLength(other);
        spans[i + 1].entered = true;
      }
    });
    return KeyEventResult.handled;
  }

  void _edit(VoidCallback change) {
    _checkpoint();
    setState(() {
      change();
      _revision++;
      final (c, r) = _selected;
      final col = c.clamp(0, _columns.length - 1);
      _selected = (col, r.clamp(0, _columns[col].rows.length - 1));
      _historyCurrent = _captureEditor();
    });
    _scheduleDraft();
  }

  void _replaceColumns(List<EditableColumn> next) {
    for (final c in _columns) {
      c.dispose();
    }
    _columns
      ..clear()
      ..addAll(next);
  }

  void _applyPreset(LayoutPreset preset, {bool notify = true}) {
    void apply() {
      final widths = splitByFractions(_w, [
        for (final c in preset.columns) c.$1,
      ]);
      _replaceColumns([
        for (final (i, (_, rows)) in preset.columns.indexed)
          EditableColumn(widths[i], [
            for (final (j, h) in splitByFractions(_h, [
              for (final r in rows) r.$1,
            ]).indexed)
              EditableRow(h, rows[j].$2),
          ]),
      ]);
      _selected = (0, 0);
    }

    notify ? _edit(apply) : apply();
  }

  void _distributeColumns() => distributeEqual(_columns, _w);

  void _distributeRows(EditableColumn column) =>
      distributeEqual(column.rows, _h);

  SpanFlags _flags(DimKind kind, int column, int index) {
    EditableSpan? span;
    if (kind == DimKind.column && index < _columns.length) {
      span = _columns[index];
    } else if (kind == DimKind.row &&
        column < _columns.length &&
        index < _columns[column].rows.length) {
      span = _columns[column].rows[index];
    }
    return (entered: span?.entered ?? true, locked: span?.locked ?? false);
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  // ------------------------------------------------------------ persistence

  String? _designJson(ResolvedLayout layout, {String? glassSpec}) =>
      layout.isValid
      ? jsonEncode({
          'design': gridDesignToJson(layout.toDesign(sampleSystem)),
          'glassSpec': (glassSpec ?? _glassSpec.text).trim(),
          if (_coloursChosen) 'colours': '${_inside.name}/${_outside.name}',
        })
      : null;

  bool _isDirty(ResolvedLayout layout) => _designJson(layout) != _savedJson;

  Future<void> _save() async {
    if (_preferenceLoadFailed) {
      _toast('تعذّر قراءة النظام المفضّل. اختر النظام من الكتالوج قبل الحفظ.');
      return;
    }
    final storage = widget.storage;
    if (storage == null) {
      _toast(
        'الحفظ غير متاح في معاينة المتصفح. استعمل نسخة Windows أو الهاتف.',
      );
      return;
    }
    final layout = _resolve();
    if (!layout.isValid) {
      _toast('أكمل المقاسات قبل الحفظ.');
      return;
    }
    final savedGlassSpec = _glassSpec.text;
    final design = layout.toDesign(sampleSystem);
    DesignSnapshot snapshot;
    try {
      snapshot = DesignSnapshot.calculate(
        design,
        _activeSystem,
        formulas: _activeFormulas,
      );
    } on Exception catch (e) {
      if (e is! EngineRejection && e is! FormulaRejection) rethrow;
      // Keep the design even when this system cannot calculate it yet.
      snapshot = DesignSnapshot(design: design, system: _activeSystem);
    }
    var id = _savedId;
    var title = _savedTitle;
    if (id == null) {
      title = await askTitle(
        context,
        'حفظ التصميم',
        'شباك ${layout.widthMm}×${layout.heightMm}',
      );
      if (title == null || !mounted) return;
    }
    setState(() => _saving = true);
    try {
      id = await storage.repository.db.transaction(() async {
        final savedId = id;
        final int next;
        if (savedId == null) {
          next = await storage.repository.create(title!, snapshot);
          final target = widget.orderTarget;
          if (target != null) {
            await OrderRepository(
              storage.repository.db,
            ).addDesign(target.orderId, next, location: target.location);
          }
        } else {
          await storage.repository.update(savedId, title!, snapshot);
          next = savedId;
        }
        await storage.production.saveGlassSpec(next, savedGlassSpec);
        if (_coloursChosen) {
          final previews = DesignPreviewRepository(storage.repository.db);
          final old = await previews.load(next);
          await previews.save(
            next,
            old.copyWith(inside: _inside, outside: _outside),
          );
        }
        return next;
      });
      if (!mounted) return;
      setState(() {
        _savedId = id;
        _savedTitle = title;
        _savedJson = _designJson(layout, glassSpec: savedGlassSpec);
      });
      await _flushDraft();
      if (!mounted) return;
      if (widget.orderTarget != null && _savedId == id) {
        Navigator.pop(context, id);
        return;
      }
      _toast(
        snapshot.result == null
            ? 'تم الحفظ (بدون حساب: هذا النظام لا يدعم التصميم بعد)'
            : 'تم الحفظ',
      );
    } on Object {
      _toast('تعذّر الحفظ. لم يتغيّر شيء.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirmDiscard() async {
    if (!_isDirty(_resolve())) return true;
    return confirm(
      context,
      title: 'تعديلات غير محفوظة',
      message:
          'في تعديلات على «${_savedTitle ?? 'تصميم جديد'}» لم تُحفظ. تكمل بدون حفظها؟',
      action: 'تجاهل التعديلات',
      danger: true,
    );
  }

  Future<void> _openOrders() async {
    final storage = widget.storage;
    if (storage == null) {
      _toast('الطلبيات غير متاحة في معاينة المتصفح.');
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => OrdersPage(storage: storage)),
    );
  }

  Future<void> _openLibrary() async {
    final storage = widget.storage;
    if (storage == null) {
      _toast('المحفوظات غير متاحة في معاينة المتصفح.');
      return;
    }
    final id = await Navigator.push<int>(
      context,
      MaterialPageRoute(builder: (_) => SavedDesignsPage(storage: storage)),
    );
    if (!mounted) return;
    // The open design may have been renamed or deleted meanwhile.
    if (_savedId != null) {
      final current = (await storage.repository.list())
          .where((d) => d.id == _savedId)
          .firstOrNull;
      if (!mounted) return;
      setState(() {
        if (current == null) {
          _savedId = null;
          _savedTitle = null;
          _savedJson = _designJson(_resolve());
        } else {
          _savedTitle = current.title;
        }
      });
    }
    if (id == null || id == _savedId) return;
    if (!await _confirmDiscard() || !mounted) return;
    await _load(storage, id);
  }

  Future<void> _load(AppStorage storage, int id) async {
    final String title;
    final DesignSnapshot snapshot;
    final String glassSpec;
    try {
      glassSpec = await storage.production.glassSpec(id);
      (title, snapshot) = await storage.repository.load(id);
    } on FormatException {
      _toast('هذا التصميم المحفوظ تالف ولا يمكن فتحه.');
      return;
    }
    if (!mounted) return;
    final d = snapshot.design;
    _activeSystem = snapshot.system;
    _activeFormulas = snapshot.formulas;
    final colours = await DesignPreviewRepository(
      storage.repository.db,
    ).saved(id).catchError((_) => null);
    if (!mounted) return;
    _inside = colours?.inside ?? ProfileColour.white;
    _outside = colours?.outside ?? ProfileColour.white;
    _coloursChosen = colours != null;
    _edit(() {
      _glassSpec.text = glassSpec;
      _width.text = formatLength(d.widthMm);
      _height.text = formatLength(d.heightMm);
      _quantity.text = '${d.quantity}';
      _replaceColumns([
        for (final c in d.columns)
          EditableColumn(c.widthMm, [
            for (final r in c.rows) EditableRow(r.heightMm, r.opening),
          ]),
      ]);
      _selected = (0, 0);
      _savedId = id;
      _savedTitle = title;
    });
    setState(() {
      _savedJson = _designJson(_resolve());
      _clearHistory();
    });
    final ref = snapshot.system.reference;
    if (ref.id != sampleSystem.id || ref.version != sampleSystem.version) {
      _toast(
        'صُمم هذا الشباك بنظام ${ref.systemName} ${ref.version}؛ يُعرض بالحساب الحالي.',
      );
    }
  }

  void _openCutSheet() {
    final layout = _resolve();
    if (!layout.isValid) {
      _toast('أكمل المقاسات أولاً.');
      return;
    }
    final GridWindowCalculation calc;
    try {
      calc = calculateGridWindow(
        layout.toDesign(sampleSystem),
        _activeSystem,
        formulas: _activeFormulas,
      );
    } on FormulaRejection catch (e) {
      _toast('لا يمكن إصدار ورقة تفصيل: ${e.messageAr}');
      return;
    } on EngineRejection {
      _toast('لا يمكن إصدار ورقة تفصيل: هذا التصميم غير محسوب بهذا النظام.');
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => CutSheetPreviewPage(
          data: CutSheetData(
            title: _savedTitle ?? 'تصميم غير محفوظ',
            layout: layout,
            calculation: calc,
            createdAt: DateTime.now(),
          ),
        ),
      ),
    );
  }

  Future<void> _newDesign() async {
    if (!await _confirmDiscard() || !mounted) return;
    _activeSystem = _preferredSystem;
    _activeFormulas = _preferredFormulas;
    _inside = ProfileColour.white;
    _outside = ProfileColour.white;
    _coloursChosen = false;
    _reset();
    setState(() {
      _savedId = null;
      _savedTitle = null;
      _glassSpec.clear();
      _clearHistory();
      _savedJson = _designJson(_resolve());
    });
  }

  // ------------------------------------------------------ drawing gestures

  WindowGeometry? _geometry() {
    final shown = _lastValid;
    if (shown == null || _canvas == Size.zero) return null;
    return WindowGeometry(shown, _canvas, selectedColumn: _selected.$1);
  }

  bool _canDrag(Offset p, {required bool vertical}) =>
      _geometry()?.hitBoundary(p)?.vertical == vertical;

  void _dragStart(DragStartDetails d) {
    final g = _geometry();
    final b = g?.hitBoundary(d.localPosition);
    if (g == null || b == null) return;
    _drawingFocus.requestFocus();
    _selectedBoundary = b;
    _checkpoint();
    final layout = g.layout;
    final int a;
    final int pair;
    if (b.vertical) {
      a = layout.columnWidths[b.index];
      pair = a + layout.columnWidths[b.index + 1];
    } else {
      a = layout.rowHeights[b.column][b.index];
      pair = a + layout.rowHeights[b.column][b.index + 1];
      _selected = (b.column, b.index);
    }
    setState(() {
      _drag = _Drag(
        b,
        b.vertical ? d.localPosition.dx : d.localPosition.dy,
        a,
        pair,
        g.scale,
      );
    });
  }

  void _dragUpdate(DragUpdateDetails d) {
    final drag = _drag;
    if (drag == null) return;
    final b = drag.boundary;
    final pos = b.vertical ? d.localPosition.dx : d.localPosition.dy;
    final mm = ((pos - drag.start) / drag.scale).round();
    final spans = b.vertical
        ? _columns as List<EditableSpan>
        : _columns[b.column].rows;
    final moved = moveBoundary(spans, b.index, drag.startA + mm, drag.pair);
    if (!moved) {
      _toast('أحد الجزأين مقفل. افتح القفل أولاً لتحريك القاطع.');
      setState(() => _drag = null);
      return;
    }
    setState(() {});
  }

  void _dragEnd([Object? _]) => setState(() {
    _drag = null;
    _historyCurrent = _captureEditor();
    _scheduleDraft();
  });

  void _tap(TapUpDetails d) {
    _drawingFocus.requestFocus();
    final g = _geometry();
    if (g == null) return;
    final boundary = g.hitBoundary(d.localPosition);
    if (boundary != null) {
      setState(() => _selectedBoundary = boundary);
      return;
    }
    _selectedBoundary = null;
    final label = g.hitLabel(
      d.localPosition,
      (k, c, i) => _flags(k, c, i).locked,
    );
    if (label != null) {
      _editDimension(label);
      return;
    }
    final hit = g.hitCell(d.localPosition);
    if (hit != null) setState(() => _selected = hit);
  }

  Future<void> _editDimension(DimLabel label) async {
    final List<EditableSpan>? spans = switch (label.kind) {
      DimKind.column => _columns,
      DimKind.row => _columns[label.column].rows,
      _ => null,
    };
    final isAuto = spans != null && label.index == spans.length - 1;
    final span = spans?[label.index];
    final title = switch (label.kind) {
      DimKind.width => 'عرض الشباك',
      DimKind.height => 'ارتفاع الشباك',
      DimKind.column => 'عرض العمود ${label.index + 1}',
      DimKind.row =>
        'ارتفاع الخانة ${label.index + 1} · عمود ${label.column + 1}',
    };
    final result = await showDialog<(int, bool)>(
      context: context,
      builder: (context) => _DimensionDialog(
        title: title,
        value: label.value,
        isAuto: isAuto,
        canLock: span != null && !isAuto,
        locked: span?.locked ?? false,
      ),
    );
    if (result == null || !mounted) return;
    final (value, lock) = result;
    String? error;
    _edit(() {
      switch (label.kind) {
        case DimKind.width:
          _width.text = formatLength(value);
        case DimKind.height:
          _height.text = formatLength(value);
        case DimKind.column || DimKind.row:
          span!.locked = false;
          if (value != label.value) {
            error = setSpan(
              spans!,
              label.index,
              value,
              label.kind == DimKind.column ? _w : _h,
            );
          }
          if (!isAuto) span.locked = lock;
      }
    });
    if (error != null) _toast(error!);
  }

  void _addColumn() => _edit(() {
    _columns.add(EditableColumn(0, [EditableRow(_h, OpeningMode.hingedRight)]));
    _distributeColumns();
    _selected = (_columns.length - 1, 0);
  });

  void _removeColumn(int index) => _edit(() {
    _columns.removeAt(index).dispose();
    _distributeColumns();
  });

  void _splitSelected() => _edit(() {
    final (c, r) = _selected;
    final column = _columns[c];
    column.rows.insert(r + 1, EditableRow(0, column.rows[r].opening));
    _distributeRows(column);
    _selected = (c, r + 1);
  });

  void _removeSelectedRow() => _edit(() {
    final (c, r) = _selected;
    _columns[c].rows.removeAt(r).height.dispose();
    _distributeRows(_columns[c]);
  });

  void _reset() => _edit(() {
    _width.text = formatLength(1200);
    _height.text = formatLength(1500);
    _quantity.text = '1';
    _applyPreset(layoutPresets.first, notify: false);
  });

  // ------------------------------------------------- C4/C15/C13 accelerators

  /// C4: one press builds [columns] equal columns of [rows] equal rows. The
  /// mm remainder goes to the last column and the last row, so the sums stay
  /// exactly at the outer size. Bounds are the designer's own limits.
  void _applyQuickGrid() {
    final columns = int.tryParse(normalizeDigits(_quickColumns.text).trim());
    final rows = int.tryParse(normalizeDigits(_quickRows.text).trim());
    final width = parseLength(_width.text);
    final height = parseLength(_height.text);
    if (width == null || height == null) {
      _toast('أدخل العرض والارتفاع أولاً.');
      return;
    }
    if (columns == null || columns < 1 || columns > maxColumns) {
      _toast('عدد الأعمدة من 1 إلى $maxColumns.');
      return;
    }
    if (rows == null || rows < 1 || rows > maxRowsPerColumn) {
      _toast('عدد الصفوف من 1 إلى $maxRowsPerColumn.');
      return;
    }
    final widths = equalSplit(width, columns);
    if (widths == null) {
      _toast(
        'العرض ${formatLength(width)} ${unitLabel()} لا يكفي لـ $columns '
        'أعمدة: أقل عرض للعمود ${formatLength(minSpanMm)} ${unitLabel()}.',
      );
      return;
    }
    final heights = equalSplit(height, rows);
    if (heights == null) {
      _toast(
        'الارتفاع ${formatLength(height)} ${unitLabel()} لا يكفي لـ $rows '
        'صفوف: أقل ارتفاع للخانة ${formatLength(minSpanMm)} ${unitLabel()}.',
      );
      return;
    }
    _edit(() {
      final previous = [..._columns];
      _replaceColumns([
        for (final (i, w) in widths.indexed)
          EditableColumn(w, [
            for (final (j, h) in heights.indexed)
              EditableRow(
                h,
                i < previous.length && j < previous[i].rows.length
                    ? previous[i].rows[j].opening
                    : OpeningMode.hingedRight,
              ),
          ]),
      ]);
      _selected = (0, 0);
    });
  }

  /// C15: mirror the window left↔right. Column order is reversed and every
  /// handed pane swaps sides; fixed and tilt panes keep their type. Sizes move
  /// with their position from the left, so the calculation does not change.
  void _mirror() {
    final layout = _resolve();
    if (!layout.isValid) {
      _toast('أكمل المقاسات قبل العكس.');
      return;
    }
    final mirrored = mirrorLayout(layout);
    final count = _columns.length;
    _edit(() {
      final old = [..._columns];
      _replaceColumns([
        for (final (i, w) in mirrored.columnWidths.indexed)
          EditableColumn(w, [
              for (final (j, h) in mirrored.rowHeights[i].indexed)
                EditableRow(h, mirrored.openings[i][j])
                  ..entered = old[count - 1 - i].rows[j].entered
                  ..locked = old[count - 1 - i].rows[j].locked,
            ])
            ..entered = old[count - 1 - i].entered
            ..locked = old[count - 1 - i].locked,
      ]);
      _selected = (count - 1 - _selected.$1, _selected.$2);
    });
  }

  /// C13: saves the current split (openings and proportions only) by name.
  Future<void> _saveTemplate() async {
    final storage = widget.storage;
    if (storage == null) {
      _toast('القوالب غير متاحة في معاينة المتصفح.');
      return;
    }
    final layout = _resolve();
    if (!layout.isValid) {
      _toast('أكمل المقاسات قبل حفظ القالب.');
      return;
    }
    final name = await askTitle(
      context,
      'حفظ كقالب',
      'شباك ${layout.widthMm}×${layout.heightMm}',
    );
    if (name == null || !mounted) return;
    try {
      final template = DesignTemplate.fromDesign(
        name,
        layout.toDesign(sampleSystem),
      );
      await TemplateRepository(storage.repository.db).create(template);
      if (!mounted) return;
      _toast('تم حفظ القالب «${template.name}»');
    } on Object {
      if (mounted) _toast('تعذّر حفظ القالب. لم يتغيّر شيء.');
    }
  }

  Future<void> _openTemplates() async {
    final storage = widget.storage;
    if (storage == null) {
      _toast('القوالب غير متاحة في معاينة المتصفح.');
      return;
    }
    final applied = await Navigator.push<TemplateApplication>(
      context,
      MaterialPageRoute(
        builder: (_) => TemplatesPage(
          repository: TemplateRepository(storage.repository.db),
          systemName: _activeSystem.reference.systemName,
          supportedOpenings: _activeSystem.supportedOpenings,
        ),
      ),
    );
    if (applied == null || !mounted) return;
    _applyTemplate(applied);
  }

  /// Applies a template on the CURRENT system as a new, unsaved design.
  void _applyTemplate(TemplateApplication applied) {
    final template = applied.template;
    final unsupported = [
      for (final o in template.openings)
        if (!_activeSystem.supportedOpenings.contains(o)) o,
    ];
    if (unsupported.isNotEmpty) {
      _toast(
        'القالب غير مدعوم في النظام الحالي '
        '(${_activeSystem.reference.systemName}): '
        'نوع الفتح ${unsupported.map(openingLabel).join('، ')}. '
        'لم يُطبَّق شيء ولم يُستبدل بنوع آخر.',
      );
      return;
    }
    final quantity = parsePositive(_quantity.text, maxQuantity) ?? 1;
    final (layout, error) = template.layoutAt(
      widthMm: applied.widthMm,
      heightMm: applied.heightMm,
      quantity: quantity,
    );
    if (layout == null) {
      _toast(error ?? 'تعذّر تطبيق القالب على هذا المقاس.');
      return;
    }
    _edit(() {
      _width.text = formatLength(layout.widthMm);
      _height.text = formatLength(layout.heightMm);
      _glassSpec.clear();
      _replaceColumns([
        for (final (i, w) in layout.columnWidths.indexed)
          EditableColumn(w, [
            for (final (j, h) in layout.rowHeights[i].indexed)
              EditableRow(h, layout.openings[i][j]),
          ]),
      ]);
      _selected = (0, 0);
      _savedId = null;
      _savedTitle = null;
    });
    setState(() {
      _savedJson = _designJson(_resolve());
      _clearHistory();
    });
    _toast('طُبّق القالب «${template.name}»');
  }

  @override
  Widget build(BuildContext context) {
    if (!_preferenceReady) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final layout = _resolve();
    final phone = MediaQuery.sizeOf(context).width < 520;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        titleSpacing: phone ? 14 : 20,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: Palette.surface,
                border: Border.all(color: Palette.border),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Image.asset(
                'assets/brand/logo-1024.png',
                width: 26,
                height: 26,
                semanticLabel: 'شعار PVC DIAMOND',
              ),
            ),
            const SizedBox(width: 12),
            const Flexible(
              child: Text(
                'PVC DIAMOND',
                textDirection: TextDirection.ltr,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  fontSize: 18,
                ),
              ),
            ),
          ],
        ),
        actions: [
          // On a phone «?» is the first entry of «المزيد» (no room left).
          if (!phone) const HelpButton(HelpTopic.designer),
          IconButton(
            tooltip: 'مواد وشراء وقص',
            icon: const Icon(Icons.factory_outlined),
            onPressed: () {
              final storage = widget.storage;
              final layout = _resolve();
              if (storage == null || !layout.isValid) {
                _toast('يتطلب التصنيع نسخة الجهاز وتصميماً صالحاً.');
                return;
              }
              try {
                final calc = calculateGridWindow(
                  layout.toDesign(sampleSystem),
                  _activeSystem,
                  formulas: _activeFormulas,
                );
                Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => ProductionPage(
                      catalogueRepository: CatalogueRepository(
                        storage.repository.db,
                      ),
                      designRepository: storage.repository,
                      calculation: calc,
                      currentSavedId: _savedId,
                      glassSpec: _glassSpec.text.trim(),
                      currentTitle: _savedTitle ?? 'تصميم غير محفوظ',
                    ),
                  ),
                );
              } on FormulaRejection catch (e) {
                _toast(e.messageAr);
              } on EngineRejection {
                _toast('التصميم غير محسوب؛ راجع المقاسات والنظام.');
              }
            },
          ),
          IconButton(
            tooltip: 'الشركات والأنظمة',
            icon: const Icon(Icons.account_tree_outlined),
            onPressed: _chooseSystem,
          ),
          if (!phone && widget.orderTarget == null)
            IconButton(
              key: const ValueKey('new-design'),
              tooltip: 'تصميم جديد',
              onPressed: _newDesign,
              icon: const Icon(Icons.note_add_outlined),
            ),
          IconButton(
            key: const ValueKey('templates'),
            tooltip: 'القوالب',
            onPressed: _openTemplates,
            icon: const Icon(Icons.bookmarks_outlined),
          ),
          if (!phone && widget.orderTarget == null)
            IconButton(
              key: const ValueKey('orders'),
              tooltip: 'الطلبيات والزبائن',
              onPressed: _openOrders,
              icon: const Icon(Icons.assignment_outlined),
            ),
          if (widget.orderTarget == null)
            IconButton(
              key: const ValueKey('library'),
              tooltip: 'المحفوظات',
              onPressed: _openLibrary,
              icon: const Icon(Icons.folder_open_outlined),
            ),
          if (!phone)
            IconButton(
              key: const ValueKey('cut-sheet'),
              tooltip: 'ورقة تفصيل PDF',
              onPressed: _openCutSheet,
              icon: const Icon(Icons.picture_as_pdf_outlined),
            ),
          IconButton(
            key: const ValueKey('save'),
            tooltip: 'حفظ',
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.save_outlined),
          ),
          if (phone)
            PopupMenuButton<String>(
              key: const ValueKey('more'),
              tooltip: 'المزيد',
              onSelected: (v) => switch (v) {
                'pdf' => _openCutSheet(),
                'templates' => _openTemplates(),
                'orders' => _openOrders(),
                'help' => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const HelpPage(HelpTopic.designer),
                  ),
                ),
                _ => _newDesign(),
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  key: ValueKey('help-designer'),
                  value: 'help',
                  child: ListTile(
                    leading: Icon(Icons.help_outline),
                    title: Text('مساعدة: شاشة الرسم'),
                  ),
                ),
                if (widget.orderTarget == null)
                  const PopupMenuItem(
                    value: 'orders',
                    child: ListTile(
                      leading: Icon(Icons.assignment_outlined),
                      title: Text('الطلبيات والزبائن'),
                    ),
                  ),
                const PopupMenuItem(
                  value: 'pdf',
                  child: ListTile(
                    leading: Icon(Icons.picture_as_pdf_outlined),
                    title: Text('ورقة تفصيل PDF'),
                  ),
                ),
                const PopupMenuItem(
                  value: 'templates',
                  child: ListTile(
                    leading: Icon(Icons.bookmarks_outlined),
                    title: Text('القوالب'),
                  ),
                ),
                if (widget.orderTarget == null)
                  const PopupMenuItem(
                    value: 'new',
                    child: ListTile(
                      leading: Icon(Icons.note_add_outlined),
                      title: Text('تصميم جديد'),
                    ),
                  ),
              ],
            )
          else
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 16),
              child: Tooltip(
                message: 'نظام تجريبي من مرجع غير معتمد',
                child: Chip(
                  avatar: const Icon(
                    Icons.science_outlined,
                    size: 18,
                    color: Palette.warning,
                  ),
                  label: Text(
                    sampleSystem.systemName,
                    textDirection: TextDirection.ltr,
                  ),
                  backgroundColor: Palette.warningSoft,
                  side: BorderSide.none,
                ),
              ),
            ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 1040;
          final drawing = _drawing(layout, compact: !wide);
          final results = _results(layout);
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 400,
                  child: SingleChildScrollView(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      20,
                      20,
                      0,
                      20,
                    ),
                    child: _controls(layout),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _pageTitle(context, layout),
                        const SizedBox(height: 16),
                        drawing,
                        const SizedBox(height: 20),
                        results,
                      ],
                    ),
                  ),
                ),
              ],
            );
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _pageTitle(context, layout),
                const SizedBox(height: 14),
                drawing,
                const SizedBox(height: 14),
                _controls(layout),
                const SizedBox(height: 16),
                results,
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _pageTitle(BuildContext context, ResolvedLayout layout) {
    final dirty = _isDirty(layout);
    final (String label, Color color, IconData icon) status =
        widget.storage == null
        ? ('الحفظ غير متاح في معاينة المتصفح', Palette.warning, Icons.cloud_off)
        : _savedId == null
        ? ('تصميم جديد غير محفوظ', Palette.muted, Icons.edit_outlined)
        : dirty
        ? ('تعديلات غير محفوظة', Palette.warning, Icons.circle)
        : ('محفوظ', Palette.primary, Icons.check_circle_outline);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _savedTitle ??
              (widget.orderTarget == null
                  ? 'مساحة التصميم'
                  : 'بند جديد · ${widget.orderTarget!.orderTitle}'),
          key: const ValueKey('design-title'),
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Icon(status.$3, size: 14, color: status.$2),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                status.$1,
                key: const ValueKey('save-status'),
                style: TextStyle(color: status.$2),
              ),
            ),
          ],
        ),
        _priceBar(layout),
      ],
    );
  }

  // ------------------------------------------------- item editor panels

  /// The item's estimated price from the saved pricing settings; null with
  /// a reason when it cannot be priced (never shown in worker mode).
  (Money?, String?) _estimate(ResolvedLayout layout) {
    final f = _pricing;
    if (f == null || !layout.isValid) return (null, null);
    try {
      final q = OrderQuoteInput(
        fields: f,
        items: [
          OrderQuoteItem(
            title: _savedTitle ?? 'بند',
            location: widget.orderTarget?.location ?? '',
            design: DesignSnapshot(
              design: layout.toDesign(sampleSystem),
              system: _activeSystem,
            ),
          ),
        ],
        extras: const [],
      ).calculate();
      return (q.total, null);
    } on PricingException catch (e) {
      return (null, e.messageAr);
    } on Object {
      return (null, 'أكمل إعدادات التسعير لرؤية السعر.');
    }
  }

  Widget _priceBar(ResolvedLayout layout) {
    if (widget.storage == null || _worker) return const SizedBox.shrink();
    final (price, why) = _estimate(layout);
    return Container(
      key: const ValueKey('item-price'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: price == null ? Palette.warningSoft : Palette.primary,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(
            Icons.sell_outlined,
            size: 18,
            color: price == null ? Palette.warning : Colors.white,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              price == null
                  ? (why ?? 'أكمل المقاسات لرؤية السعر.')
                  : 'السعر التقديري: ${moneyText(price)}',
              key: const ValueKey('item-price-text'),
              style: TextStyle(
                color: price == null ? Palette.warning : Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _colourPicker(
    String key,
    String label,
    ProfileColour value,
    ValueChanged<ProfileColour> onChanged,
  ) => DropdownButtonFormField<ProfileColour>(
    key: ValueKey(key),
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final c in ProfileColour.values)
        DropdownMenuItem(
          value: c,
          child: Row(
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: c.base,
                  border: Border.all(color: Palette.border),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(child: Text(c.label, overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
    ],
    onChanged: (v) {
      if (v == null) return;
      setState(() {
        onChanged(v);
        _coloursChosen = true;
      });
      _typed();
    },
  );

  Widget _systemPanel() {
    final ref = _activeSystem.reference;
    return _Panel(
      icon: Icons.palette_outlined,
      title: 'النظام واللون',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${ref.companyName} · ${ref.systemName} · الإصدار ${ref.version}',
                  key: const ValueKey('panel-system'),
                ),
              ),
              TextButton(
                key: const ValueKey('panel-change-system'),
                onPressed: _chooseSystem,
                child: const Text('تغيير'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _colourPicker(
            'colour-outside',
            'اللون من الخارج',
            _outside,
            (v) => _outside = v,
          ),
          const SizedBox(height: 8),
          _colourPicker(
            'colour-inside',
            'اللون من الداخل',
            _inside,
            (v) => _inside = v,
          ),
          const SizedBox(height: 4),
          const Text(
            'الرسم بلون الخارج. اللون يُحفظ مع التصميم، والإكسسوار الذي يتبع '
            'لون القطاع يأخذ لون الداخل.',
            style: TextStyle(color: Palette.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _glassPanel() => _Panel(
    icon: Icons.window_outlined,
    title: 'الزجاج',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('glass-spec'),
          controller: _glassSpec,
          maxLength: 200,
          decoration: const InputDecoration(
            labelText: 'نوع الزجاج',
            hintText: 'مثال: 4-16-4 شفاف',
            helperText: 'لكل ألواح هذا التصميم — اتركه فارغاً إن لم يُحدد',
          ),
          onChanged: (_) => _typed(),
        ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final g in const [
              '4-16-4 شفاف',
              '4-12-4 شفاف',
              'مزدوج عاكس',
              'مفرد 6 مم',
              'مقسّى',
            ])
              ActionChip(
                key: ValueKey('glass-chip-$g'),
                label: Text(g),
                onPressed: () {
                  _glassSpec.text = g;
                  _typed();
                },
              ),
          ],
        ),
      ],
    ),
  );

  /// Accessories and consumables from the version's material rules, for
  /// this design as drawn now (read only; rules live in the catalogue).
  Widget _accessoriesPanel(ResolvedLayout layout) {
    Widget panel(List<Widget> children) => _Panel(
      icon: Icons.handyman_outlined,
      title: 'الإكسسوار والمواد',
      child: Column(
        key: const ValueKey('panel-accessories'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
    Text note(String t) =>
        Text(t, style: const TextStyle(color: Palette.muted, fontSize: 13));
    final cat = _catalogue;
    if (widget.storage == null || cat == null) {
      return panel([note('الكتالوج متاح في نسخة الجهاز.')]);
    }
    final ref = _activeSystem.reference;
    final key = SystemVersionKey(ref.id, ref.version);
    if (cat.system(ref.id, ref.version) == null) {
      return panel([
        note('هذا النظام ليس في الكتالوج، فلا قواعد إكسسوار له بعد.'),
      ]);
    }
    if (!layout.isValid) return panel([note('أكمل المقاسات أولاً.')]);
    final MaterialsCalculation m;
    try {
      m = cat.materialsFor(
        key,
        calculateGridWindow(
          layout.toDesign(sampleSystem),
          _activeSystem,
          formulas: _activeFormulas,
        ),
        profileColour: _coloursChosen ? _inside.label : null,
      );
    } on Object {
      return panel([note('التصميم غير محسوب بهذا النظام بعد.')]);
    }
    if (m.accessories.isEmpty && m.consumables.isEmpty) {
      return panel([
        note('لا قواعد إكسسوار لهذا الإصدار. أضفها من «قواعد المواد».'),
        for (final u in m.unresolved.take(3)) note('• $u'),
      ]);
    }
    return panel([
      for (final a in m.accessories)
        Text(
          '• ${a.nameAr}${a.colour == null ? '' : ' (${a.colour})'}: '
          '${a.quantity} ${a.unitAr}',
        ),
      for (final c in m.consumables)
        Text(
          '• ${c.nameAr}: ${c.quantity.toDecimalString()} '
          '${c.usageUnit.labelAr}',
        ),
      for (final u in m.unresolved.take(3)) note('• $u'),
    ]);
  }

  /// Opens the catalogue; a chosen system becomes the active one.
  Future<void> _chooseSystem() async {
    final storage = widget.storage;
    if (storage == null) {
      _toast('الكتالوج المحلي متاح في نسخة الجهاز.');
      return;
    }
    final pristineNew = _savedId == null && !_isDirty(_resolve());
    if (!await _confirmDiscard() || !mounted) return;
    final selected = await Navigator.push<SystemDefinition>(
      context,
      MaterialPageRoute(
        builder: (_) => CataloguePage(
          repository: CatalogueRepository(storage.repository.db),
          importFolder: storage.importFolder,
        ),
      ),
    );
    if (!mounted) return;
    unawaited(_loadPanels());
    // Formulas may have been edited in the catalogue even when no
    // other system was chosen: always read them again.
    final formulas = await _formulasOf(selected ?? _activeSystem);
    if (!mounted) return;
    if (selected == null) {
      setState(() {
        _activeFormulas = formulas;
        if (_sameVersion(_preferredSystem, _activeSystem)) {
          _preferredFormulas = formulas;
        }
      });
      _scheduleDraft();
    }
    if (selected != null && mounted) {
      try {
        await storage.production.chooseSystem(selected);
        if (mounted) {
          setState(() {
            _preferredSystem = selected;
            _preferenceLoadFailed = false;
            _activeSystem = selected;
            _preferredFormulas = formulas;
            _activeFormulas = formulas;
            if (pristineNew) {
              _savedJson = _designJson(_resolve());
            }
          });
          _scheduleDraft();
        }
      } catch (_) {
        if (mounted) _toast('تعذّر حفظ اختيار النظام. أعد المحاولة.');
      }
    }
  }

  Widget _results(ResolvedLayout layout) {
    if (!layout.isValid) {
      return notice(
        key: const ValueKey('input-error'),
        title: 'أكمل المقاسات لعرض الحساب',
        message: layout.error!,
      );
    }
    return CalculationPanel(
      design: layout.toDesign(sampleSystem),
      system: _activeSystem,
      formulas: _activeFormulas,
    );
  }

  // ---------------------------------------------------------------- drawing

  Widget _drawing(ResolvedLayout layout, {required bool compact}) {
    final shown = layout.isValid ? layout : _lastValid;
    final total = layout.isValid
        ? layout.widthMm * layout.heightMm / 1000000
        : null;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                const Icon(
                  Icons.architecture,
                  color: Palette.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'المعاينة الأمامية',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  key: const ValueKey('undo-design'),
                  tooltip: 'تراجع Ctrl+Z',
                  onPressed: _undo.isEmpty ? null : () => _historyStep(false),
                  icon: const Icon(Icons.undo),
                ),
                IconButton(
                  key: const ValueKey('redo-design'),
                  tooltip: 'إعادة Ctrl+Y',
                  onPressed: _redo.isEmpty ? null : () => _historyStep(true),
                  icon: const Icon(Icons.redo),
                ),
                if (total != null && !compact)
                  Text(
                    '${total.toStringAsFixed(2)} م² × ${layout.quantity}',
                    key: const ValueKey('outer-area'),
                    style: const TextStyle(color: Palette.muted),
                  ),
              ],
            ),
          ),
          Container(
            height: compact ? 300 : 420,
            color: Palette.background,
            child: shown == null
                ? const Center(child: Text('أدخل مقاسات صالحة لعرض الرسم'))
                : LayoutBuilder(
                    builder: (context, box) {
                      final size = Size(box.maxWidth, box.maxHeight);
                      _canvas = size;
                      return Focus(
                        focusNode: _drawingFocus,
                        onKeyEvent: _drawingKey,
                        child: RawGestureDetector(
                          key: const ValueKey('window-drawing'),
                          gestures: {
                            TapGestureRecognizer:
                                GestureRecognizerFactoryWithHandlers<
                                  TapGestureRecognizer
                                >(
                                  TapGestureRecognizer.new,
                                  (t) => t.onTapUp = _tap,
                                ),
                            _HDrag:
                                GestureRecognizerFactoryWithHandlers<_HDrag>(
                                  () => _HDrag(
                                    (p) => _canDrag(p, vertical: true),
                                  ),
                                  (t) => t
                                    ..dragStartBehavior = DragStartBehavior.down
                                    ..onStart = _dragStart
                                    ..onUpdate = _dragUpdate
                                    ..onEnd = _dragEnd
                                    ..onCancel = _dragEnd,
                                ),
                            _VDrag:
                                GestureRecognizerFactoryWithHandlers<_VDrag>(
                                  () => _VDrag(
                                    (p) => _canDrag(p, vertical: false),
                                  ),
                                  (t) => t
                                    ..dragStartBehavior = DragStartBehavior.down
                                    ..onStart = _dragStart
                                    ..onUpdate = _dragUpdate
                                    ..onEnd = _dragEnd
                                    ..onCancel = _dragEnd,
                                ),
                          },
                          child: Semantics(
                            label:
                                'شباك بعرض ${shown.widthMm} وارتفاع ${shown.heightMm} مليمتر، ${shown.columnWidths.length} عمود',
                            child: CustomPaint(
                              size: size,
                              painter: WindowPainter(
                                shown,
                                palette: ScenePalette.profile(
                                  _outside.base,
                                  grain: _outside.grain,
                                ),
                                selected: _selected,
                                flagsOf: _flags,
                                active: switch (_drag?.boundary ??
                                    _selectedBoundary) {
                                  final b? => (b.vertical, b.column, b.index),
                                  null => null,
                                },
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: Row(
              children: [
                const Icon(
                  Icons.touch_app_outlined,
                  size: 16,
                  color: Palette.muted,
                ),
                const SizedBox(width: 6),
                const Expanded(
                  child: Text(
                    'اسحب القاطع أو حدده ثم حرّكه بالأسهم (10 مم) · Ctrl+Z للتراجع وCtrl+Y للإعادة · اضغط على المقاس لكتابته',
                    style: TextStyle(color: Palette.muted, fontSize: 13),
                  ),
                ),
                if (!layout.isValid)
                  const Text(
                    'آخر رسم صالح',
                    style: TextStyle(color: Palette.warning, fontSize: 13),
                  ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                _Legend(filled: true, label: 'مقاس مُدخل'),
                _Legend(filled: false, label: 'مقاس محسوب'),
                _Legend(filled: false, locked: true, label: 'مقفل'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- controls

  Widget _controls(ResolvedLayout layout) => FocusTraversalGroup(
    policy: OrderedTraversalPolicy(),
    child: _controlsContent(layout),
  );

  Widget _controlsContent(ResolvedLayout layout) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Panel(
        icon: Icons.straighten,
        title: 'المقاس الخارجي',
        trailing: SegmentedButton<LengthUnit>(
          key: const ValueKey('unit'),
          showSelectedIcon: false,
          style: const ButtonStyle(
            visualDensity: VisualDensity.compact,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          segments: [
            for (final u in LengthUnit.values)
              ButtonSegment(value: u, label: Text(u.label)),
          ],
          selected: {lengthUnit.value},
          onSelectionChanged: (v) => _setUnit(v.single),
        ),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _numberField(_width, 'العرض', 'width', maxDimensionMm),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _numberField(
                    _height,
                    'الارتفاع',
                    'height',
                    maxDimensionMm,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _numberField(
              _quantity,
              'العدد',
              'quantity',
              maxQuantity,
              suffix: 'شباك',
              isLength: false,
            ),
            const SizedBox(height: 6),
            const Text(
              'يقبل الأرقام العربية والكسور (٩٨٫٥) والجمع (1200+35).',
              style: TextStyle(color: Palette.muted, fontSize: 12),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      _systemPanel(),
      const SizedBox(height: 14),
      _glassPanel(),
      const SizedBox(height: 14),
      _Panel(
        icon: Icons.dashboard_outlined,
        title: 'التقسيم',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in layoutPresets)
                  ActionChip(
                    label: Text(p.label),
                    onPressed: () => _applyPreset(p),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            const Text(
              'شبكة سريعة',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: Palette.muted,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _quickField(_quickColumns, 'الأعمدة', 'quick-columns'),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _quickField(_quickRows, 'الصفوف', 'quick-rows'),
                ),
                const SizedBox(width: 10),
                FilledButton(
                  key: const ValueKey('quick-grid'),
                  onPressed: _applyQuickGrid,
                  child: const Text('تقسيم'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('mirror'),
                    onPressed: _mirror,
                    icon: const Icon(Icons.swap_horiz, size: 18),
                    label: const Text('عكس يمين/يسار'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('save-template'),
                    onPressed: _saveTemplate,
                    icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                    label: const Text('احفظ كقالب'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            for (final (i, c) in _columns.indexed) ...[
              _columnRow(i, c, layout),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _columns.length < maxColumns ? _addColumn : null,
                    icon: const Icon(Icons.view_column_outlined, size: 18),
                    label: const Text('إضافة عمود'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _columns.length > 1
                        ? () => _edit(_distributeColumns)
                        : null,
                    icon: const Icon(Icons.align_horizontal_center, size: 18),
                    label: const Text('توزيع متساوٍ'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      _cellEditor(layout),
      const SizedBox(height: 14),
      _accessoriesPanel(layout),
      const SizedBox(height: 10),
      TextButton.icon(
        onPressed: _reset,
        icon: const Icon(Icons.restart_alt, size: 18),
        label: const Text('إعادة الضبط'),
      ),
    ],
  );

  /// Small whole-number field for the quick grid (C4).
  Widget _quickField(
    TextEditingController controller,
    String label,
    String id,
  ) => TextField(
    key: ValueKey(id),
    controller: controller,
    keyboardType: TextInputType.number,
    textDirection: TextDirection.ltr,
    textAlign: TextAlign.center,
    inputFormatters: [
      quantityInputFormatter,
      LengthLimitingTextInputFormatter(2),
    ],
    decoration: InputDecoration(
      labelText: label,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
    ),
  );

  Widget _columnRow(int i, EditableColumn c, ResolvedLayout layout) {
    final isLast = i == _columns.length - 1;
    final selected = _selected.$1 == i;
    return Row(
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() => _selected = (i, 0)),
          child: Container(
            width: 74,
            padding: const EdgeInsets.symmetric(vertical: 10),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? Palette.primarySoft : null,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'عمود ${i + 1}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: selected ? Palette.primary : Palette.ink,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: isLast
              ? _autoValue(
                  'العرض',
                  layout.isValid ? layout.columnWidths[i] : null,
                  ValueKey('col-width-$i'),
                )
              : _numberField(
                  c.width,
                  'العرض',
                  'col-width-$i-$_revision',
                  maxDimensionMm,
                  span: c,
                ),
        ),
        SizedBox(
          width: 40,
          child: isLast ? null : _lockButton(c, key: ValueKey('col-lock-$i')),
        ),
        SizedBox(
          width: 40,
          child: _columns.length > 1
              ? IconButton(
                  tooltip: 'حذف العمود',
                  onPressed: () => _removeColumn(i),
                  icon: const Icon(Icons.close, size: 18, color: Palette.muted),
                )
              : null,
        ),
      ],
    );
  }

  Widget _cellEditor(ResolvedLayout layout) {
    final (c, r) = _selected;
    final column = _columns[c];
    final row = column.rows[r];
    final isLastRow = r == column.rows.length - 1;
    return _Panel(
      icon: Icons.crop_free,
      title: 'الخانة المحددة',
      trailing: Text(
        'عمود ${c + 1} · خانة ${r + 1} من ${column.rows.length}',
        key: const ValueKey('selected-cell'),
        style: const TextStyle(color: Palette.muted, fontSize: 13),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'نوع الفتح',
            style: TextStyle(color: Palette.muted, fontSize: 13),
          ),
          const SizedBox(height: 6),
          SegmentedButton<OpeningMode>(
            key: const ValueKey('opening'),
            showSelectedIcon: false,
            segments: [
              for (final m in [
                OpeningMode.fixed,
                OpeningMode.hingedRight,
                OpeningMode.hingedLeft,
                OpeningMode.tilt,
              ])
                ButtonSegment(
                  value: m,
                  label: Text(openingShortLabel(m)),
                  tooltip: openingLabel(m),
                ),
            ],
            selected: {row.opening},
            onSelectionChanged: (s) => _edit(() => row.opening = s.single),
          ),
          const SizedBox(height: 12),
          _cellInfo(layout, c, r),
          const SizedBox(height: 14),
          if (column.rows.length > 1)
            isLastRow
                ? _autoValue(
                    'ارتفاع الخانة',
                    layout.isValid ? layout.rowHeights[c][r] : null,
                    const ValueKey('row-height'),
                  )
                : Row(
                    children: [
                      Expanded(
                        child: _numberField(
                          row.height,
                          'ارتفاع الخانة',
                          'row-height-$c-$r-$_revision',
                          maxDimensionMm,
                          span: row,
                        ),
                      ),
                      const SizedBox(width: 4),
                      _lockButton(row),
                    ],
                  ),
          if (column.rows.length > 1) const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: column.rows.length < maxRowsPerColumn
                      ? _splitSelected
                      : null,
                  icon: const Icon(Icons.horizontal_split_outlined, size: 18),
                  label: const Text('تقسيم أفقي'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: column.rows.length > 1 ? _removeSelectedRow : null,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('حذف الخانة'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _lockButton(EditableSpan span, {Key? key}) => IconButton(
    key: key,
    tooltip: span.locked ? 'فتح القفل' : 'قفل المقاس',
    isSelected: span.locked,
    onPressed: () => setState(() => span.locked = !span.locked),
    icon: const Icon(Icons.lock_open, size: 18, color: Palette.muted),
    selectedIcon: const Icon(Icons.lock, size: 18, color: Palette.primary),
  );

  /// Real sash/glass sizes for the selected cell from the engine.
  Widget _cellInfo(ResolvedLayout layout, int c, int r) {
    if (!layout.isValid) return const SizedBox.shrink();
    GridCellResult? cell;
    String? problem;
    try {
      final calc = calculateGridWindow(
        layout.toDesign(sampleSystem),
        _activeSystem,
        formulas: _activeFormulas,
      );
      cell = calc.cells.firstWhere((x) => x.column == c && x.row == r);
    } on FormulaRejection catch (e) {
      problem = e.messageAr;
    } on EngineRejection {
      problem = 'لا يمكن حساب هذا التصميم بهذا النظام.';
    }
    Widget line(String label, String value, {Key? key}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: Palette.muted)),
          ),
          Text(
            value,
            key: key,
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Palette.background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          line(
            'مقاس الخانة (للمحور)',
            '${layout.columnWidths[c]} × ${layout.rowHeights[c][r]}',
          ),
          if (cell?.sashWidthMm case final sw?)
            line(
              'الضلفة بعد التجميع',
              '$sw × ${cell!.sashHeightMm}',
              key: const ValueKey('cell-sash'),
            ),
          if (cell != null)
            line(
              'لوح الزجاج',
              '${cell.glassWidthMm} × ${cell.glassHeightMm}',
              key: const ValueKey('cell-glass'),
            ),
          if (problem != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                problem,
                style: const TextStyle(color: Palette.danger, fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }

  Widget _autoValue(String label, int? value, Key key) => InputDecorator(
    decoration: InputDecoration(
      labelText: '$label (تلقائي)',
      suffixText: unitLabel(),
      fillColor: Palette.primarySoft,
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    ),
    child: Text(
      value == null ? '—' : formatLength(value),
      key: key,
      textAlign: TextAlign.right,
      textDirection: TextDirection.ltr,
      style: const TextStyle(fontWeight: FontWeight.w700),
    ),
  );

  Widget _numberField(
    TextEditingController controller,
    String label,
    String id,
    int max, {
    String? suffix,
    EditableSpan? span,
    bool isLength = true,
  }) => FocusTraversalOrder(
    order: NumericFocusOrder(switch (id) {
      'width' => 1,
      'height' => 2,
      'quantity' => 3,
      _ => 10,
    }),
    child: TextFormField(
      key: ValueKey(id),
      textInputAction: TextInputAction.next,
      onFieldSubmitted: (_) => FocusScope.of(context).nextFocus(),
      controller: controller,
      onChanged: (_) => _typed(span),
      keyboardType: isLength
          ? const TextInputType.numberWithOptions(decimal: true, signed: true)
          : TextInputType.number,
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.right,
      inputFormatters: [
        isLength ? lengthInputFormatter : quantityInputFormatter,
        LengthLimitingTextInputFormatter(isLength ? 16 : 5),
      ],
      autovalidateMode: AutovalidateMode.onUserInteraction,
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix ?? unitLabel(),
      ),
      validator: (value) => isLength
          ? (parseLength(value ?? '') == null
                ? 'مقاس غير صالح (حتى ${formatLength(maxDimensionMm)} ${unitLabel()})'
                : null)
          : (parsePositive(value ?? '', max) == null ? 'من 1 إلى $max' : null),
    ),
  );
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.icon,
    required this.title,
    required this.child,
    this.trailing,
  });
  final IconData icon;
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: Palette.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    ),
  );
}

class _Drag {
  _Drag(this.boundary, this.start, this.startA, this.pair, this.scale);
  final Boundary boundary;
  final double start;
  final int startA;
  final int pair;
  final double scale;
}

/// Horizontal drag that only joins the gesture arena on a mullion, so the
/// page still scrolls everywhere else.
class _HDrag extends HorizontalDragGestureRecognizer {
  _HDrag(this.accepts);
  final bool Function(Offset) accepts;
  @override
  bool isPointerAllowed(PointerEvent event) =>
      super.isPointerAllowed(event) && accepts(event.localPosition);

  /// Two-finger touchpad pans scroll the page; bars are dragged by pressing.
  @override
  bool isPointerPanZoomAllowed(PointerPanZoomStartEvent event) => false;
}

/// Vertical drag that only joins the gesture arena on a transom.
class _VDrag extends VerticalDragGestureRecognizer {
  _VDrag(this.accepts);
  final bool Function(Offset) accepts;
  @override
  bool isPointerAllowed(PointerEvent event) =>
      super.isPointerAllowed(event) && accepts(event.localPosition);

  /// Two-finger touchpad pans scroll the page; bars are dragged by pressing.
  @override
  bool isPointerPanZoomAllowed(PointerPanZoomStartEvent event) => false;
}

class _Legend extends StatelessWidget {
  const _Legend({
    required this.filled,
    required this.label,
    this.locked = false,
  });
  final bool filled;
  final bool locked;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 26,
        height: 16,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: filled ? Palette.primary : Colors.white,
          borderRadius: BorderRadius.circular(5),
          border: filled ? null : Border.all(color: const Color(0xffb9c3c2)),
        ),
        child: locked
            ? const Icon(Icons.lock, size: 11, color: Palette.muted)
            : null,
      ),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(color: Palette.muted, fontSize: 13)),
    ],
  );
}

/// Dialog for typing one dimension, with an optional lock switch.
class _DimensionDialog extends StatefulWidget {
  const _DimensionDialog({
    required this.title,
    required this.value,
    required this.isAuto,
    required this.canLock,
    required this.locked,
  });
  final String title;
  final int value;
  final bool isAuto;
  final bool canLock;
  final bool locked;

  @override
  State<_DimensionDialog> createState() => _DimensionDialogState();
}

class _DimensionDialogState extends State<_DimensionDialog> {
  late final _initial = formatLength(widget.value);
  late final _controller = TextEditingController(text: _initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: _initial.length);
  late bool _locked = widget.locked;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final v = parseLength(_controller.text);
    if (v != null) Navigator.pop(context, (v, _locked));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('dimension-input'),
          controller: _controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(
            decimal: true,
            signed: true,
          ),
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.right,
          inputFormatters: [
            lengthInputFormatter,
            LengthLimitingTextInputFormatter(16),
          ],
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          decoration: InputDecoration(suffixText: unitLabel()),
          onSubmitted: (_) => _submit(),
        ),
        if (widget.isAuto) ...[
          const SizedBox(height: 10),
          const Text(
            'هذا الجزء تلقائي: الفرق يُؤخذ من الجزء المجاور غير المقفل.',
            style: TextStyle(color: Palette.muted, fontSize: 13),
          ),
        ],
        if (widget.canLock) ...[
          const SizedBox(height: 8),
          SwitchListTile(
            key: const ValueKey('dimension-lock'),
            contentPadding: EdgeInsets.zero,
            value: _locked,
            onChanged: (v) => setState(() => _locked = v),
            title: const Text('قفل المقاس'),
            subtitle: const Text(
              'لا يتغيّر عند التوزيع أو سحب القواطع',
              style: TextStyle(fontSize: 13),
            ),
            secondary: Icon(_locked ? Icons.lock : Icons.lock_open),
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(onPressed: _submit, child: const Text('حفظ')),
    ],
  );
}
