import 'expression_sandbox.dart';
import 'formula_editor.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'profile_dialog.dart';
import 'package:flutter/material.dart';
import 'package:pvc_engine/pvc_engine.dart';
import '../../data/catalogue_repository.dart';
import '../library/saved_designs_page.dart' show askTitle;

class CataloguePage extends StatefulWidget {
  const CataloguePage({required this.repository, super.key});
  final CatalogueRepository repository;
  @override
  State<CataloguePage> createState() => _CataloguePageState();
}

class _CataloguePageState extends State<CataloguePage> {
  WorkshopCatalogue? _catalogue;
  String? _company;
  String? _error;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final c = await widget.repository.load();
      if (mounted) setState(() => _catalogue = c);
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذّر فتح الكتالوج. أعد المحاولة.');
    }
  }

  String _id() => DateTime.now().microsecondsSinceEpoch.toString();
  Future<void> _save(WorkshopCatalogue c) async {
    setState(() => _busy = true);
    try {
      await widget.repository.save(c);
      if (mounted) {
        setState(() {
          _catalogue = c;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'تعذّر الحفظ. لم تتغير البيانات المعروضة.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addCompany() async {
    final name = await askTitle(context, 'إضافة شركة', '');
    if (name == null || !mounted) return;
    final c = _catalogue!;
    await _save(
      WorkshopCatalogue(
        companies: [
          ...c.companies,
          CatalogueCompany(id: _id(), name: name),
        ],
        systems: c.systems,
        profiles: c.profiles,
      ),
    );
  }

  Future<void> _addSystem() async {
    final name = await askTitle(context, 'نسخة تجريبية من Atlantik 750', '');
    if (name == null || !mounted) return;
    final c = _catalogue!;
    final company = c.companies.singleWhere((v) => v.id == _company);
    final json = systemDefinitionToJson(experimentalAtlantik750);
    final ref = json['reference'] as Map<String, Object?>;
    ref['id'] = _id();
    ref['systemName'] = name;
    ref['companyName'] = company.name;
    await _save(
      WorkshopCatalogue(
        companies: c.companies,
        systems: [
          ...c.systems,
          CatalogueSystem(
            companyId: company.id,
            definition: systemDefinitionFromJson(json),
          ),
        ],
        profiles: c.profiles,
      ),
    );
  }

  Future<void> _addProfile(CatalogueSystem system) async {
    final code = await askTitle(context, 'كود القطاع', '');
    if (code == null || !mounted) return;
    final name = await askTitle(context, 'اسم القطاع', '');
    if (name == null || !mounted) return;
    final role = await showDialog<ProfileRole>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('وظيفة القطاع'),
        children: [
          for (final r in ProfileRole.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, r),
              child: Text(_role(r)),
            ),
        ],
      ),
    );
    if (role == null || !mounted) return;
    final c = _catalogue!;
    try {
      await _save(
        WorkshopCatalogue(
          companies: c.companies,
          systems: c.systems,
          profiles: [
            ...c.profiles,
            CatalogueProfile(
              id: _id(),
              systemId: system.id,
              systemVersion: system.version,
              code: code,
              name: name,
              role: role,
            ),
          ],
        ),
      );
    } on ArgumentError {
      if (mounted) {
        setState(
          () => _error = 'كود القطاع مكرر داخل النظام أو البيانات غير صالحة.',
        );
      }
    }
  }

  Future<void> _editProfile(CatalogueProfile p) async {
    final edited = await showDialog<CatalogueProfile>(
      context: context,
      builder: (_) => ProfileDialog(profile: p),
    );
    if (edited == null || !mounted) return;
    final c = _catalogue!;
    try {
      await _save(
        WorkshopCatalogue(
          companies: c.companies,
          systems: c.systems,
          profiles: [
            for (final old in c.profiles) old.id == p.id ? edited : old,
          ],
        ),
      );
    } on ArgumentError {
      setState(() => _error = 'الكود مكرر أو البيانات غير صالحة.');
    }
  }

  Future<void> _import() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    try {
      final c = WorkshopCatalogue.fromJson(
        jsonDecode(data?.text ?? '') as Map<String, Object?>,
      );
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('استبدال الكتالوج؟'),
          content: Text(
            'سيتم تحميل ${c.companies.length} شركة و${c.systems.length} نظام. التصاميم المحفوظة تحتفظ بمعادلاتها.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('استيراد'),
            ),
          ],
        ),
      );
      if (ok == true && mounted) await _save(c);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'الحافظة لا تحتوي كتالوج JSON صالحاً.');
      }
    }
  }

  Future<void> _renameCompany(CatalogueCompany company) async {
    final name = await askTitle(context, 'تعديل اسم الشركة', company.name);
    if (name == null || !mounted) return;
    final c = _catalogue!;
    final systems = [
      for (final system in c.systems)
        if (system.companyId != company.id)
          system
        else
          CatalogueSystem(
            companyId: company.id,
            derivedFrom: system.derivedFrom,
            definition: systemDefinitionFromJson(
              systemDefinitionToJson(system.definition)
                ..['reference'] = {
                  ...systemReferenceToJson(system.definition.reference),
                  'companyName': name,
                },
            ),
          ),
    ];
    await _save(
      WorkshopCatalogue(
        companies: [
          for (final old in c.companies)
            old.id == company.id
                ? CatalogueCompany(
                    id: old.id,
                    name: name,
                    country: old.country,
                    notes: old.notes,
                  )
                : old,
        ],
        systems: systems,
        profiles: c.profiles,
      ),
    );
  }

  Future<void> _renameSystem(CatalogueSystem system) async {
    final name = await askTitle(
      context,
      'تعديل اسم النظام',
      system.definition.reference.systemName,
    );
    if (name == null || !mounted) return;
    final c = _catalogue!;
    final json = systemDefinitionToJson(system.definition);
    (json['reference'] as Map)['systemName'] = name;
    await _save(
      WorkshopCatalogue(
        companies: c.companies,
        systems: [
          for (final old in c.systems)
            old.key == system.key
                ? CatalogueSystem(
                    companyId: old.companyId,
                    derivedFrom: old.derivedFrom,
                    definition: systemDefinitionFromJson(json),
                  )
                : old,
        ],
        profiles: c.profiles,
      ),
    );
  }

  Future<void> _newVersion(CatalogueSystem system) async {
    final version = await askTitle(context, 'رقم الإصدار الجديد', '');
    if (version == null || !mounted) return;
    try {
      final c = _catalogue!;
      final profiles = c.profilesOf(system.key);
      await _save(
        c.createSystemVersion(
          system.id,
          fromVersion: system.version,
          newVersion: version,
          profileIds: {for (final p in profiles) p.id: '${_id()}_${p.id}'},
        ),
      );
    } on ArgumentError {
      if (mounted) setState(() => _error = 'رقم الإصدار موجود أو غير صالح.');
    }
  }

  Future<void> _editFormulas(CatalogueSystem system) async {
    final definition = await Navigator.push<SystemDefinition>(
      context,
      MaterialPageRoute(
        builder: (_) => FormulaEditor(system: system.definition),
      ),
    );
    if (definition == null || !mounted) return;
    final version = await askTitle(context, 'رقم الإصدار المعدّل', '');
    if (version == null || !mounted) return;
    try {
      final c = _catalogue!;
      final copied = c.createSystemVersion(
        system.id,
        fromVersion: system.version,
        newVersion: version,
        profileIds: {
          for (final p in c.profilesOf(system.key)) p.id: '${_id()}_${p.id}',
        },
      );
      final json = systemDefinitionToJson(definition);
      (json['reference'] as Map)['version'] = version;
      await _save(
        WorkshopCatalogue(
          companies: copied.companies,
          profiles: copied.profiles,
          systems: [
            for (final entry in copied.systems)
              entry.id == system.id && entry.version == version
                  ? CatalogueSystem(
                      companyId: entry.companyId,
                      derivedFrom: entry.derivedFrom,
                      definition: systemDefinitionFromJson(json),
                    )
                  : entry,
          ],
        ),
      );
    } on ArgumentError {
      if (mounted) setState(() => _error = 'الإصدار موجود أو القيم غير صالحة.');
    }
  }

  String _role(ProfileRole r) => switch (r) {
    ProfileRole.frame => 'حلق',
    ProfileRole.sash => 'ضلفة',
    ProfileRole.mullion => 'قاطع',
    ProfileRole.bead => 'حلية زجاج',
    ProfileRole.threshold => 'عتبة',
    ProfileRole.extension => 'توسعة',
  };
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('الشركات والأنظمة'),
      actions: [
        IconButton(
          tooltip: 'مختبر المعادلات',
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const ExpressionSandbox()),
          ),
          icon: const Icon(Icons.functions),
        ),

        IconButton(
          tooltip: 'تصدير JSON إلى الحافظة',
          onPressed: _catalogue == null || _busy
              ? null
              : () async {
                  await Clipboard.setData(
                    ClipboardData(
                      text: const JsonEncoder.withIndent(
                        '  ',
                      ).convert(_catalogue!.toJson()),
                    ),
                  );
                },
          icon: const Icon(Icons.copy),
        ),
        IconButton(
          tooltip: 'استيراد JSON من الحافظة',
          onPressed: _catalogue == null || _busy ? null : _import,
          icon: const Icon(Icons.content_paste),
        ),
      ],
    ),
    body: _catalogue == null
        ? Center(
            child: _error == null
                ? const CircularProgressIndicator()
                : TextButton(onPressed: _load, child: Text(_error!)),
          )
        : ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const Text(
                'الشركة ← النظام ← القطاعات',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const Text(
                'أنظمة هذه المرحلة نسخ تجريبية من معادلات Atlantik 750. إضافة شركة لا تعني توثيق بياناتها أو اعتماد قطاعاتها للتصنيع.',
              ),
              if (_error != null)
                Text(_error!, style: const TextStyle(color: Colors.red)),
              if (_busy) const LinearProgressIndicator(),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _busy ? null : _addCompany,
                icon: const Icon(Icons.add),
                label: const Text('إضافة شركة'),
              ),
              if (_catalogue!.companies.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('ابدأ بإضافة الشركة التي تتعامل معها الورشة.'),
                ),
              for (final company in _catalogue!.companies)
                Card(
                  child: ExpansionTile(
                    key: ValueKey(company.id),
                    title: Text(company.name),
                    leading: IconButton(
                      tooltip: 'تعديل اسم الشركة',
                      onPressed: _busy ? null : () => _renameCompany(company),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    onExpansionChanged: (open) {
                      if (open) setState(() => _company = company.id);
                    },
                    children: [
                      TextButton.icon(
                        onPressed: _busy
                            ? null
                            : () {
                                _company = company.id;
                                _addSystem();
                              },
                        icon: const Icon(Icons.copy),
                        label: const Text('إضافة نظام من القالب التجريبي'),
                      ),
                      for (final system in _catalogue!.systems.where(
                        (s) => s.companyId == company.id,
                      ))
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  system.definition.reference.systemName,
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  '${system.definition.reference.approval == FormulaApproval.approved ? 'معتمد' : 'تجريبي'} · الإصدار ${system.version}',
                                ),
                                Wrap(
                                  spacing: 12,
                                  children: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(
                                        context,
                                        system.definition,
                                      ),
                                      child: const Text('استخدام في التصميم'),
                                    ),
                                    TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _newVersion(system),
                                      child: const Text('إصدار جديد'),
                                    ),
                                    TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _renameSystem(system),
                                      child: const Text('تعديل اسم النظام'),
                                    ),
                                    TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _addProfile(system),
                                      child: const Text('إضافة قطاع'),
                                    ),
                                  ],
                                ),
                                for (final profile in _catalogue!.profilesOf(
                                  system.key,
                                ))
                                  ListTile(
                                    onTap: _busy
                                        ? null
                                        : () => _editProfile(profile),
                                    trailing: const Icon(Icons.edit_outlined),
                                    title: Text(
                                      '${profile.code} · ${profile.name}',
                                    ),
                                    subtitle: Text(
                                      '${_role(profile.role)} · السماكة: ${profile.wallThicknessMicrometres == null ? 'غير معروفة' : '${profile.wallThicknessMicrometres! / 1000} مم'} · العود: ${profile.stockLengthMm == null ? 'غير معروف' : '${profile.stockLengthMm} مم'}',
                                    ),
                                  ),
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _editFormulas(system),
                                  child: const Text(
                                    'تعديل المعادلات بإصدار جديد',
                                  ),
                                ),
                                ExpansionTile(
                                  title: const Text(
                                    'المعادلات وقيمها ومصادرها',
                                  ),
                                  children: [
                                    for (final key in formulaLabels.keys)
                                      Builder(
                                        builder: (context) {
                                          final value =
                                              systemDefinitionToJson(
                                                    system.definition,
                                                  )[key]
                                                  as Map<String, Object?>?;
                                          final provenance =
                                              value?['provenance'] as Map?;
                                          return ListTile(
                                            title: Text(formulaLabels[key]!),
                                            subtitle: Text(
                                              value == null
                                                  ? 'غير معروف'
                                                  : '${evidenceLabel(provenance!['evidence'] as String)}\n${provenance['source']}\n${provenance['note']}',
                                            ),
                                            trailing: Text(
                                              value == null
                                                  ? '—'
                                                  : '${value[key.endsWith('Angle') ? 'degrees' : 'mm']} ${key.endsWith('Angle') ? '°' : 'مم'}',
                                            ),
                                          );
                                        },
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
  );
}
