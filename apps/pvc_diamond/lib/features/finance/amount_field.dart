import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/lira.dart';
import '../designer/design_state.dart' show normalizeDigits;

/// A money text field. When [syp] is true it helps with old liras: typing
/// «1,500,000 قديمة», or pressing «بالقديمة» after typing 1,500,000, puts
/// 15000 (new liras) in the field and shows both amounts under it. The
/// field only ever holds new liras, so nothing that saves it changes.
///
/// Give either [controller] or [initialValue] (+ [onChanged]).
class AmountField extends StatefulWidget {
  const AmountField({
    required this.fieldKey,
    required this.label,
    this.syp = true,
    this.controller,
    this.initialValue,
    this.onChanged,
    this.enabled = true,
    this.errorText,
    this.helperText,
    super.key,
  });

  /// Key of the [TextField] itself; the helper uses `<value>-old` (the
  /// «بالقديمة» chip) and `<value>-lira` (the line under it).
  final ValueKey<String> fieldKey;
  final String label;
  final bool syp;
  final TextEditingController? controller;
  final String? initialValue;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final String? errorText;
  final String? helperText;

  @override
  State<AmountField> createState() => _AmountFieldState();
}

class _AmountFieldState extends State<AmountField> {
  TextEditingController? _own;
  TextEditingController get _c => widget.controller ?? _own!;

  /// The conversion now in the field (null when the field holds what was
  /// typed).
  OldLiraAmount? _old;
  String? _error;
  bool _writing = false;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) {
      _own = TextEditingController(text: widget.initialValue ?? '');
    }
    _c.addListener(_changed);
  }

  @override
  void didUpdateWidget(AmountField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      (old.controller ?? _own)?.removeListener(_changed);
      if (widget.controller == null) {
        _own ??= TextEditingController(text: widget.initialValue ?? '');
      }
      _c.addListener(_changed);
    }
    if (!widget.syp && (_old != null || _error != null)) {
      _old = null;
      _error = null;
    }
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    _own?.dispose();
    super.dispose();
  }

  void _write(String text) {
    _writing = true;
    _c.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _writing = false;
    widget.onChanged?.call(text);
  }

  void _changed() {
    if (_writing) return;
    final text = _c.text;
    if (_old != null && text == '${_old!.newLiras}') return;
    OldLiraAmount? typed;
    String? error;
    if (widget.syp) {
      try {
        typed = oldLiraTyped(text);
      } on FormatException catch (e) {
        error = e.message;
      }
    }
    setState(() {
      _old = typed;
      _error = error;
    });
    if (typed != null) _write('${typed.newLiras}');
  }

  void _toggle(bool on) {
    if (!on) {
      final back = _old!.numberText;
      setState(() => _old = null);
      _write(back);
      return;
    }
    try {
      final old = oldLiraInput(_c.text);
      setState(() {
        _old = old;
        _error = null;
      });
      _write('${old.newLiras}');
    } on FormatException catch (e) {
      setState(() => _error = e.message);
    }
  }

  String? _equivalent() {
    final s = normalizeDigits(_c.text).trim();
    if (!RegExp(r'^\d+$').hasMatch(s) || s.length > 15) return null;
    final n = int.parse(s);
    return n == 0
        ? null
        : 'تعادل ${groupDigits(n * oldLirasPerNew)} ليرة قديمة';
  }

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      key: widget.fieldKey,
      controller: _c,
      enabled: widget.enabled,
      keyboardType: widget.syp
          ? TextInputType.text
          : const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: widget.label,
        errorText: widget.errorText,
        helperText: widget.helperText,
      ),
      onChanged: widget.onChanged,
    );
    if (!widget.syp || !widget.enabled) return field;
    final name = widget.fieldKey.value;
    final line = _error != null
        ? Text(
            _error!,
            key: ValueKey('$name-lira'),
            style: const TextStyle(color: Palette.danger, fontSize: 12),
          )
        : Text(
            _old?.both ??
                _equivalent() ??
                'بالليرة القديمة؟ اكتب مثلاً «1,500,000 قديمة»',
            key: ValueKey('$name-lira'),
            style: TextStyle(
              color: _old != null ? Palette.primary : Palette.muted,
              fontSize: 12,
            ),
          );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        field,
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              FilterChip(
                key: ValueKey('$name-old'),
                label: const Text('بالقديمة'),
                tooltip: 'المبلغ المكتوب بالليرة القديمة: حوّله إلى الجديدة',
                visualDensity: VisualDensity.compact,
                selected: _old != null,
                onSelected: _toggle,
              ),
              const SizedBox(width: 8),
              Expanded(child: line),
            ],
          ),
        ),
      ],
    );
  }
}
