# PVC DIAMOND

تطبيق عربي لإدارة وتصميم وتصنيع شبابيك وأبواب PVC.

## الحالة الحالية

أساس المشروع فقط: تطبيق Flutter عربي ومتجاوب، معاينة مستطيل قابلة لتعديل
المقاس والعدد ونوع الفتح، وحزمة Dart مستقلة لتعريفات البيانات والتحقق منها.
لا يوجد حالياً حفظ دائم أو حساب قص أو تسعير أو مزامنة. المعاينة ليست ورقة تصنيع.

## التشغيل — PowerShell محلي

```powershell
cd D:\01_Projects\pvc\apps\pvc_diamond
flutter pub get
flutter run -d windows
```

للمعاينة بالمتصفح: `flutter run -d chrome`.
يتطلب بناء Windows أدوات Visual Studio C++، وبناء iOS يتطلب macOS وXcode.
نسخة Flutter المستخدمة في التأسيس: 3.44.8، وDart: 3.12.2.

## الفحوص

```powershell
cd D:\01_Projects\pvc\packages\pvc_engine
dart pub get
dart analyze
dart test
cd D:\01_Projects\pvc\apps\pvc_diamond
flutter pub get
flutter analyze
flutter test
```

استخدم Dart المرفق مع Flutter، وليس نسخة منفصلة أقدم مثبتة على الجهاز.

## التعاون

- [قواعد العمل](AGENTS.md)
- [الخطة الكاملة](PLAN.md)
- [البنية](docs/architecture.md)
- [حالة التسليم](docs/handoff.md)
- [مهمة كلاود الأولى](docs/tasks/CLAUDE-001.md)

لا تشغّل وكيلين يعدّلان نفس مجلد العمل بالتزامن. استخدم نسختين منفصلتين وفروع Git
بعد إنشاء أول commit، أو نفّذ المهام بالتتابع. لم يتم إنشاء مستودع بعيد أو نشر التطبيق.
