import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:printing/printing.dart';

import '../../app/theme.dart';
import '../../data/design_preview.dart';
import '../../data/storage.dart';
import '../designer/design_state.dart';
import '../measurements/measurement_pages.dart' show PickPhoto, photoPicker;
import '../settings/backup_card.dart' show openBackupFolder;
import 'preview_painter.dart';
import '../owner/worker_gate.dart';

/// Hands a rendered PNG to the owner: the share sheet on a phone, the
/// previews folder on a desktop. Replaceable in tests.
typedef SharePng =
    Future<void> Function(Uint8List png, String fileName, Directory folder);

/// Writes the PNG into [folder] (`Documents/PVC DIAMOND/previews`). On
/// Android/iOS it then opens the share sheet through `printing` (the share
/// the statements and backups use, so no new package); on Windows it opens
/// the folder, because `printing` there only opens the file.
Future<void> sharePngWithSystem(
  Uint8List png,
  String fileName,
  Directory folder,
) async {
  await folder.create(recursive: true);
  await File(p.join(folder.path, fileName)).writeAsBytes(png, flush: true);
  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    await openBackupFolder(folder);
    return;
  }
  await Printing.sharePdf(
    bytes: png,
    filename: fileName,
    subject: 'معاينة الشباك',
  );
}

Future<File?> _pickPreviewPhoto(BuildContext context) => photoPicker()(context);

/// «معاينة ملوّنة» of one saved design (release 1.5 item 1, 2D only).
class PreviewPage extends StatefulWidget {
  const PreviewPage({
    required this.storage,
    required this.designId,
    this.pickPhoto = _pickPreviewPhoto,
    this.share = sharePngWithSystem,
    super.key,
  });
  final AppStorage storage;
  final int designId;
  final PickPhoto pickPhoto;
  final SharePng share;
  @override
  State<PreviewPage> createState() => _PreviewPageState();
}

class _PreviewPageState extends State<PreviewPage> {
  late final repo = DesignPreviewRepository(
    widget.storage.repository.db,
    photos: widget.storage.backups.photos,
  );
  String? title;
  ResolvedLayout? layout;
  DesignPreview preview = DesignPreview();
  PreviewSide side = PreviewSide.inside;
  List<String> sheetPhotos = [];
  ui.Image? photo;
  String? error;
  String? photoProblem;
  bool busy = false;

  /// Window drag on the photo: the fixed corner when resizing, else null.
  Offset? anchor;
  Offset? grab;
  Rect? dragging;

  Directory get previewsFolder => Directory(
    p.join(p.dirname(widget.storage.backups.directory.path), 'previews'),
  );

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    photo?.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final (t, snapshot) = await widget.storage.repository.load(
        widget.designId,
      );
      final saved = await repo.load(widget.designId);
      final photos = await repo.measurementPhotos(widget.designId);
      if (!mounted) return;
      setState(() {
        title = t;
        layout = layoutOfDesign(snapshot.design);
        preview = saved;
        sheetPhotos = photos;
      });
      await decodePhoto(saved.photo);
    } on Object {
      if (mounted) setState(() => error = 'تعذّر فتح التصميم للمعاينة.');
    }
  }

  Future<void> decodePhoto(String? name) async {
    if (name == null) return;
    final file = repo.photoFile(name);
    try {
      if (file == null || !await file.exists()) {
        throw const FormatException('missing');
      }
      final codec = await ui.instantiateImageCodec(await file.readAsBytes());
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() {
        photo?.dispose();
        photo = frame.image;
        photoProblem = null;
      });
    } on Object {
      if (mounted) {
        setState(() => photoProblem = 'صورة البيت غير موجودة على هذا الجهاز.');
      }
    }
  }

  Future<void> update(DesignPreview next) async {
    setState(() => preview = next);
    try {
      await repo.save(widget.designId, next);
    } on Object {
      toast('تعذّر حفظ إعدادات المعاينة.');
    }
  }

  void toast(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> usePhoto(String name) async {
    await update(
      DesignPreview(
        inside: preview.inside,
        outside: preview.outside,
        background: PreviewBackground.photo,
        photo: name,
        placement: name == preview.photo
            ? preview.placement
            : PreviewPlacement.centred,
      ),
    );
    await decodePhoto(name);
  }

  Future<void> pickPhoto() async {
    try {
      final file = await widget.pickPhoto(context);
      if (file == null) return;
      await usePhoto(await repo.addPhoto(file));
    } on FormatException catch (e) {
      if (mounted) setState(() => photoProblem = e.message);
    }
  }

  Future<void> choosePhoto() async {
    if (sheetPhotos.isEmpty) return pickPhoto();
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('صورة البيت'),
        children: [
          for (final (i, n) in sheetPhotos.indexed)
            SimpleDialogOption(
              key: ValueKey('sheet-photo-$i'),
              onPressed: () => Navigator.pop(context, n),
              child: ListTile(
                leading: const Icon(Icons.straighten),
                title: Text('صورة ورقة القياس ${i + 1}'),
              ),
            ),
          SimpleDialogOption(
            key: const ValueKey('pick-new-photo'),
            onPressed: () => Navigator.pop(context, ''),
            child: const ListTile(
              leading: Icon(Icons.add_photo_alternate_outlined),
              title: Text('صورة أخرى'),
            ),
          ),
        ],
      ),
    );
    if (choice == null) return;
    if (choice.isEmpty) return pickPhoto();
    await usePhoto(choice);
  }

  Future<void> setBackground(PreviewBackground b) async {
    if (b == PreviewBackground.photo) {
      if (preview.photo != null) {
        await update(preview.copyWith(background: b));
        await decodePhoto(preview.photo);
      } else {
        await choosePhoto();
      }
      return;
    }
    await update(preview.copyWith(background: b));
  }

  Future<void> exportPng() async {
    final l = layout;
    if (l == null || busy) return;
    setState(() => busy = true);
    try {
      final png = await renderPreviewPng(
        layout: l,
        preview: preview,
        side: side,
        photo: photo,
      );
      final safe = (title ?? 'شباك').replaceAll(RegExp(r'[\\/:*?"<>|]'), '-');
      await widget.share(
        png,
        'معاينة-$safe-${side == PreviewSide.inside ? 'داخل' : 'خارج'}.png',
        previewsFolder,
      );
    } on Object {
      if (mounted) toast('تعذّر حفظ صورة المعاينة.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  // ------------------------------------------------------------ dragging

  bool get onPhoto =>
      preview.background == PreviewBackground.photo && photo != null;

  PreviewBoxes boxes(Size size) => previewBoxes(
    size,
    preview,
    layout!,
    photoSize: Size(photo!.width.toDouble(), photo!.height.toDouble()),
  );

  void dragStart(Offset at, Size size) {
    if (!onPhoto) return;
    final b = boxes(size);
    final w = b.window;
    final corners = [w.topLeft, w.topRight, w.bottomRight, w.bottomLeft];
    for (final (i, c) in corners.indexed) {
      if ((c - at).distance <= 24) {
        anchor = corners[(i + 2) % 4];
        dragging = w;
        return;
      }
    }
    if (w.inflate(8).contains(at)) {
      grab = at - w.center;
      dragging = w;
    }
  }

  void dragUpdate(Offset at, Size size) {
    final w = dragging;
    if (w == null) return;
    final b = boxes(size);
    final aspect = w.width / w.height;
    Rect next;
    if (anchor case final a?) {
      final width = ((at.dx - a.dx).abs())
          .clamp(b.image.width * PreviewPlacement.minWidth, b.image.width)
          .toDouble();
      final height = width / aspect;
      final sx = at.dx >= a.dx ? 1.0 : -1.0;
      final sy = at.dy >= a.dy ? 1.0 : -1.0;
      next = Rect.fromPoints(a, a + Offset(sx * width, sy * height));
    } else {
      next = Rect.fromCenter(
        center: at - grab!,
        width: w.width,
        height: w.height,
      );
    }
    setState(() {
      dragging = next;
      preview = preview.copyWith(placement: placementOf(next, b.image));
    });
  }

  Future<void> dragEnd() async {
    if (dragging == null) return;
    anchor = null;
    grab = null;
    dragging = null;
    await update(preview);
  }

  // ---------------------------------------------------------------- UI

  Widget swatches(
    String id,
    String label,
    ProfileColour value,
    ValueChanged<ProfileColour> onPick,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('$label: ${value.label}'),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final c in ProfileColour.values)
            Tooltip(
              message: c.label,
              child: InkWell(
                key: ValueKey('$id-${c.name}'),
                customBorder: const CircleBorder(),
                onTap: () => onPick(c),
                child: _Swatch(colour: c, selected: c == value),
              ),
            ),
        ],
      ),
    ],
  );

  Widget controls() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SegmentedButton<PreviewSide>(
        key: const ValueKey('preview-side'),
        segments: [
          for (final s in PreviewSide.values)
            ButtonSegment(value: s, label: Text(s.label)),
        ],
        selected: {side},
        onSelectionChanged: (v) => setState(() => side = v.single),
      ),
      const SizedBox(height: 14),
      swatches(
        'inside',
        'لون الداخل',
        preview.inside,
        (c) => update(preview.copyWith(inside: c)),
      ),
      const SizedBox(height: 12),
      swatches(
        'outside',
        'لون الخارج',
        preview.outside,
        (c) => update(preview.copyWith(outside: c)),
      ),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: const ValueKey('same-both-sides'),
          onPressed: preview.sameBothSides
              ? null
              : () => update(preview.copyWith(outside: preview.inside)),
          child: const Text('نفس لون الداخل من الخارج'),
        ),
      ),
      const SizedBox(height: 8),
      const Text('الخلفية'),
      const SizedBox(height: 6),
      SegmentedButton<PreviewBackground>(
        key: const ValueKey('preview-background'),
        segments: [
          for (final b in PreviewBackground.values)
            ButtonSegment(
              value: b,
              label: Text(b.label, key: ValueKey('background-${b.name}')),
            ),
        ],
        selected: {preview.background},
        onSelectionChanged: (v) => setBackground(v.single),
      ),
      if (preview.background == PreviewBackground.photo) ...[
        const SizedBox(height: 6),
        Text(
          'اسحب الشباك لتحريكه، واسحب زاوية لتكبيره أو تصغيره.',
          style: TextStyle(color: Theme.of(context).hintColor),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const ValueKey('change-photo'),
            onPressed: choosePhoto,
            icon: const Icon(Icons.photo_outlined),
            label: const Text('تغيير الصورة'),
          ),
        ),
      ],
      if (photoProblem != null)
        Text(
          photoProblem!,
          key: const ValueKey('preview-photo-problem'),
          style: const TextStyle(color: Palette.warning),
        ),
      const SizedBox(height: 12),
      FilledButton.icon(
        key: const ValueKey('preview-share'),
        onPressed: busy ? null : exportPng,
        icon: const Icon(Icons.ios_share),
        label: const Text('حفظ ومشاركة صورة PNG'),
      ),
      const SizedBox(height: 6),
      // Not in worker mode: the quote is the owner's (AGENT-016 part 4).
      WorkerModeBuilder(
        db: widget.storage.repository.db,
        builder: (context, mode) => mode != false
            ? const SizedBox.shrink()
            : Text(
                'لإضافتها إلى عرض السعر: فعّل «المعاينة الملوّنة» في عرض سعر الطلبية.',
                style: TextStyle(color: Theme.of(context).hintColor),
              ),
      ),
    ],
  );

  Widget canvas() => LayoutBuilder(
    builder: (context, c) {
      final size = Size(c.maxWidth, c.maxHeight);
      bool hits(Offset at) =>
          onPhoto && boxes(size).window.inflate(24).contains(at);
      return RawGestureDetector(
        key: const ValueKey('preview-canvas'),
        gestures: {
          _WindowDragRecognizer:
              GestureRecognizerFactoryWithHandlers<_WindowDragRecognizer>(
                _WindowDragRecognizer.new,
                (r) {
                  r
                    ..hits = hits
                    ..onStart = (d) {
                      dragStart(d.localPosition, size);
                    }
                    ..onUpdate = (d) {
                      dragUpdate(d.localPosition, size);
                    }
                    ..onEnd = (_) {
                      dragEnd();
                    };
                },
              ),
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: CustomPaint(
            size: size,
            painter: PreviewPainter(
              layout: layout!,
              preview: preview,
              side: side,
              photo: preview.background == PreviewBackground.photo
                  ? photo
                  : null,
              showGrips: true,
            ),
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final l = layout;
    final wide = MediaQuery.sizeOf(context).width >= 760;
    return Scaffold(
      appBar: AppBar(
        title: Text(title == null ? 'معاينة ملوّنة' : 'معاينة · $title'),
      ),
      body: l == null
          ? Center(child: Text(error ?? 'جارٍ التحميل'))
          : wide
          ? Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: canvas(),
                  ),
                ),
                SizedBox(
                  width: 340,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [sizeLine(l), controls()],
                  ),
                ),
              ],
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SizedBox(height: 300, child: canvas()),
                const SizedBox(height: 8),
                sizeLine(l),
                controls(),
              ],
            ),
    );
  }

  Widget sizeLine(ResolvedLayout l) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      'العرض ${l.widthMm} مم × الارتفاع ${l.heightMm} مم · ${side.label}',
      key: const ValueKey('preview-size'),
    ),
  );
}

/// A pan that wins at once when the finger lands on the window (or a
/// corner), so moving it on the photo never scrolls the page instead.
class _WindowDragRecognizer extends PanGestureRecognizer {
  bool Function(Offset local)? hits;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    if (hits?.call(event.localPosition) ?? false) {
      resolve(GestureDisposition.accepted);
    }
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({required this.colour, required this.selected});
  final ProfileColour colour;
  final bool selected;
  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(
        color: selected ? const Color(0xffA085FE) : const Color(0xffb9c3c2),
        width: selected ? 3 : 1,
      ),
    ),
    child: ClipOval(child: CustomPaint(painter: _SwatchPainter(colour))),
  );
}

class _SwatchPainter extends CustomPainter {
  _SwatchPainter(this.colour);
  final ProfileColour colour;
  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.drawRect(r, Paint()..color = colour.base);
    final grain = colour.grain;
    if (grain == null) return;
    final paint = Paint()
      ..color = grain.withValues(alpha: 0.45)
      ..strokeWidth = 0.8
      ..style = PaintingStyle.stroke;
    for (var y = 3.0; y < size.height; y += 4.5) {
      final path = Path()..moveTo(0, y);
      for (var x = 0.0; x <= size.width; x += 4) {
        path.lineTo(x, y + 1.2 * (((x + y) ~/ 7).isEven ? 1 : -1));
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_SwatchPainter old) => old.colour != colour;
}
