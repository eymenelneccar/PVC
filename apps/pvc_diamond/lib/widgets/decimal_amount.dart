import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';

class DecimalAmount extends StatelessWidget {
  const DecimalAmount({
    required this.value,
    required this.unit,
    this.prefix = '',
    this.places = 2,
    super.key,
  });
  final Rational value;
  final String unit, prefix;
  final int places;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('$prefix${value.toDecimalString(places: places)} $unit'),
      if (value.isApproximate(places: places))
        Text(
          'تقريب للعرض · الدقيق: $value $unit',
          style: Theme.of(context).textTheme.bodySmall,
        ),
    ],
  );
}
