import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:pvc_diamond/data/backup_service.dart';
import 'package:pvc_diamond/data/database.dart';
import 'package:pvc_diamond/data/design_repository.dart';
import 'package:pvc_diamond/data/storage.dart';
import 'package:pvc_diamond/features/designer/design_state.dart';
import 'package:pvc_diamond/features/measurements/measurement_pages.dart';

import 'finance_ui_test.dart' show app, inside;
import 'measurement_test.dart' show fakePhoto;
import 'orders_ui_test.dart' show k, tapK;
import 'windows_findings_ui_test.dart' show phone, settle;

/// A button that runs [pick] and shows what came back.
class Harness extends StatefulWidget {
  const Harness(this.pick, {super.key});
  final PickPhoto pick;
  @override
  State<Harness> createState() => _HarnessState();
}

class _HarnessState extends State<Harness> {
  String result = 'none';
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Column(
      children: [
        TextButton(
          key: const ValueKey('pick'),
          onPressed: () async {
            try {
              final f = await widget.pick(context);
              setState(() => result = f?.path ?? 'cancelled');
            } on FormatException catch (e) {
              setState(() => result = e.message);
            }
          },
          child: const Text('pick'),
        ),
        Text(result, key: const ValueKey('result')),
      ],
    ),
  );
}

void main() {
  testWidgets('phone: camera or gallery; cancel picks nothing', (t) async {
    phone(t);
    final asked = <ImageSource>[];
    await t.pumpWidget(
      app(
        Harness(
          photoPicker(
            camera: () => true,
            pick: (s) async {
              asked.add(s);
              return '/photos/${s.name}.jpg';
            },
          ),
        ),
      ),
    );
    await tapK(t, 'pick');
    expect(k('photo-camera'), findsOneWidget);
    expect(k('photo-gallery'), findsOneWidget);
    expect(t.takeException(), isNull, reason: 'no overflow at 390 px');
    await tapK(t, 'photo-camera');
    expect(asked, [ImageSource.camera]);
    expect(inside('result', '/photos/camera.jpg'), findsOneWidget);

    await tapK(t, 'pick');
    await tapK(t, 'photo-gallery');
    expect(asked.last, ImageSource.gallery);

    // Dialog dismissed: nothing picked, the plugin is not called.
    await tapK(t, 'pick');
    await t.tapAt(const Offset(5, 5));
    await settle(t);
    expect(inside('result', 'cancelled'), findsOneWidget);
    expect(asked, hasLength(2));

    // The owner backs out of the camera: also nothing.
    await t.pumpWidget(
      app(Harness(photoPicker(camera: () => true, pick: (_) async => null))),
    );
    await tapK(t, 'pick');
    await tapK(t, 'photo-camera');
    expect(inside('result', 'cancelled'), findsOneWidget);
  });

  testWidgets('desktop: the file dialog opens straight away', (t) async {
    final asked = <ImageSource>[];
    await t.pumpWidget(
      app(
        Harness(
          photoPicker(
            camera: () => false,
            pick: (s) async {
              asked.add(s);
              return r'C:\photos\site.png';
            },
          ),
        ),
      ),
    );
    await tapK(t, 'pick');
    expect(k('photo-camera'), findsNothing);
    expect(asked, [ImageSource.gallery]);
    expect(inside('result', 'site.png'), findsOneWidget);
  });

  testWidgets('a refused camera shows an Arabic reason under the line', (
    t,
  ) async {
    phone(t);
    final dir = (await t.runAsync(
      () => Directory.systemTemp.createTemp('pvc_photo'),
    ))!;
    final db = AppDatabase(NativeDatabase.memory());
    final repo = DesignRepository(db);
    final storage = AppStorage(
      repo,
      BackupService(
        repo,
        Directory('${dir.path}/backups'),
        photos: Directory('${dir.path}/photos'),
      ),
    );
    final photo = File('${dir.path}/site.jpg');
    await t.runAsync(() => photo.writeAsBytes(fakePhoto(7)));
    var refuse = true;
    final picker = photoPicker(
      camera: () => true,
      pick: (s) async {
        if (refuse) {
          throw PlatformException(code: 'camera_access_denied');
        }
        return photo.path;
      },
    );
    await t.pumpWidget(
      app(
        Scaffold(
          body: MeasurementLineDialog(
            storage: storage,
            unit: LengthUnit.mm,
            pickPhoto: picker,
          ),
        ),
      ),
    );
    await settle(t);
    await tapK(t, 'add-photo');
    await tapK(t, 'photo-camera');
    expect(
      inside('line-error', 'لم يُسمح للتطبيق باستعمال الكاميرا'),
      findsOneWidget,
    );
    expect(k('photo-0'), findsNothing);

    refuse = false;
    await tapK(t, 'add-photo');
    await tapK(t, 'photo-camera');
    // The photo is copied with real file IO: let it finish.
    for (var i = 0; i < 50 && k('photo-0').evaluate().isEmpty; i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(k('photo-0'), findsOneWidget);
    expect(k('line-error'), findsNothing);
    expect(t.takeException(), isNull);

    await t.pumpWidget(const SizedBox());
    await t.runAsync(() async {
      await db.close();
      await dir.delete(recursive: true);
    });
  });
}
