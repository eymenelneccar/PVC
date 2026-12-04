import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pvc_engine/pvc_engine.dart';
import 'calculation_panel.dart';

final sampleSystem = experimentalAtlantik750.reference;

class DesignerPage extends StatefulWidget {
  const DesignerPage({super.key});
  @override
  State<DesignerPage> createState() => _DesignerPageState();
}

class _DesignerPageState extends State<DesignerPage> {
  final _form = GlobalKey<FormState>();
  final _width = TextEditingController(text: '1200');
  final _height = TextEditingController(text: '1500');
  final _quantity = TextEditingController(text: '1');
  OpeningMode _opening = OpeningMode.hingedRight;
  bool _dirty = false;
  late WindowDesign _design = _makeDesign();
  WindowDesign _makeDesign() => WindowDesign(
    widthMm: int.parse(_width.text),
    heightMm: int.parse(_height.text),
    quantity: int.parse(_quantity.text),
    opening: _opening,
    system: sampleSystem,
  );
  @override
  void dispose() {
    _width.dispose();
    _height.dispose();
    _quantity.dispose();
    super.dispose();
  }

  void _update() {
    if (_form.currentState!.validate()) {
      setState(() {
        _design = _makeDesign();
        _dirty = false;
      });
    }
  }

  void _reset() {
    _width.text = '1200';
    _height.text = '1500';
    _quantity.text = '1';
    _opening = OpeningMode.hingedRight;
    _update();
  }

  String _label(OpeningMode mode) => switch (mode) {
    OpeningMode.fixed => 'ثابت',
    OpeningMode.hingedRight => 'مفصلي يمين',
    OpeningMode.hingedLeft => 'مفصلي يسار',
    OpeningMode.tilt => 'قلّاب',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      toolbarHeight: 76,
      title: const Row(
        children: [
          Icon(Icons.diamond_outlined, color: Color(0xff165e69), size: 32),
          SizedBox(width: 12),
          Text(
            'PVC DIAMOND',
            textDirection: TextDirection.ltr,
            style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1),
          ),
        ],
      ),
    ),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'مساحة التصميم',
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              const Text(
                'من أول مقاس، تبدأ دقة الشغل.',
                style: TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xffffedcd),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.science_outlined),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'حساب تجريبي لنظام Atlantik 750، غير معتمد للتصنيع. سماحية اللحام 0 مم افتراض مؤقت، وزاوية الضلفة 45° غير مؤكدة. التعديلات في هذه الجلسة فقط.',
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              LayoutBuilder(
                builder: (context, constraints) => constraints.maxWidth >= 860
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: 320, child: _controls()),
                          const SizedBox(width: 20),
                          Expanded(child: _drawing()),
                        ],
                      )
                    : Column(
                        children: [
                          _controls(),
                          const SizedBox(height: 20),
                          _drawing(),
                        ],
                      ),
              ),
              const SizedBox(height: 20),
              if (_dirty)
                const Text(
                  'المقاسات معدّلة. اضغط تحديث المعاينة لإعادة الحساب؛ الرسم يعرض آخر مقاسات مؤكدة.',
                  key: ValueKey('pending-calculation'),
                )
              else
                CalculationPanel(design: _design),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _controls() => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'خصائص الشباك',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(sampleSystem.systemName),
            const Divider(height: 30),
            _numberField(_width, 'العرض', 'width', 10000, suffix: 'مم'),
            const SizedBox(height: 16),
            _numberField(_height, 'الارتفاع', 'height', 10000, suffix: 'مم'),
            const SizedBox(height: 16),
            _numberField(_quantity, 'العدد', 'quantity', 1000),
            const SizedBox(height: 16),
            DropdownButtonFormField<OpeningMode>(
              key: ValueKey(_opening),
              initialValue: _opening,
              decoration: const InputDecoration(labelText: 'نوع الفتح'),
              items: OpeningMode.values
                  .map(
                    (mode) => DropdownMenuItem(
                      value: mode,
                      child: Text(_label(mode)),
                    ),
                  )
                  .toList(),
              onChanged: (mode) {
                if (mode != null) {
                  _opening = mode;
                  setState(() => _dirty = true);
                  _update();
                }
              },
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _update,
              icon: const Icon(Icons.refresh),
              label: const Text('تحديث المعاينة'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _reset,
              child: const Text('إعادة المقاسات الافتراضية'),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _numberField(
    TextEditingController controller,
    String label,
    String id,
    int max, {
    String? suffix,
  }) => TextFormField(
    key: ValueKey(id),
    controller: controller,
    onChanged: (_) => setState(() => _dirty = true),
    keyboardType: TextInputType.number,
    textDirection: TextDirection.ltr,
    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    decoration: InputDecoration(labelText: label, suffixText: suffix),
    validator: (value) {
      final number = int.tryParse(value ?? '');
      return number == null || number <= 0 || number > max
          ? 'أدخل رقماً من 1 إلى $max'
          : null;
    },
    onFieldSubmitted: (_) => _update(),
  );

  Widget _drawing() => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.architecture),
              const SizedBox(width: 8),
              Expanded(
                child: Text('المعاينة الأمامية · ${_label(_design.opening)}'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            height: 390,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xffeaf0ee),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Semantics(
              label:
                  'شباك بعرض ${_design.widthMm} وارتفاع ${_design.heightMm} مليمتر',
              child: CustomPaint(painter: WindowPainter(_design)),
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 28,
            runSpacing: 16,
            children: [
              _stat(
                'المقاس الخارجي',
                '${_design.widthMm} × ${_design.heightMm} mm',
              ),
              _stat(
                'مساحة القطعة الخارجية',
                '${_design.outerAreaSquareMetres.toStringAsFixed(2)} م²',
              ),
              _stat(
                'إجمالي المساحة · ${_design.quantity} قطعة',
                '${_design.totalOuterAreaSquareMetres.toStringAsFixed(2)} م²',
              ),
            ],
          ),
        ],
      ),
    ),
  );
  Widget _stat(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(color: Color(0xff62696b), fontSize: 12),
      ),
      const SizedBox(height: 5),
      Text(
        value,
        textDirection: TextDirection.ltr,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
      ),
    ],
  );
}

class WindowPainter extends CustomPainter {
  WindowPainter(this.design);
  final WindowDesign design;
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = const Color(0xffdce5e1)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 24) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = 0; y < size.height; y += 24) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final scale = math.min(
      (size.width - 64) / design.widthMm,
      (size.height - 64) / design.heightMm,
    );
    final rect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: design.widthMm * scale,
      height: design.heightMm * scale,
    );
    canvas.drawRect(rect, Paint()..color = const Color(0xffc3dfe0));
    canvas.drawRect(
      rect,
      Paint()
        ..color = const Color(0xff24515b)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
    final inner = rect.deflate(
      math.min(12.0, math.min(rect.width, rect.height) / 4),
    );
    canvas.drawRect(
      inner,
      Paint()
        ..color = const Color(0xff4e8188)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    final opening = Paint()
      ..color = const Color(0xff397b86)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final path = Path();
    switch (design.opening) {
      case OpeningMode.fixed:
        break;
      case OpeningMode.hingedRight:
        path.moveTo(inner.right, inner.top);
        path.lineTo(inner.left, inner.center.dy);
        path.lineTo(inner.right, inner.bottom);
      case OpeningMode.hingedLeft:
        path.moveTo(inner.left, inner.top);
        path.lineTo(inner.right, inner.center.dy);
        path.lineTo(inner.left, inner.bottom);
      case OpeningMode.tilt:
        path.moveTo(inner.left, inner.bottom);
        path.lineTo(inner.center.dx, inner.top);
        path.lineTo(inner.right, inner.bottom);
    }
    canvas.drawPath(path, opening);
    _dimension(
      canvas,
      '${design.widthMm} mm',
      Offset(rect.center.dx, rect.top - 24),
    );
    _dimension(
      canvas,
      '${design.heightMm} mm',
      Offset(rect.center.dx, rect.bottom + 12),
    );
  }

  void _dimension(Canvas canvas, String text, Offset position) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Color(0xff174652),
          fontSize: 13,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(canvas, Offset(position.dx - painter.width / 2, position.dy));
  }

  @override
  bool shouldRepaint(WindowPainter oldDelegate) => oldDelegate.design != design;
}
