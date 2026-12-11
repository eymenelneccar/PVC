import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:image_picker/image_picker.dart';
import 'package:printing/printing.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../appointments/appointment_page.dart';
import '../../data/appointments.dart' show AppointmentKind;
import '../../data/catalogue_repository.dart';
import '../../data/database.dart';
import '../../data/finance_repository.dart';
import '../../data/measurement_repository.dart';
import '../../data/order_repository.dart';
import '../../data/pricing_models.dart' show currencyAr, moneyText;
import '../finance/amount_field.dart';
import '../../data/storage.dart';
import '../../documents/cut_sheet_pdf.dart' show PdfFonts;
import '../../documents/measurement_pdf.dart';
import '../designer/design_state.dart';
import '../finance/finance_pages.dart' show workshopHeader;
import '../finance/finance_widgets.dart' show DateField, dayInput, dayText;
import '../orders/order_page.dart';
import '../production/workshop_settings_page.dart' show askInstallationGap;
import '../help/help_widgets.dart';
import '../help/help_texts.dart';
import '../owner/worker_gate.dart';

/// Picks one photo file for a measurement line. Replaceable in tests.
typedef PickPhoto = Future<File?> Function(BuildContext context);

/// Shares a PDF (system share sheet; Windows opens it). Replaceable in tests.
typedef SharePdf = Future<void> Function(Uint8List pdf, String fileName);

Future<void> sharePdfWithSystem(Uint8List pdf, String fileName) =>
    Printing.sharePdf(bytes: pdf, filename: fileName);

/// Opens the camera or the gallery and returns the chosen image's path
/// (`null` when the owner cancels). Replaceable in tests.
typedef PickImage = Future<String?> Function(ImageSource source);

/// `image_picker`, resized so a photo stays well under the 2 MB limit.
Future<String?> pickImageWithPlugin(ImageSource source) async {
  final x = await ImagePicker().pickImage(
    source: source,
    maxWidth: 2000,
    maxHeight: 2000,
    imageQuality: 80,
  );
  return x?.path;
}

/// The camera exists on Android/iOS; Windows and other desktops only pick
/// a file.
bool cameraSupported() => ImagePicker().supportsImageSource(ImageSource.camera);

/// Builds the photo picker for a measurement line: «التقاط صورة» or «من
/// المعرض» where there is a camera, a file dialog straight away on a
/// desktop. Refusals and plugin errors become a [FormatException] with an
/// Arabic reason, shown under the line.
PickPhoto photoPicker({
  PickImage pick = pickImageWithPlugin,
  bool Function() camera = cameraSupported,
}) => (context) async {
  var source = ImageSource.gallery;
  if (camera()) {
    final chosen = await showDialog<ImageSource>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('إرفاق صورة'),
        children: [
          SimpleDialogOption(
            key: const ValueKey('photo-camera'),
            onPressed: () => Navigator.pop(context, ImageSource.camera),
            child: const ListTile(
              leading: Icon(Icons.photo_camera_outlined),
              title: Text('التقاط صورة بالكاميرا'),
            ),
          ),
          SimpleDialogOption(
            key: const ValueKey('photo-gallery'),
            onPressed: () => Navigator.pop(context, ImageSource.gallery),
            child: const ListTile(
              leading: Icon(Icons.photo_library_outlined),
              title: Text('اختيار من المعرض'),
            ),
          ),
        ],
      ),
    );
    if (chosen == null) return null;
    source = chosen;
  }
  try {
    final path = await pick(source);
    return path == null ? null : File(path);
  } on PlatformException catch (e) {
    throw FormatException(switch (e.code) {
      'camera_access_denied' =>
        'لم يُسمح للتطبيق باستعمال الكاميرا. اسمح بها من إعدادات الجهاز.',
      'photo_access_denied' =>
        'لم يُسمح للتطبيق بفتح الصور. اسمح بها من إعدادات الجهاز.',
      _ => 'تعذّر فتح الكاميرا أو الصور (${e.message ?? e.code}).',
    });
  }
};

/// The default picker of the measurement screens.
Future<File?> pickMeasurementPhoto(BuildContext context) =>
    photoPicker()(context);

String _size(int w, int h, LengthUnit unit) =>
    '${formatLength(w, unit)} × ${formatLength(h, unit)} ${unit.label}';

/// One line's sizes as shown everywhere: what was measured and, for a wall
/// opening, the frame size after the installation gap.
String lineSizes(MeasurementLine l, LengthUnit unit) =>
    l.measured == MeasuredAs.opening
    ? 'فتحة الجدار ${_size(l.widthMm, l.heightMm, unit)} · الإطار ${_size(l.frameWidthMm, l.frameHeightMm, unit)} (فراغ ${l.gapMm} مم من كل جهة)'
    : 'الإطار ${_size(l.widthMm, l.heightMm, unit)}';

// --------------------------------------------------------------------- list

class MeasurementsPage extends StatefulWidget {
  const MeasurementsPage({
    required this.storage,
    this.pickPhoto = pickMeasurementPhoto,
    this.share = sharePdfWithSystem,
    super.key,
  });
  final AppStorage storage;
  final PickPhoto pickPhoto;
  final SharePdf share;
  @override
  State<MeasurementsPage> createState() => _MeasurementsPageState();
}

class _MeasurementsPageState extends State<MeasurementsPage> {
  List<MeasurementSheet>? sheets;
  Map<int, String> names = {};

  AppDatabase get db => widget.storage.repository.db;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final list = await widget.storage.backups.measurements.sheets();
    final customers = await OrderRepository(db).customers();
    if (mounted) {
      setState(() {
        sheets = list;
        names = {for (final c in customers) c.id: c.name};
      });
    }
  }

  Future<void> open([int? id]) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => MeasurementSheetPage(
          storage: widget.storage,
          sheetId: id,
          pickPhoto: widget.pickPhoto,
          share: widget.share,
        ),
      ),
    );
    await load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('أوراق القياس')),
    floatingActionButton: FloatingActionButton.extended(
      key: const ValueKey('new-measurement'),
      onPressed: open,
      icon: const Icon(Icons.straighten),
      label: const Text('ورقة قياس جديدة'),
    ),
    body: sheets == null
        ? const Center(child: CircularProgressIndicator())
        : sheets!.isEmpty
        ? const EmptyState(
            'measurements-empty',
            'لا توجد أوراق قياس بعد — اضغط «ورقة قياس جديدة» عند زيارة الزبون.',
          )
        : ListView(
            padding: const EdgeInsets.only(bottom: 96),
            children: [
              for (final s in sheets!)
                ListTile(
                  key: ValueKey('sheet-${s.id}'),
                  leading: Icon(
                    s.isFinal ? Icons.verified_outlined : Icons.edit_note,
                  ),
                  title: Text(
                    '${names[s.customerId] ?? ''} · ${s.address.isEmpty ? 'بدون عنوان' : s.address}',
                  ),
                  subtitle: Text(
                    '${dayText(s.date)} · ${s.statusLabel} · النسخة ${s.version} · ${s.lines.length} بند',
                  ),
                  onTap: () => open(s.id),
                ),
            ],
          ),
  );
}

// -------------------------------------------------------------------- sheet

class MeasurementSheetPage extends StatefulWidget {
  const MeasurementSheetPage({
    required this.storage,
    this.sheetId,
    this.pickPhoto = pickMeasurementPhoto,
    this.share = sharePdfWithSystem,
    super.key,
  });
  final AppStorage storage;
  final int? sheetId;
  final PickPhoto pickPhoto;
  final SharePdf share;
  @override
  State<MeasurementSheetPage> createState() => _MeasurementSheetPageState();
}

class _MeasurementSheetPageState extends State<MeasurementSheetPage> {
  int? id;
  MeasurementSheet? sheet;
  int? newerId;
  bool loading = true;
  List<Customer> customers = [];
  List<OrderSummary> orders = [];
  int? customerId;
  int? orderId;
  LengthUnit unit = LengthUnit.mm;
  final address = TextEditingController();
  final date = TextEditingController(text: dayText(DateTime.now()));
  final measuredBy = TextEditingController();
  final depositAmount = TextEditingController();
  Currency depositCurrency = Currency.syp;
  String depositMethod = 'cash';
  List<MeasurementLine> lines = [];
  String? error;
  String? notice;

  AppDatabase get db => widget.storage.repository.db;
  MeasurementRepository get repo => widget.storage.backups.measurements;
  bool get readOnly => sheet?.isFinal ?? false;

  @override
  void initState() {
    super.initState();
    id = widget.sheetId;
    load();
  }

  @override
  void dispose() {
    for (final c in [address, date, measuredBy, depositAmount]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    final u = await measurementUnit(db);
    final list = await OrderRepository(db).customers();
    final s = id == null ? null : await repo.sheet(id!);
    final newer = id == null ? null : await repo.nextVersionOf(id!);
    if (!mounted) return;
    setState(() {
      unit = u;
      customers = list;
      sheet = s;
      newerId = newer;
      if (s != null) {
        customerId = s.customerId;
        orderId = s.orderId;
        address.text = s.address;
        date.text = dayText(s.date);
        measuredBy.text = s.measuredBy;
        lines = [...s.lines];
        final d = s.deposit;
        if (d != null) {
          depositCurrency = d.amount.currency;
          depositMethod = d.method;
          depositAmount.text = moneyPlain(d.amount);
        } else {
          depositAmount.clear();
        }
      }
      loading = false;
    });
    await loadOrders();
  }

  Future<void> loadOrders() async {
    final c = customerId;
    final list = c == null
        ? <OrderSummary>[]
        : await OrderRepository(db).orders(customerId: c);
    if (mounted) setState(() => orders = list);
  }

  static String moneyPlain(Money m) {
    final places = currencyPlaces(m.currency);
    if (places == 0) return '${m.minor}';
    final whole = m.minor ~/ 100;
    final rest = (m.minor % 100).toString().padLeft(2, '0');
    return '$whole.$rest';
  }

  MeasurementDeposit? depositFromFields() {
    final text = depositAmount.text.trim();
    if (text.isEmpty) return null;
    return MeasurementDeposit(
      moneyInput(text, depositCurrency, 'العربون'),
      depositMethod,
    );
  }

  Future<bool> save() async {
    setState(() {
      error = null;
      notice = null;
    });
    try {
      final c = customerId;
      if (c == null) throw const FormatException('اختر الزبون.');
      final day = dayInput(date.text, 'تاريخ القياس');
      final deposit = depositFromFields();
      if (id == null) {
        id = await repo.create(
          customerId: c,
          orderId: orderId,
          address: address.text,
          date: day,
          measuredBy: measuredBy.text,
          lines: lines,
          deposit: deposit,
        );
      } else {
        await repo.update(
          id!,
          customerId: c,
          orderId: orderId,
          address: address.text,
          date: day,
          measuredBy: measuredBy.text,
          lines: lines,
          deposit: deposit,
        );
      }
      await load();
      if (mounted) setState(() => notice = 'حُفظت الورقة.');
      return true;
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
      return false;
    }
  }

  Future<void> newCustomer() async {
    final name = TextEditingController();
    final phone = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('زبون جديد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const ValueKey('measure-customer-name'),
              controller: name,
              decoration: const InputDecoration(labelText: 'اسم الزبون'),
            ),
            TextField(
              key: const ValueKey('measure-customer-phone'),
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'الهاتف (اختياري)'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const ValueKey('save-measure-customer'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final c = await OrderRepository(
        db,
      ).createCustomer(name: name.text, phone: phone.text);
      final list = await OrderRepository(db).customers();
      setState(() {
        customers = list;
        customerId = c;
        orderId = null;
        error = null;
      });
      await loadOrders();
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  Future<void> editLine([int? index]) async {
    final line = await showDialog<MeasurementLine>(
      context: context,
      builder: (_) => MeasurementLineDialog(
        storage: widget.storage,
        unit: unit,
        initial: index == null ? null : lines[index],
        pickPhoto: widget.pickPhoto,
      ),
    );
    if (line == null || !mounted) return;
    setState(() {
      if (index == null) {
        lines.add(line);
      } else {
        lines[index] = line.withDesign(lines[index].designId);
      }
    });
  }

  Future<void> finalize() async {
    if (!await save() || !mounted) return;
    final by = TextEditingController(text: measuredBy.text);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('اعتماد الورقة نهائية'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'الورقة النهائية لا تُعدَّل؛ أي تغيير بعدها يصنع نسخة جديدة.',
            ),
            TextField(
              key: const ValueKey('finalize-by'),
              controller: by,
              decoration: const InputDecoration(labelText: 'اسم من يعتمدها'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            key: const ValueKey('confirm-finalize'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('اعتماد'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await repo.finalize(id!, by: by.text);
      await load();
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  Future<void> newVersion() async {
    try {
      final next = await repo.newVersion(id!);
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) => MeasurementSheetPage(
            storage: widget.storage,
            sheetId: next,
            pickPhoto: widget.pickPhoto,
            share: widget.share,
          ),
        ),
      );
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  Future<void> pdf() async {
    final s = sheet;
    if (s == null) {
      if (!await save() || !mounted) return;
      return pdf();
    }
    final customer = await OrderRepository(db).customer(s.customerId);
    final bytes = await buildMeasurementPdf(
      s,
      customer,
      await workshopHeader(db),
      await PdfFonts.load(),
      unit,
    );
    await widget.share(bytes, 'measurement-${s.id}-v${s.version}.pdf');
  }

  Future<void> convert() async {
    final s = sheet!;
    final preferred =
        await widget.storage.production.preferredSystem() ??
        experimentalAtlantik750;
    final catalogue = await CatalogueRepository(db).load();
    final systems = <String, SystemDefinition>{
      '${preferred.reference.id}@${preferred.reference.version}': preferred,
    };
    for (final c in catalogue.systems) {
      final latest = catalogue.latestVersion(c.definition.reference.id);
      if (latest != null) {
        final r = latest.definition.reference;
        systems.putIfAbsent('${r.id}@${r.version}', () => latest.definition);
      }
    }
    if (!mounted) return;
    final title = TextEditingController(
      text: s.address.isEmpty ? '' : 'قياس ${s.address}',
    );
    var system = systems.keys.first;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('تحويل لطلبية'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'يُصنع تصميم محفوظ لكل بند من القالب المطابق لنوعه وبمقاس '
                'الإطار، في النظام المختار هنا مرة واحدة.',
              ),
              DropdownButtonFormField<String>(
                key: const ValueKey('convert-system'),
                isExpanded: true,
                initialValue: system,
                decoration: const InputDecoration(labelText: 'النظام'),
                items: [
                  for (final MapEntry(:key, :value) in systems.entries)
                    DropdownMenuItem(
                      value: key,
                      child: Text(
                        '${value.reference.companyName} · ${value.reference.systemName} · ${value.reference.version}',
                      ),
                    ),
                ],
                onChanged: (v) => refresh(() => system = v ?? system),
              ),
              if (s.orderId == null)
                TextField(
                  key: const ValueKey('convert-title'),
                  controller: title,
                  decoration: const InputDecoration(labelText: 'اسم الطلبية'),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              key: const ValueKey('confirm-convert'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('تحويل'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    MeasurementConversion result;
    try {
      result = await repo.convert(
        s.id,
        system: systems[system]!,
        orderTitle: title.text,
      );
    } on FormatException catch (e) {
      setState(() => error = e.message);
      return;
    }
    await load();
    if (!mounted) return;
    final open = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('نتيجة التحويل'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('أُضيف إلى الطلبية ${result.created} بنداً.'),
              if (result.alreadyConverted > 0)
                Text('بنود محوّلة سابقاً: ${result.alreadyConverted}.'),
              if (result.skipped.isNotEmpty) ...[
                const SizedBox(height: 8),
                const Text(
                  'بنود لم تُصمَّم:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                for (final (n, location, reason) in result.skipped)
                  Text(
                    '• البند $n${location.isEmpty ? '' : ' ($location)'}: $reason',
                    key: ValueKey('skipped-$n'),
                  ),
              ],
              if (result.depositReceiptId != null)
                const Text('سُجّل العربون سند قبض للطلبية.'),
              if (result.depositProblem != null)
                Text(
                  result.depositProblem!,
                  key: const ValueKey('deposit-problem'),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
          FilledButton(
            key: const ValueKey('open-converted-order'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('فتح الطلبية'),
          ),
        ],
      ),
    );
    if (open == true && mounted) {
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) =>
              OrderPage(storage: widget.storage, orderId: result.orderId),
        ),
      );
      await load();
    }
  }

  Future<void> recordDeposit() async {
    final (receipt, problem) = await repo.recordDeposit(id!);
    await load();
    if (mounted) {
      setState(
        () => receipt != null
            ? notice = 'سُجّل العربون سند قبض للطلبية.'
            : error = problem,
      );
    }
  }

  Widget unitToggle() => SegmentedButton<LengthUnit>(
    key: const ValueKey('measure-unit'),
    segments: [
      for (final u in LengthUnit.values)
        ButtonSegment(value: u, label: Text(u.label)),
    ],
    selected: {unit},
    onSelectionChanged: (v) async {
      setState(() => unit = v.first);
      await rememberMeasurementUnit(db, v.first);
    },
  );

  @override
  Widget build(BuildContext context) => WorkerModeBuilder(
    db: db,
    builder: (context, mode) => _page(context, worker: mode != false),
  );

  /// [worker]: no deposit (money), no conversion to an order (AGENT-016
  /// part 4); measuring, saving and the PDF (which has no money) stay.
  Widget _page(BuildContext context, {required bool worker}) {
    final s = sheet;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          s == null
              ? 'ورقة قياس جديدة'
              : 'ورقة قياس ${s.id} · ${s.statusLabel}',
        ),
        actions: const [HelpButton(HelpTopic.measurement)],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (s != null)
                  Text(
                    s.isFinal
                        ? 'نهائية · النسخة ${s.version} · اعتمدها ${s.finalizedBy} في ${dayText(s.finalizedAt!)}'
                        : 'أولية · النسخة ${s.version}',
                    key: const ValueKey('sheet-status'),
                  ),
                if (newerId != null)
                  ListTile(
                    key: const ValueKey('newer-version'),
                    leading: const Icon(Icons.info_outline),
                    title: const Text('لهذه الورقة نسخة أحدث'),
                    onTap: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => MeasurementSheetPage(
                          storage: widget.storage,
                          sheetId: newerId,
                          pickPhoto: widget.pickPhoto,
                          share: widget.share,
                        ),
                      ),
                    ),
                  ),
                if (readOnly) ...[
                  Text(
                    'الزبون: ${customers.where((c) => c.id == customerId).firstOrNull?.name ?? ''}',
                  ),
                  if (s!.address.isNotEmpty) Text('العنوان: ${s.address}'),
                  Text('تاريخ القياس: ${dayText(s.date)}'),
                  if (s.measuredBy.isNotEmpty) Text('قاس: ${s.measuredBy}'),
                  if (s.deposit != null && !worker)
                    Text(
                      s.depositReceiptId != null
                          ? 'العربون: ${moneyText(s.deposit!.amount)} (مسجّل سند قبض)'
                          : 'العربون: ${moneyText(s.deposit!.amount)} (يُسجَّل عند التحويل)',
                    ),
                ] else ...[
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          key: const ValueKey('measure-customer'),
                          isExpanded: true,
                          initialValue: customerId,
                          decoration: const InputDecoration(
                            labelText: 'الزبون',
                          ),
                          items: [
                            for (final c in customers)
                              DropdownMenuItem(
                                value: c.id,
                                child: Text(
                                  c.phone.isEmpty
                                      ? c.name
                                      : '${c.name} · ${c.phone}',
                                ),
                              ),
                          ],
                          onChanged: s?.orderId != null
                              ? null
                              : (v) {
                                  setState(() {
                                    customerId = v;
                                    orderId = null;
                                  });
                                  loadOrders();
                                },
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('measure-new-customer'),
                        tooltip: 'زبون جديد',
                        onPressed: s?.orderId != null ? null : newCustomer,
                        icon: const Icon(Icons.person_add_alt),
                      ),
                    ],
                  ),
                  if (orders.isNotEmpty || orderId != null)
                    DropdownButtonFormField<int?>(
                      key: ValueKey('measure-order-$customerId'),
                      isExpanded: true,
                      initialValue: orderId,
                      decoration: const InputDecoration(
                        labelText: 'ربط بطلبية (اختياري)',
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('بدون — تُنشأ عند التحويل'),
                        ),
                        for (final o in orders)
                          DropdownMenuItem(value: o.id, child: Text(o.title)),
                      ],
                      onChanged: s?.orderId != null
                          ? null
                          : (v) => setState(() => orderId = v),
                    ),
                  TextField(
                    key: const ValueKey('measure-address'),
                    controller: address,
                    decoration: const InputDecoration(labelText: 'العنوان'),
                  ),
                  DateField(
                    controller: date,
                    label: 'تاريخ القياس',
                    fieldKey: 'measure-date',
                  ),
                  TextField(
                    key: const ValueKey('measure-by'),
                    controller: measuredBy,
                    decoration: const InputDecoration(labelText: 'قاس'),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [const Text('وحدة الإدخال والعرض:'), unitToggle()],
                ),
                const SizedBox(height: 12),
                Text(
                  'البنود (${lines.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                for (final (i, l) in lines.indexed)
                  Card(
                    child: ListTile(
                      key: ValueKey('line-$i'),
                      title: Text(
                        '${i + 1}. ${l.location.isEmpty ? 'بدون مكان' : l.location} · ${l.openingType} · العدد ${l.quantity}',
                      ),
                      subtitle: Text(
                        [
                          lineSizes(l, unit),
                          if (l.notes.isNotEmpty) l.notes,
                          if (l.photos.isNotEmpty) 'صور: ${l.photos.length}',
                        ].join('\n'),
                      ),
                      onTap: readOnly ? null : () => editLine(i),
                      trailing: readOnly
                          ? null
                          : IconButton(
                              key: ValueKey('remove-line-$i'),
                              tooltip: 'حذف البند',
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () =>
                                  setState(() => lines.removeAt(i)),
                            ),
                    ),
                  ),
                if (!readOnly) ...[
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      key: const ValueKey('add-line'),
                      onPressed: editLine,
                      icon: const Icon(Icons.add),
                      label: const Text('إضافة بند'),
                    ),
                  ),
                  if (!worker) ...[
                    const SizedBox(height: 12),
                    Text(
                      'عربون (اختياري)',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const Text(
                      'لا يُسجَّل سند قبض إلا عند تحويل الورقة إلى طلبية.',
                    ),
                    Wrap(
                      spacing: 12,
                      children: [
                        SizedBox(
                          width: depositCurrency == Currency.syp ? 300 : 160,
                          child: AmountField(
                            fieldKey: const ValueKey('deposit-amount'),
                            label: 'المبلغ',
                            syp: depositCurrency == Currency.syp,
                            controller: depositAmount,
                            enabled: s?.depositReceiptId == null,
                          ),
                        ),
                        DropdownButton<Currency>(
                          key: const ValueKey('deposit-currency'),
                          value: depositCurrency,
                          items: [
                            for (final c in Currency.values)
                              DropdownMenuItem(
                                value: c,
                                child: Text(currencyAr(c)),
                              ),
                          ],
                          onChanged: s?.depositReceiptId != null
                              ? null
                              : (v) => setState(() => depositCurrency = v!),
                        ),
                        DropdownButton<String>(
                          key: const ValueKey('deposit-method'),
                          value: depositMethod,
                          items: [
                            for (final m in const ['cash', 'transfer'])
                              DropdownMenuItem(
                                value: m,
                                child: Text(receiptMethodLabels[m]!),
                              ),
                          ],
                          onChanged: s?.depositReceiptId != null
                              ? null
                              : (v) => setState(() => depositMethod = v!),
                        ),
                      ],
                    ),
                  ],
                ],
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      error!,
                      key: const ValueKey('measure-error'),
                      style: TextStyle(color: scheme.error),
                    ),
                  ),
                if (notice != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(notice!, key: const ValueKey('measure-notice')),
                  ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    if (!readOnly) ...[
                      FilledButton(
                        key: const ValueKey('save-sheet'),
                        onPressed: save,
                        child: const Text('حفظ'),
                      ),
                      OutlinedButton(
                        key: const ValueKey('finalize-sheet'),
                        onPressed: finalize,
                        child: const Text('اعتماد نهائي'),
                      ),
                    ],
                    if (readOnly && newerId == null) ...[
                      OutlinedButton(
                        key: const ValueKey('new-version'),
                        onPressed: newVersion,
                        child: const Text('نسخة جديدة للتعديل'),
                      ),
                      if (!worker)
                        FilledButton(
                          key: const ValueKey('convert-sheet'),
                          onPressed: convert,
                          child: const Text('تحويل لطلبية'),
                        ),
                    ],
                    if (!worker &&
                        s != null &&
                        s.depositPending &&
                        s.orderId != null)
                      OutlinedButton(
                        key: const ValueKey('record-deposit'),
                        onPressed: recordDeposit,
                        child: const Text('تسجيل العربون'),
                      ),
                    if (s?.orderId != null)
                      TextButton(
                        key: const ValueKey('open-sheet-order'),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => OrderPage(
                              storage: widget.storage,
                              orderId: s!.orderId!,
                            ),
                          ),
                        ),
                        child: const Text('فتح الطلبية'),
                      ),
                    if (s != null)
                      OutlinedButton.icon(
                        key: const ValueKey('sheet-appointment'),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute<bool>(
                            builder: (_) => AppointmentPage(
                              db: db,
                              orderId: s.orderId,
                              customerId: s.customerId,
                              kind: AppointmentKind.measure,
                              address: s.address,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.event_available_outlined),
                        label: const Text('موعد قياس'),
                      ),
                    OutlinedButton.icon(
                      key: const ValueKey('measurement-pdf'),
                      onPressed: pdf,
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('PDF القياس'),
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

// --------------------------------------------------------------------- line

class MeasurementLineDialog extends StatefulWidget {
  const MeasurementLineDialog({
    required this.storage,
    required this.unit,
    required this.pickPhoto,
    this.initial,
    super.key,
  });
  final AppStorage storage;
  final LengthUnit unit;
  final PickPhoto pickPhoto;
  final MeasurementLine? initial;
  @override
  State<MeasurementLineDialog> createState() => _MeasurementLineDialogState();
}

class _MeasurementLineDialogState extends State<MeasurementLineDialog> {
  late final location = TextEditingController(
    text: widget.initial?.location ?? '',
  );
  late final width = TextEditingController(
    text: widget.initial == null
        ? ''
        : formatLength(widget.initial!.widthMm, widget.unit),
  );
  late final height = TextEditingController(
    text: widget.initial == null
        ? ''
        : formatLength(widget.initial!.heightMm, widget.unit),
  );
  late final quantity = TextEditingController(
    text: '${widget.initial?.quantity ?? 1}',
  );
  late final notes = TextEditingController(text: widget.initial?.notes ?? '');
  late String type =
      widget.initial?.openingType ?? measurementOpeningTypes.first;
  late MeasuredAs measured = widget.initial?.measured ?? MeasuredAs.frame;
  late List<String> photos = [...?widget.initial?.photos];
  int? settingsGap;
  bool gapLoaded = false;
  String? error;

  /// A line keeps the gap it was entered with; new lines take the settings'.
  int? get gap => widget.initial?.measured == MeasuredAs.opening
      ? widget.initial!.gapMm
      : settingsGap;

  @override
  void initState() {
    super.initState();
    widget.storage.production.settings().then((s) {
      if (mounted) {
        setState(() {
          settingsGap = s.installationGapMm;
          gapLoaded = true;
        });
      }
    });
    for (final c in [width, height]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [location, width, height, quantity, notes]) {
      c.dispose();
    }
    super.dispose();
  }

  MeasurementLine build_() => MeasurementLine(
    location: location.text.trim(),
    openingType: type,
    widthMm:
        parseLength(width.text, unit: widget.unit) ??
        (throw const FormatException('العرض غير صحيح.')),
    heightMm:
        parseLength(height.text, unit: widget.unit) ??
        (throw const FormatException('الارتفاع غير صحيح.')),
    measured: measured,
    gapMm: measured == MeasuredAs.opening ? gap : null,
    quantity:
        parsePositive(quantity.text, maxQuantity) ??
        (throw const FormatException('الكمية غير صحيحة.')),
    notes: notes.text.trim(),
    photos: photos,
  );

  Future<void> addPhoto() async {
    try {
      final file = await widget.pickPhoto(context);
      if (file == null || !mounted) return;
      final name = await widget.storage.backups.measurements.addPhoto(file);
      if (photos.contains(name)) return;
      setState(() {
        photos.add(name);
        error = null;
      });
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  Future<void> setGap() async {
    final next = await askInstallationGap(context, widget.storage.production);
    if (next != null && mounted) {
      setState(() => settingsGap = next.installationGapMm);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = parseLength(width.text, unit: widget.unit);
    final h = parseLength(height.text, unit: widget.unit);
    final u = widget.unit;
    return AlertDialog(
      title: Text(widget.initial == null ? 'بند جديد' : 'تعديل البند'),
      scrollable: true,
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('line-location'),
              controller: location,
              decoration: const InputDecoration(
                labelText: 'المكان (مثلاً: مطبخ)',
              ),
            ),
            DropdownButtonFormField<String>(
              key: const ValueKey('line-type'),
              isExpanded: true,
              initialValue: type,
              decoration: const InputDecoration(labelText: 'نوع الفتحة'),
              items: [
                for (final t in measurementOpeningTypes)
                  DropdownMenuItem(value: t, child: Text(t)),
              ],
              onChanged: (v) => setState(() => type = v ?? type),
            ),
            const SizedBox(height: 8),
            const Text('ماذا قِست؟'),
            SegmentedButton<MeasuredAs>(
              key: const ValueKey('line-measured'),
              segments: [
                for (final m in MeasuredAs.values)
                  ButtonSegment(value: m, label: Text(m.label)),
              ],
              selected: {measured},
              onSelectionChanged: (v) => setState(() => measured = v.first),
            ),
            TextField(
              key: const ValueKey('line-width'),
              controller: width,
              inputFormatters: [lengthInputFormatter],
              decoration: InputDecoration(
                labelText: 'العرض (${u.label})',
                helperText: 'مثال: 1200+35 أو 150cm',
              ),
            ),
            TextField(
              key: const ValueKey('line-height'),
              controller: height,
              inputFormatters: [lengthInputFormatter],
              decoration: InputDecoration(labelText: 'الارتفاع (${u.label})'),
            ),
            if (measured == MeasuredAs.opening) ...[
              if (gapLoaded && gap == null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('فراغ التركيب غير محدد في إعدادات الورشة.'),
                      TextButton(
                        key: const ValueKey('set-gap'),
                        onPressed: setGap,
                        child: const Text('تحديده الآن'),
                      ),
                    ],
                  ),
                )
              else if (gap != null && w != null && h != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'فتحة الجدار ${_size(w, h, u)}\n'
                    'الإطار ${_size(w - 2 * gap!, h - 2 * gap!, u)} (فراغ $gap مم من كل جهة)',
                    key: const ValueKey('line-both-sizes'),
                  ),
                ),
            ],
            TextField(
              key: const ValueKey('line-qty'),
              controller: quantity,
              inputFormatters: [quantityInputFormatter],
              decoration: const InputDecoration(labelText: 'العدد'),
            ),
            TextField(
              key: const ValueKey('line-notes'),
              controller: notes,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'ملاحظات'),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final (i, n) in photos.indexed)
                  InputChip(
                    key: ValueKey('photo-$i'),
                    avatar: const Icon(Icons.photo_outlined),
                    label: Text('صورة ${i + 1}'),
                    onPressed: () => showPhoto(context, n),
                    onDeleted: () => setState(() => photos.removeAt(i)),
                  ),
                if (photos.length < maxPhotosPerLine)
                  TextButton.icon(
                    key: const ValueKey('add-photo'),
                    onPressed: addPhoto,
                    icon: const Icon(Icons.add_a_photo_outlined),
                    label: const Text('إرفاق صورة'),
                  ),
              ],
            ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  error!,
                  key: const ValueKey('line-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          key: const ValueKey('save-line'),
          onPressed: () {
            try {
              Navigator.pop(context, build_());
            } on FormatException catch (e) {
              setState(() => error = e.message);
            }
          },
          child: const Text('حفظ'),
        ),
      ],
    );
  }

  void showPhoto(BuildContext context, String name) {
    final file = widget.storage.backups.measurements.photoFile(name);
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        child: file == null
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Text('الصورة غير موجودة.'),
              )
            : Image.file(
                file,
                errorBuilder: (_, _, _) => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('الصورة غير موجودة على هذا الجهاز.'),
                ),
              ),
      ),
    );
  }
}
