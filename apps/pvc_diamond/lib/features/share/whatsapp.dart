import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';

import '../../data/database.dart';
import '../owner/worker_gate.dart';

/// Sending a quote or a statement through WhatsApp (plan W3.9).
///
/// Nothing is ever sent by the app: on a phone the system share sheet opens
/// with the PDF and the text and the owner picks WhatsApp and the chat; on
/// Windows WhatsApp (or the browser) opens on the customer's chat with the
/// text typed in, through the official `https://wa.me/<number>?text=` link.
/// The owner presses «إرسال» there. No customer data goes to any server of
/// ours: the only link carrying it is the wa.me link the owner opens.

/// Arabic-Indic and Persian digits to Western digits.
String westernDigits(String s) => s.replaceAllMapped(
  RegExp('[٠-٩۰-۹]'),
  (m) {
    final c = m[0]!.codeUnitAt(0);
    return '${c >= 0x06F0 ? c - 0x06F0 : c - 0x0660}';
  },
);

/// The customer's Syrian phone in the international form WhatsApp needs
/// (`963` then the number, no `+`), or null when it is not one of the
/// accepted forms. Spaces, dashes and direction marks are dropped and
/// Arabic digits converted first. Accepted: `09XXXXXXXX`, `+963…` and
/// `00963…` (nine digits after 963). Anything else is not guessed.
String? syrianWhatsAppNumber(String raw) {
  final s = westernDigits(
    raw,
  ).replaceAll(RegExp('[\\s\\-‎‏‪-‮⁦-⁩]'), '');
  if (RegExp(r'^09\d{8}$').hasMatch(s)) return '963${s.substring(1)}';
  if (RegExp(r'^\+963\d{9}$').hasMatch(s)) return s.substring(1);
  if (RegExp(r'^00963\d{9}$').hasMatch(s)) return s.substring(2);
  return null;
}

/// The official click-to-chat link: opens the chat with [text] typed in,
/// never sends it.
Uri whatsAppUri(String number, String text) =>
    Uri.parse('https://wa.me/$number?text=${Uri.encodeComponent(text)}');

/// «15 يوماً», «يوماً واحداً», «يومين», «3 أيام».
String daysText(int days) => switch (days) {
  1 => 'يوماً واحداً',
  2 => 'يومين',
  >= 3 && <= 10 => '$days أيام',
  _ => '$days يوماً',
};

/// What one press of the WhatsApp button sends.
class WhatsAppMessage {
  const WhatsAppMessage({
    required this.pdf,
    required this.fileName,
    required this.text,
    required this.phone,
  });
  final Uint8List pdf;
  final String fileName;
  final String text;

  /// The customer's phone as stored (free text).
  final String phone;
}

/// What happened, for the message shown to the owner.
sealed class WhatsAppOutcome {
  const WhatsAppOutcome();
}

/// Phone: the share sheet was opened.
class WhatsAppShared extends WhatsAppOutcome {
  const WhatsAppShared();
}

/// Desktop: the chat was opened with the text, the PDF saved in [file].
class WhatsAppOpened extends WhatsAppOutcome {
  const WhatsAppOpened(this.number, this.file);
  final String number;
  final File file;
}

/// Desktop: the customer's phone is not usable; nothing was opened.
class WhatsAppBadNumber extends WhatsAppOutcome {
  const WhatsAppBadNumber(this.phone);
  final String phone;
}

/// `Documents/PVC DIAMOND/exports`, the folder «تصدير إلى Excel» uses.
Future<Directory> deviceExportFolder() async => Directory(
  p.join(
    (await getApplicationDocumentsDirectory()).path,
    'PVC DIAMOND',
    'exports',
  ),
);

/// A file name Windows accepts (no `\ / : * ? " < > |`).
String safeFileName(String name) =>
    name.replaceAll(RegExp(r'[\\/:*?"<>|\r\n\t]'), '-').trim();

Future<void> _launchDesktop(String target) async {
  if (Platform.isWindows) {
    // The shell's own handler: opens the URL in WhatsApp Desktop when it is
    // installed (it registers wa.me), otherwise in the default browser.
    await Process.start('rundll32', [
      'url.dll,FileProtocolHandler',
      target,
    ], mode: ProcessStartMode.detached);
    return;
  }
  await Process.start(Platform.isMacOS ? 'open' : 'xdg-open', [
    target,
  ], mode: ProcessStartMode.detached);
}

Future<void> _shareSheet(Uint8List pdf, String fileName, String text) =>
    Printing.sharePdf(bytes: pdf, filename: fileName, subject: text, body: text);

Future<File> _saveToExports(Uint8List pdf, String fileName) async {
  final folder = await deviceExportFolder();
  await folder.create(recursive: true);
  final file = File(p.join(folder.path, safeFileName(fileName)));
  await file.writeAsBytes(pdf, flush: true);
  return file;
}

Future<void> _openFolder(Directory folder) async {
  if (Platform.isWindows) {
    await Process.start('explorer', [
      folder.path,
    ], mode: ProcessStartMode.detached);
    return;
  }
  await _launchDesktop(folder.path);
}

/// The platform steps of a WhatsApp send. Every step is replaceable so
/// tests check what would be opened without opening anything.
class WhatsAppSender {
  WhatsAppSender({
    bool? desktop,
    this.share = _shareSheet,
    this.save = _saveToExports,
    this.copy = _copy,
    this.openUrl = _openUrl,
    this.openFolder = _openFolder,
  }) : _desktop = desktop;

  final bool? _desktop;

  /// Phone share sheet with the PDF and the text.
  final Future<void> Function(Uint8List pdf, String fileName, String text)
  share;

  /// Saves the PDF where the owner can drag it into the chat.
  final Future<File> Function(Uint8List pdf, String fileName) save;
  final Future<void> Function(String text) copy;
  final Future<void> Function(Uri uri) openUrl;
  final Future<void> Function(Directory folder) openFolder;

  static Future<void> _copy(String text) =>
      Clipboard.setData(ClipboardData(text: text));
  static Future<void> _openUrl(Uri uri) => _launchDesktop(uri.toString());

  /// Windows, macOS and Linux have no share sheet for WhatsApp.
  bool get desktop =>
      _desktop ??
      (!kIsWeb &&
          const {
            TargetPlatform.windows,
            TargetPlatform.macOS,
            TargetPlatform.linux,
          }.contains(defaultTargetPlatform));

  Future<WhatsAppOutcome> send(WhatsAppMessage m) async {
    if (!desktop) {
      // The owner picks WhatsApp and the chat in the sheet, so the stored
      // phone is not needed here.
      await share(m.pdf, m.fileName, m.text);
      return const WhatsAppShared();
    }
    final number = syrianWhatsAppNumber(m.phone);
    if (number == null) return WhatsAppBadNumber(m.phone);
    final file = await save(m.pdf, m.fileName);
    await copy(m.text);
    await openFolder(file.parent);
    // Last, so WhatsApp ends up in front of the folder.
    await openUrl(whatsAppUri(number, m.text));
    return WhatsAppOpened(number, file);
  }
}

/// «إرسال بالواتساب»: builds the message, sends it through [sender] and
/// tells the owner what happened. Hidden in worker mode.
class WhatsAppButton extends StatefulWidget {
  const WhatsAppButton({
    required this.db,
    required this.message,
    this.sender,
    this.keyName = 'whatsapp',
    super.key,
  });
  final AppDatabase db;
  final Future<WhatsAppMessage> Function() message;
  final WhatsAppSender? sender;

  /// The button's ValueKey (tests find it by this).
  final String keyName;

  @override
  State<WhatsAppButton> createState() => _WhatsAppButtonState();
}

class _WhatsAppButtonState extends State<WhatsAppButton> {
  bool busy = false;

  Future<void> press() async {
    setState(() => busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final outcome = await (widget.sender ?? WhatsAppSender()).send(
        await widget.message(),
      );
      if (!mounted) return;
      switch (outcome) {
        case WhatsAppShared():
          messenger.showSnackBar(
            const SnackBar(
              content: Text(
                'اختر واتساب ثم محادثة الزبون، وراجع الرسالة واضغط «إرسال» بنفسك.',
              ),
            ),
          );
        case WhatsAppBadNumber(:final phone):
          messenger.showSnackBar(
            SnackBar(
              key: const ValueKey('whatsapp-bad-number'),
              content: Text(
                phone.trim().isEmpty
                    ? 'لا يوجد رقم هاتف لهذا الزبون. أضف رقمه في بطاقة الزبون (مثل 0933 111 222) ثم أعد المحاولة.'
                    : 'رقم الزبون «${phone.trim()}» غير صالح لواتساب. صحّحه في بطاقة الزبون بصيغة 09XXXXXXXX أو +963XXXXXXXXX ثم أعد المحاولة.',
              ),
            ),
          );
        case WhatsAppOpened(:final number, :final file):
          await showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              key: const ValueKey('whatsapp-opened'),
              title: const Text('فُتح واتساب برسالة جاهزة'),
              content: Text(
                'المحادثة مع +$number، والنص مكتوب فيها ومنسوخ أيضاً.\n\n'
                'رابط واتساب لا يرفق الملفات: اسحب الملف «${p.basename(file.path)}» '
                'من المجلد الذي فُتح إلى المحادثة.\n\n'
                'لا يُرسل شيء حتى تضغط «إرسال» بنفسك في واتساب.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('حسناً'),
                ),
              ],
            ),
          );
      }
    } on Object {
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('تعذّر فتح واتساب أو حفظ الملف. حاول مرة أخرى.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => NotForWorker(
    db: widget.db,
    child: IconButton(
      key: ValueKey(widget.keyName),
      tooltip: 'إرسال بالواتساب',
      icon: const Icon(Icons.chat_outlined),
      onPressed: busy ? null : press,
    ),
  );
}
