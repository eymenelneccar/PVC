import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pvc_engine/pvc_engine.dart';
import 'package:pvc_diamond/features/catalogue/profile_dialog.dart';

void main() {
  testWidgets('profile dimension validation and exact conversion', (
    tester,
  ) async {
    CatalogueProfile? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                saved = await showDialog<CatalogueProfile>(
                  context: context,
                  builder: (_) => ProfileDialog(
                    profile: CatalogueProfile(
                      id: 'p',
                      systemId: 's',
                      code: 'P',
                      name: 'Frame',
                      role: ProfileRole.frame,
                    ),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(2), '0');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(saved, isNull);
    await tester.enterText(fields.at(2), '2.125');
    await tester.enterText(fields.at(3), '6500');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(saved!.wallThicknessMicrometres, 2125);
    expect(saved!.stockLengthMm, 6500);
    expect(saved!.id, 'p');
  });
}
