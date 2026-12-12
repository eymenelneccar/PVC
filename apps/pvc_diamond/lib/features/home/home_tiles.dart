import 'package:flutter/material.dart';

/// Tile colours of the start screen, taken from the logo (purple, orange,
/// light blue) and the app's teal. Every colour keeps white text readable
/// (contrast ≥ 4.5:1).
abstract final class TileColours {
  static const orange = Color(0xffc4531f);
  static const orangeDark = Color(0xffa8441a);
  static const red = Color(0xffb83a22);
  static const teal = Color(0xff0f5c66);
  static const tealLight = Color(0xff16707c);
  static const purple = Color(0xff6247c4);
  static const purpleDark = Color(0xff4f37a6);
  static const green = Color(0xff26704a);
  static const greenDark = Color(0xff1d5a3b);
  static const blue = Color(0xff2459b8);
  static const slate = Color(0xff44545a);
}

/// One square or wide tile (flat, icon at the top, label at the bottom
/// start), like the start screens of desktop window software.
class HomeTile extends StatelessWidget {
  const HomeTile({
    required this.label,
    required this.icon,
    required this.colour,
    required this.onTap,
    this.span = 1,
    this.badge,
    this.comingSoon = false,
    super.key,
  });

  final String label;
  final IconData icon;
  final Color colour;
  final VoidCallback onTap;

  /// Width in grid units (1 or 2).
  final int span;

  /// A count shown in the corner (today's alerts); hidden when null or 0.
  final int? badge;

  /// Not built yet: drawn faded with «قريباً»; tapping explains it.
  final bool comingSoon;

  @override
  Widget build(BuildContext context) {
    final fill = comingSoon ? colour.withValues(alpha: 0.45) : colour;
    return Semantics(
      button: true,
      label: comingSoon ? '$label، قريباً' : label,
      child: Material(
        color: fill,
        child: InkWell(
          onTap: onTap,
          hoverColor: Colors.white.withValues(alpha: 0.08),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Stack(
              children: [
                Align(
                  alignment: span > 1
                      ? AlignmentDirectional.topStart
                      : Alignment.topCenter,
                  child: Padding(
                    padding: EdgeInsets.only(top: span > 1 ? 0 : 10),
                    child: Icon(icon, size: 52, color: Colors.white),
                  ),
                ),
                Align(
                  alignment: AlignmentDirectional.bottomStart,
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (comingSoon)
                  const Align(
                    alignment: AlignmentDirectional.topEnd,
                    child: _Pill('قريباً', Colors.white24),
                  )
                else if (badge case final n? when n > 0)
                  Align(
                    alignment: AlignmentDirectional.topEnd,
                    child: _Pill('$n', const Color(0xfffc7b45)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, this.colour);
  final String text;
  final Color colour;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: colour,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      text,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// Lays [tiles] out in rows of square units: [columns] units per row on the
/// current width, each tile [HomeTile.span] units wide.
class TileGrid extends StatelessWidget {
  const TileGrid({required this.tiles, super.key});
  final List<HomeTile> tiles;

  static const gap = 8.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = box.maxWidth;
      final columns = w >= 900
          ? 6
          : w >= 600
          ? 4
          : 2;
      final unit = ((w - gap * (columns - 1)) / columns).clamp(0.0, 190.0);
      final height = columns == 2 ? unit * 0.8 : unit;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final t in tiles)
            SizedBox(
              width: t.span >= columns
                  ? unit * columns + gap * (columns - 1)
                  : unit * t.span + gap * (t.span - 1),
              height: height,
              child: t,
            ),
        ],
      );
    },
  );
}

/// What a «قريباً» tile will do and where it is in the plan.
Future<void> showComingSoon(
  BuildContext context, {
  required String title,
  required String description,
  required String planCode,
}) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(title),
    content: Text(
      '$description\n\nغير متاح بعد. مهمته في خطة التطوير: $planCode.',
      key: const ValueKey('coming-soon-text'),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('حسناً'),
      ),
    ],
  ),
);
