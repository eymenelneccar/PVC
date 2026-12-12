import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

import '../../app/theme.dart';
import '../../data/order_repository.dart';
import '../../data/pricing_models.dart';
import '../designer/design_state.dart';
import '../designer/window_painter.dart';

/// The drawing input of a saved design (the same painter as the designer).
ResolvedLayout layoutOf(GridWindowDesign d) => ResolvedLayout(
  widthMm: d.widthMm,
  heightMm: d.heightMm,
  quantity: d.quantity,
  columnWidths: [for (final c in d.columns) c.widthMm],
  rowHeights: [
    for (final c in d.columns) [for (final r in c.rows) r.heightMm],
  ],
  openings: [
    for (final c in d.columns) [for (final r in c.rows) r.opening],
  ],
);

/// A drawing of [design] that fits its box.
class DesignThumbnail extends StatelessWidget {
  const DesignThumbnail(this.design, {super.key});
  final GridWindowDesign design;
  @override
  Widget build(BuildContext context) => Center(
    child: AspectRatio(
      aspectRatio: design.widthMm / design.heightMm,
      child: CustomPaint(painter: WindowPainter(layoutOf(design))),
    ),
  );
}

/// One order item as a card: number, place, drawing, size, quantity and
/// (owner only) its estimated price.
class OrderItemCard extends StatelessWidget {
  const OrderItemCard({
    required this.index,
    required this.line,
    required this.design,
    required this.price,
    required this.menu,
    this.onTap,
    super.key,
  });
  final int index;
  final OrderLine line;

  /// Null when the saved design cannot be read.
  final GridWindowDesign? design;

  /// Estimated price for the line (all pieces); null hides it.
  final Money? price;
  final Widget menu;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: Palette.border),
    ),
    child: InkWell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: Palette.primarySoft,
            padding: const EdgeInsetsDirectional.fromSTEB(10, 2, 2, 2),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Palette.primary,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    (index + 1).toString().padLeft(3, '0'),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    line.location.isEmpty ? line.title : line.location,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                menu,
              ],
            ),
          ),
          SizedBox(
            height: 150,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: design == null
                  ? const Center(child: Icon(Icons.broken_image_outlined))
                  : DesignThumbnail(design!),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
            child: Text(
              line.location.isEmpty ? '' : line.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Palette.muted, fontSize: 13),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${line.widthMm} × ${line.heightMm} مم · العدد ${line.quantity}'
                    '${line.hasResult ? '' : ' · بلا حساب تصنيع'}',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
          if (price case final p?)
            Container(
              key: ValueKey('line-price-${line.itemId}'),
              color: Palette.primary,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                moneyText(p),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// The «+ بند» card at the end of the items.
class AddItemCard extends StatelessWidget {
  const AddItemCard({required this.onTap, super.key});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Card(
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: Palette.primary, width: 1.5),
    ),
    child: InkWell(
      onTap: onTap,
      child: const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_circle_outline, size: 48, color: Palette.primary),
            SizedBox(height: 8),
            Text(
              'بند جديد',
              style: TextStyle(
                color: Palette.primary,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// What kind of item to add.
enum ProductKind { window, savedDesign, door, sliding, shutter, shaped }

/// «بند جديد»: a grid of product types. Types the designer cannot draw yet
/// are shown with «قريباً» and their plan task.
class ProductPickerDialog extends StatelessWidget {
  const ProductPickerDialog({super.key});

  static const _items = [
    (ProductKind.window, 'شباك', Icons.window_outlined, null),
    (
      ProductKind.savedDesign,
      'من تصميم محفوظ',
      Icons.folder_copy_outlined,
      null,
    ),
    (ProductKind.door, 'باب', Icons.door_front_door_outlined, 'W2.10'),
    (ProductKind.sliding, 'جرار', Icons.view_week_outlined, 'W2.5'),
    (ProductKind.shutter, 'أباجور', Icons.blinds_outlined, 'W2.2'),
    (ProductKind.shaped, 'شكل خاص', Icons.change_history, 'W2.4'),
  ];

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('بند جديد'),
    content: SizedBox(
      width: 420,
      child: GridView.count(
        shrinkWrap: true,
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        children: [
          for (final (kind, label, icon, plan) in _items)
            Material(
              key: ValueKey('pick-product-${kind.name}'),
              color: plan == null ? Palette.primarySoft : Palette.background,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  if (plan == null) {
                    Navigator.pop(context, kind);
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          '«$label» غير متاح في الرسم بعد؛ مهمته $plan في الخطة.',
                        ),
                      ),
                    );
                  }
                },
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          icon,
                          size: 40,
                          color: plan == null ? Palette.primary : Palette.muted,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          style: TextStyle(
                            color: plan == null ? Palette.ink : Palette.muted,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (plan != null)
                          const Text(
                            'قريباً',
                            style: TextStyle(
                              color: Palette.muted,
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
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
    ],
  );
}
