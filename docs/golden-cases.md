# الحالات الذهبية: كيف تُدخل الورشة مثالاً حقيقياً وتقارنه بالمحرك

الحالة الذهبية شباكٌ (أو باب، أو جرار، أو أباجور) قُصّ فعلاً (أو مثال من كتالوج)، نكتبه في ملف JSON صغير
بالمقاسات كما قيست على القطع نفسها، ثم نشغّل أداة واحدة تقارنه بما يحسبه
المحرك. أي فرق ولو مليمتر واحد يظهر في التقرير مع القطعة التي فيها الفرق.

**تنبيه:** الحالات الست الموجودة الآن في `packages/pvc_engine/test/golden/`
تجريبية (`experimental`): مأخوذة من أرقام ملف المرجع ومن الحساب بخصوماته، وليست
من قصّ ورشة. حالتا الأباجور وحالة الجرار محسوبة يدوياً من معادلات المرجع بمقاسات
اخترناها، وليست أمثلة المرجع نفسها. مطابقتها لا تعني أن أي معادلة صحيحة للإنتاج.

## الخطوات

1. **اختر شباكاً قُصّ فعلاً** في الورشة، ويُفضّل أن يكون بسيطاً أولاً (ضلفة
   واحدة، ثم ضلفتين بقاطع، ثم تقسيم أعقد).
2. **سجّل التصميم:** العرض والارتفاع الخارجيان بالمليمتر، وكيف قُسّم إلى أعمدة
   (من اليسار إلى اليمين كما في الرسم) وكل عمود إلى صفوف (من الأعلى إلى الأسفل)،
   ونوع الفتح لكل خلية.
3. **قِس القطع بعد القص** بالمتر أو القدمة، واكتب لكل مجموعة قطع متماثلة:
   الدور (حلق، ضلفة، قاطع)، طول القص بالمليمتر، زاويتي الطرفين، والعدد في
   الشباك الواحد.
4. **قِس الزجاج:** عرض × ارتفاع كل لوح كما في الرسم، وعدد الألواح بكل مقاس.
5. **انسخ ملف مثال** من `packages/pvc_engine/test/golden/` إلى مجلد جديد
   (مثلاً `golden-workshop/`)، وعدّل القيم، وأعطه معرّفاً جديداً.
6. **حدّد المصدر ومستوى الدليل بصدق** (انظر الجدول أدناه).
7. **شغّل الأداة** من داخل `packages/pvc_engine`:

   ```
   dart run bin/golden.dart golden-workshop
   ```

   أو على ملف واحد: `dart run bin/golden.dart golden-workshop/case1.json`.
   تخرج الأداة بالرمز 0 فقط إذا طابقت كل الحالات.
8. **اقرأ التقرير:** «مطابقة» أو «مختلفة» مع سطر لكل فرق، أو «غير مدعوم» مع
   السبب. أي فرق يُناقش مع الورشة قبل تعديل أي خصم أو معادلة.

## شكل الملف

```json
{
  "format": "pvc-diamond-golden-case",
  "formatVersion": 1,
  "id": "workshop-abu-ali.2026-12-01.w1",
  "product": "window",
  "system": { "id": "atlantik-750-experimental", "version": "0.1.0-pdf" },
  "source": { "kind": "workshop", "name": "ورشة أبو علي", "page": null },
  "evidence": "workshopVerified",
  "design": {
    "widthMm": 1500,
    "heightMm": 1500,
    "columns": [
      { "widthMm": 750, "rows": [{ "heightMm": 1500, "opening": "hingedLeft" }] },
      { "widthMm": 750, "rows": [{ "heightMm": 1500, "opening": "hingedRight" }] }
    ]
  },
  "expectedPieces": [
    { "role": "frame", "lengthMm": 1500, "startAngle": 45, "endAngle": 45, "quantity": 4 },
    { "role": "mullion", "lengthMm": 1422, "startAngle": 90, "endAngle": 90, "quantity": 1 },
    { "role": "sash", "lengthMm": 1432, "startAngle": 45, "endAngle": 45, "quantity": 4 },
    { "role": "sash", "lengthMm": 703, "startAngle": 45, "endAngle": 45, "quantity": 4 }
  ],
  "expectedGlass": [{ "widthMm": 573, "heightMm": 1302, "quantity": 2 }],
  "note": "قاسه أحمد بعد القص في 2026-12-01"
}
```

(الأرقام في هذا المثال للتوضيح فقط، وليست قياس ورشة حقيقياً.)

## الأبواب والجرار والأباجور

الصيغة نفسها (الإصدار 1) تصف أربعة منتجات. يتغير `product` وشكل `design`
وأدوار القطع فقط:

| `product` | يُحسب بـ | حقول `design` | أدوار القطع المسموحة |
|---|---|---|---|
| `window` شباك | `calculateGridWindow` | `widthMm`، `heightMm`، `columns` | `frame`، `sash`، `mullion` |
| `door` باب | `calculateDoor` | `widthMm`، `heightMm`، `leafCount`، `bottom` (`frame`/`threshold`/`none`)، `use` (`entrance`/`balcony`/`bathroom`/`interior`)، `hinge` (`left`/`right`)، `upperFill` (`glass`/`panel`)، واختيارياً معاً `transomFromLeafBottomMm` و`lowerFill` | `frame`، `sash`، `mullion` (عارضة الضلفة)، `threshold` عتبة |
| `sliding` جرار | `calculateSlidingWindow` | `widthMm`، `heightMm`، `sashCount` (2 إلى 10) | `frame`، `sash` |
| `rollerShutter` أباجور | `calculateShutter` | `widthMm`، `heightMm` (الارتفاع الكلي مع العلبة)، `kind` (`integrated` مدمج / `external` خارجي)، `operationSide` (`left`/`right`) | `guideRail` سكة، `boxProfile` علبة، `axle` محور، `slat` شفرة، `bottomSlat` شفرة أخيرة |

حقول إضافية:
- `expectedPanels` (للأبواب فقط، اختياري): ألواح الحشوة (لامبري) بالعرض × الارتفاع
  والعدد، مثل `expectedGlass`.
- `expectedWindowHeightMm` (للأباجور المدمج فقط، مطلوب له): ارتفاع الشباك
  المتبقي تحت العلبة. ممنوع للأباجور الخارجي.
- الأباجور لا زجاج له: `expectedGlass` قائمة فارغة `[]`.

مثال أباجور مدمج (`test/golden/shutter195_integrated_1270x1305.json`):

```json
"product": "rollerShutter",
"system": { "id": "shutter-195-experimental", "version": "0.1.0-pdf" },
"design": { "widthMm": 1270, "heightMm": 1305, "kind": "integrated", "operationSide": "right" },
"expectedPieces": [
  { "role": "guideRail", "lengthMm": 1110, "startAngle": 90, "endAngle": 90, "quantity": 2 },
  { "role": "boxProfile", "lengthMm": 1250, "startAngle": 90, "endAngle": 90, "quantity": 1 },
  { "role": "axle", "lengthMm": 1200, "startAngle": 90, "endAngle": 90, "quantity": 1 },
  { "role": "slat", "lengthMm": 1200, "startAngle": 90, "endAngle": 90, "quantity": 31 },
  { "role": "bottomSlat", "lengthMm": 1200, "startAngle": 90, "endAngle": 90, "quantity": 1 }
],
"expectedGlass": [],
"expectedWindowHeightMm": 1110
```

**الأبواب:** المحرك لا يحوي نظام أبواب (المرجع لا ينشر خصومات الأبواب)، لذلك أي
حالة باب تخرج من الأداة «غير مدعوم: النظام … غير معروف للمحرك» إلى أن يُضاف نظام
أبواب موثّق. حالة باب قديمة مكتوبة بأعمدة وصفوف ما زالت تُقرأ، وتخرج «غير مدعوم»
لأن الباب لا يُحسب من شبكة شباك.

## الأشكال الخاصة (`shapedFrame`)

حلق خارجي بشكل خاص (مضلع محدّب) حسب القسم 6.5 من «خطة تطبيق ورش PVC». الهندسة
مؤكدة رياضياً، لكن كل الحالات تجريبية ولا يوجد خصم تصنيع معتمد. النظام في المحرك
`shaped-frame-experimental` بالإصدار `0.1.0-plan`.

حقول `design`:

| الحقل | المعنى |
|---|---|
| `widthMm` و`heightMm` | المستطيل المحيط بالشكل (عدد صحيح بالمليمتر) |
| `shape` | `cutCorners` زوايا مقصوصة، `octagon` مثمن، `gable` جملون، `trapezoid` شبه منحرف، `triangle` مثلث |
| `opening` | `fixed` فقط يُحسب؛ أي فتح آخر يخرج «غير مدعوم» (الضلفات داخل الأشكال غير مدعومة بعد) |
| `lengthRounding` | مطلوب دائماً: `exact` (يرفض الطول غير الصحيح)، `roundHalfAwayFromZero` لأقرب مليمتر، `ceil` للأعلى، `floor` للأسفل |

حقول كل شكل (مفاتيح شكل آخر تُرفض):

| `shape` | الحقول |
|---|---|
| `cutCorners` | واحد أو أكثر من `topLeft`، `topRight`، `bottomLeft`، `bottomRight`، كل منها `{ "horizontalMm": …, "verticalMm": … }` |
| `octagon` | `corner`: `{ "horizontalMm": …, "verticalMm": … }` نفس القصة في الزوايا الأربع |
| `gable` | `sideHeightMm` ارتفاع الجانب، و`apexFromLeftMm` بعد القمة عن اليسار (كلاهما مطلوب) |
| `trapezoid` | `topLeftInsetMm` و`topRightInsetMm` (صفر أو أكثر، لا يكونان صفراً معاً) |
| `triangle` | `apexFromLeftMm` من 0 إلى العرض |

القطع:
- الدور `frame` فقط، و`lengthMm` هو الطول على الحافة الخارجية بعد التقريب المعلن
  في `lengthRounding`، بلا سماحية لحام.
- الزاويتان بعُشر الدرجة (رقم عشري واحد على الأكثر، من 0.1 إلى 90)، و**مرتّبتان**:
  `startAngle` هو الطرف الأيسر والقطعة على حافتها الخارجية ووجهها الخارجي نحوك.
  لذلك 56.3/45 و45/56.3 قطعتان مختلفتين (صورة معكوسة)، بخلاف الشباك.
- `expectedGlass` قائمة فارغة `[]`؛ الزجاج المشكّل «غير محسوب» لأن خصمه غير معروف.

مثال (`test/golden/shaped_gable_1200x1500.json`):

```json
"product": "shapedFrame",
"system": { "id": "shaped-frame-experimental", "version": "0.1.0-plan" },
"design": { "widthMm": 1200, "heightMm": 1500, "shape": "gable",
            "sideHeightMm": 1250, "apexFromLeftMm": 600,
            "opening": "fixed", "lengthRounding": "exact" },
"expectedPieces": [
  { "role": "frame", "lengthMm": 1250, "startAngle": 45, "endAngle": 56.3, "quantity": 1 },
  { "role": "frame", "lengthMm": 1250, "startAngle": 56.3, "endAngle": 45, "quantity": 1 },
  { "role": "frame", "lengthMm": 1200, "startAngle": 45, "endAngle": 45, "quantity": 1 },
  { "role": "frame", "lengthMm": 650, "startAngle": 56.3, "endAngle": 67.4, "quantity": 1 },
  { "role": "frame", "lengthMm": 650, "startAngle": 67.4, "endAngle": 56.3, "quantity": 1 }
],
"expectedGlass": []
```

تقرير الأداة يضيف أسطر «ملاحظة:» تذكر كل طول مقرّب مع قيمته الدقيقة (مثل
`√282500 ≈ 531.51 مم`) وسياسة التقريب، وأن الأطوال بلا سماحية لحام، واتجاه
الزوايا، وأن الزجاج غير محسوب.

## الحقول

| الحقل | مطلوب | المعنى |
|---|---|---|
| `format` | نعم | دائماً `pvc-diamond-golden-case` |
| `formatVersion` | نعم | دائماً `1` الآن |
| `id` | نعم | معرّف فريد: حروف لاتينية وأرقام و `_ . -` فقط، حتى 100 حرف |
| `product` | نعم | `window` شباك، `door` باب، `sliding` جرار، `rollerShutter` أباجور، `shapedFrame` شكل خاص (انظر القسمين السابقين) |
| `system.id` و`system.version` | نعم | النظام وإصداره كما في المحرك |
| `source.kind` | نعم | `workshop` ورشة، `catalogue` كتالوج، `referenceDocument` ملف مرجعي |
| `source.name` | نعم | اسم الورشة أو عنوان الكتالوج أو الملف |
| `source.page` | لا | رقم الصفحة (نص)، أو `null` |
| `evidence` | نعم | `experimental` تجريبي، `catalogueVerified` موثّق بالكتالوج، `workshopVerified` متحقق بالورشة |
| `design.widthMm` و`heightMm` | نعم | المقاس الخارجي بالمليمتر |
| `design.columns[].widthMm` | نعم | عرض العمود حتى حافة الحلق أو منتصف القاطع؛ مجموعها = العرض |
| `design.columns[].rows[].heightMm` | نعم | ارتفاع الخلية؛ مجموعها في كل عمود = الارتفاع |
| `design.columns[].rows[].opening` | نعم | `fixed` ثابت، `hingedRight` مفصلي يمين، `hingedLeft` مفصلي يسار، `tilt` قلاب |
| `expectedPieces[].role` | نعم | للشباك: `frame` حلق، `sash` ضلفة، `mullion` قاطع أو عارضة؛ وللمنتجات الأخرى انظر الجدول السابق |
| `expectedPieces[].lengthMm` | نعم | طول القص الفعلي بالمليمتر |
| `expectedPieces[].startAngle` و`endAngle` | نعم | زاويتا الطرفين بالدرجات (1 إلى 90؛ 45 للزاوية المشطوفة، 90 للقص المستقيم)؛ للأشكال الخاصة بعُشر الدرجة ومرتّبتان |
| `expectedPieces[].quantity` | نعم | عدد القطع في شباك واحد |
| `expectedGlass[]` | نعم (قد تكون فارغة) | `widthMm` و`heightMm` و`quantity` لكل مقاس زجاج |
| `note` | لا | من قاس ومتى، أو أي ملاحظة |
| `formulas` | لا | للشباك فقط: قائمة معادلات `SystemFormula` (معادلة واحدة لكل هدف من `sashSpan` و`mullionLength` و`sashGlass` و`fixedGlass` و`cutLength`) يُحسب بها بدل الأرقام الثابتة؛ الهدف الناقص يبقى بالأرقام الثابتة. معادلة مرفوضة تجعل الحالة «غير مدعومة» برسالة عربية |

## الحساب بالمعادلات

`dart run bin/golden.dart --formulas <ملف> test/golden` يحسب كل حالات الشباك بمعادلات
ملف JSON (قائمة `SystemFormula`)، إلا الحالة التي تحمل `formulas` خاصاً بها. مثال:
`test/formulas/fixed_equivalent.json` معادلات تعادل الأرقام الثابتة، فتطابق كل
الحالات بالمسارين. ملف ناقص أو غير صالح يخرج بالرمز 64 ورسالة عربية.

## قواعد صارمة يرفضها المحمّل برسالة عربية

- أي مفتاح غير مذكور في الجدول (مثلاً خطأ إملائي في اسم الحقل).
- نوع خاطئ: نص بدل رقم، أو رقم بكسور مثل `703.5` (لا تقريب صامت؛ المليمتر عدد صحيح).
- مقاس أو عدد صفر أو سالب، أو زاوية خارج 1 إلى 90.
- مجموع عروض الأعمدة أو ارتفاعات الصفوف لا يساوي المقاس الخارجي.
- `workshopVerified` مع مصدر ليس ورشة، أو `catalogueVerified` مع مصدر ليس كتالوجاً.
- دور قطعة لا يخص المنتج (مثلاً `slat` في شباك، أو `mullion` في جرار).
- `expectedPanels` لغير الباب، أو `expectedWindowHeightMm` لغير الأباجور المدمج،
  أو نقصه في أباجور مدمج، أو زجاج في أباجور.
- إصدار صيغة غير `1`.
- في الأشكال الخاصة: زاوية بأكثر من رقم عشري، أو مفتاح يخص شكلاً آخر، أو نقص
  `lengthRounding`، أو زجاج متوقع غير فارغ.
- `formulas` لغير الشباك، أو معادلتان لنفس الهدف، أو معادلة `experiment`، أو متغير
  لا يعرفه الهدف.

## كيف تتم المقارنة

- القطع تُقارن حسب الدور وطول القص، والاتجاه (أفقي/عمودي) لا يُسجّل لأن قائمة
  القص لا تذكره. ترتيب القطع في الملف لا يهم، ويجوز تقسيم المجموعة الواحدة.
- الزاويتان تُعاملان كزوج بلا ترتيب (45/90 هي نفسها 90/45)، إلا في الأشكال
  الخاصة حيث الترتيب مهم (انظر قسمها).
- الكمية للشباك الواحد. الحالة تصف شباكاً واحداً.
- الزجاج يُقارن بالعرض × الارتفاع كما في الرسم؛ لوح مكتوب مقلوباً (الارتفاع
  مكان العرض) يظهر كفرق.
- الفرق = قيمة المحرك − القيمة المتوقعة؛ «-1 مم» يعني أن المحرك أقصر بمليمتر.
- الأباجور المدمج يُقارن أيضاً بارتفاع الشباك المتبقي تحت العلبة.
- «غير مدعوم» يعني أن المحرك رفض الحساب (نظام غير معروف ومنه كل الأبواب الآن،
  زجاج ثابت بلا خصم معروف، عدد ضلف غير معرّف، مقاس أصغر من الخصومات)، ولا يُقارن
  شيء ولا يُخترع رقم.
