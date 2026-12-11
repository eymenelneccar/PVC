import 'dart:convert';

import 'package:flutter/material.dart';

import '../../data/design_repository.dart';
import '../../data/production_repository.dart';
import 'saw_mode_page.dart';
import '../help/help_widgets.dart';

/// Saved design ids a cut plan was made for, read from its signature
/// (current design first, then the ones added with it). Empty when the plan
/// was made for an unsaved draft or the signature cannot be read.
List<int> jobDesignIds(StoredCutJob job) {
  try {
    final j = jsonDecode(job.signature);
    if (j is! Map) return const [];
    return [
      if (j['design'] case final int id) id,
      if (j['additional'] case final List more)
        for (final v in more)
          if (v is int) v,
    ];
  } on FormatException {
    return const [];
  }
}

int jobPieceCount(StoredCutJob job) => [
  for (final p in job.plans)
    for (final b in p.bars) ...b.cuts,
].length;

/// «خطط القص»: every saved cut plan with how far the cutting got.
/// Opening a plan shows it on the saw ([openSawMode], or [openJob]).
class CutJobsPage extends StatefulWidget {
  const CutJobsPage({
    required this.production,
    required this.designs,
    this.unconfirmedOnly = false,
    this.openJob,
    super.key,
  });
  final ProductionRepository production;
  final DesignRepository designs;
  final bool unconfirmedOnly;
  final Future<void> Function(BuildContext context, StoredCutJob job)? openJob;
  @override
  State<CutJobsPage> createState() => _CutJobsPageState();
}

class _CutJobsPageState extends State<CutJobsPage> {
  List<StoredCutJob>? jobs;
  Map<int, String> titles = {};
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final all = await widget.production.jobs();
      final names = {
        for (final d in await widget.designs.list()) d.id: d.title,
      };
      if (!mounted) return;
      setState(() {
        jobs = [
          for (final j in all)
            if (!widget.unconfirmedOnly || !j.confirmed) j,
        ];
        titles = names;
      });
    } on Object {
      if (mounted) setState(() => error = 'تعذّر قراءة خطط القص.');
    }
  }

  String title(StoredCutJob job) {
    final names = [
      for (final id in jobDesignIds(job)) titles[id] ?? 'تصميم محذوف',
    ];
    return names.isEmpty ? 'خطة ${job.id}' : names.join('، ');
  }

  @override
  Widget build(BuildContext context) {
    final list = jobs;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.unconfirmedOnly ? 'خطط قص غير مؤكدة' : 'خطط القص'),
      ),
      body: list == null
          ? Center(child: Text(error ?? 'جارٍ التحميل'))
          : list.isEmpty
          ? EmptyState(
              'cut-jobs-empty',
              widget.unconfirmedOnly
                  ? 'لا خطط قص تنتظر التأكيد. كل الخطط المحفوظة مؤكدة.'
                  : 'لا توجد خطط قص محفوظة — افتح «المواد والقص للطلبية كاملة» من الطلبية، ثم احفظ خطة القص.',
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final j in list)
                  Card(
                    key: ValueKey('job-${j.id}'),
                    child: ListTile(
                      leading: Icon(
                        j.confirmed
                            ? Icons.check_circle_outline
                            : Icons.content_cut,
                      ),
                      title: Text(title(j)),
                      subtitle: Text(
                        'خطة ${j.id} · مقصوص ${j.checked.length} من ${jobPieceCount(j)} قطعة'
                        '${j.confirmed ? ' · القص مؤكد' : ''}',
                      ),
                      onTap: () async {
                        final open = widget.openJob;
                        if (open != null) {
                          await open(context, j);
                        } else {
                          await openSawMode(context, widget.production, j);
                        }
                        await load();
                      },
                    ),
                  ),
              ],
            ),
    );
  }
}
