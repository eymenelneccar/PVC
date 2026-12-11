import 'package:flutter/material.dart';

import '../../data/database.dart';
import '../../data/device_settings.dart';
import '../designer/design_state.dart' show quantityInputFormatter;

const forgotPinText =
    'لا يوجد باب خلفي لرمز صاحب الورشة. الطريقة الوحيدة: ثبّت البرنامج من '
    'جديد على جهاز (أو بعد حذف بياناته)، ثم استرجع آخر نسخة احتياطية. الرمز لا '
    'يُحفظ في النسخ الاحتياطية، فيعود البرنامج بلا رمز وتبقى بياناتك.';

/// Returns true when owner-only screens may open: no PIN set, already
/// unlocked this session, or the right PIN typed now.
Future<bool> requireOwner(BuildContext context, AppDatabase db) async {
  final lock = OwnerLock.of(db);
  if (await lock.isOpen()) return true;
  if (!context.mounted) return false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => _UnlockDialog(lock: lock),
  );
  return ok == true;
}

class _UnlockDialog extends StatefulWidget {
  const _UnlockDialog({required this.lock});
  final OwnerLock lock;
  @override
  State<_UnlockDialog> createState() => _UnlockDialogState();
}

class _UnlockDialogState extends State<_UnlockDialog> {
  final pin = TextEditingController();
  String? error;
  bool busy = false;

  @override
  void dispose() {
    pin.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    setState(() => busy = true);
    final ok = await widget.lock.unlock(pin.text);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() {
        busy = false;
        error = 'الرمز غير صحيح.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('رمز صاحب الورشة'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('هذه الشاشة لصاحب الورشة فقط.'),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('owner-pin'),
          controller: pin,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          inputFormatters: [quantityInputFormatter],
          decoration: InputDecoration(labelText: 'الرمز', errorText: error),
          onSubmitted: (_) => submit(),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('forgot-pin'),
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('نسيت الرمز'),
                content: const Text(forgotPinText),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('فهمت'),
                  ),
                ],
              ),
            ),
            child: const Text('نسيت الرمز'),
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        key: const ValueKey('owner-pin-ok'),
        onPressed: busy ? null : submit,
        child: const Text('فتح'),
      ),
    ],
  );
}

/// Settings tile: set, change or remove the owner PIN.
class OwnerPinTile extends StatefulWidget {
  const OwnerPinTile({required this.db, super.key});
  final AppDatabase db;
  @override
  State<OwnerPinTile> createState() => _OwnerPinTileState();
}

class _OwnerPinTileState extends State<OwnerPinTile> {
  late final lock = OwnerLock.of(widget.db);
  bool? hasPin;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    final v = await lock.hasPin();
    if (mounted) setState(() => hasPin = v);
  }

  Future<void> edit({required bool remove}) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _PinDialog(lock: lock, hasPin: hasPin ?? false, remove: remove),
    );
    if (done == true) await load();
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      children: [
        ListTile(
          key: const ValueKey('owner-pin-tile'),
          leading: const Icon(Icons.lock_outline),
          title: const Text('رمز صاحب الورشة'),
          subtitle: Text(
            hasPin == true
                ? 'مفعّل: الكتالوج والمعادلات والتسعير ومال المالك والجرد واسترجاع النسخة تحتاج الرمز مرة في كل تشغيل.'
                : 'غير مفعّل: كل الشاشات مفتوحة لمن يستعمل الجهاز.',
          ),
          onTap: () => edit(remove: false),
        ),
        if (hasPin == true)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: const ValueKey('remove-owner-pin'),
              onPressed: () => edit(remove: true),
              child: const Text('إلغاء الرمز'),
            ),
          ),
      ],
    ),
  );
}

class _PinDialog extends StatefulWidget {
  const _PinDialog({
    required this.lock,
    required this.hasPin,
    required this.remove,
  });
  final OwnerLock lock;
  final bool hasPin;
  final bool remove;
  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final current = TextEditingController();
  final next = TextEditingController();
  final again = TextEditingController();
  String? error;

  @override
  void dispose() {
    current.dispose();
    next.dispose();
    again.dispose();
    super.dispose();
  }

  Future<void> save() async {
    try {
      if (widget.remove) {
        await widget.lock.removePin(current.text);
      } else {
        if (OwnerLock.checkedPin(next.text) !=
            OwnerLock.checkedPin(again.text)) {
          throw const FormatException('الرمزان غير متطابقين.');
        }
        await widget.lock.setPin(next.text, current: current.text);
      }
      if (mounted) Navigator.pop(context, true);
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  Widget field(String key, String label, TextEditingController c) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TextField(
      key: ValueKey(key),
      controller: c,
      obscureText: true,
      keyboardType: TextInputType.number,
      inputFormatters: [quantityInputFormatter],
      decoration: InputDecoration(labelText: label),
    ),
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.remove
          ? 'إلغاء رمز صاحب الورشة'
          : widget.hasPin
          ? 'تغيير رمز صاحب الورشة'
          : 'تعيين رمز صاحب الورشة',
    ),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.hasPin) field('pin-current', 'الرمز الحالي', current),
          if (!widget.remove) ...[
            field('pin-new', 'الرمز الجديد (4–8 أرقام)', next),
            field('pin-again', 'أعد كتابة الرمز', again),
            const Text(
              'احفظ الرمز في مكان آمن: لا يوجد باب خلفي. يُحفظ على هذا الجهاز فقط ولا يدخل النسخ الاحتياطية.',
            ),
          ],
          if (error != null)
            Text(error!, style: const TextStyle(color: Colors.red)),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        key: const ValueKey('save-pin'),
        onPressed: save,
        child: const Text('حفظ'),
      ),
    ],
  );
}
