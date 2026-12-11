import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../data/database.dart';
import '../../data/device_settings.dart';
import 'help_texts.dart';

/// The «?» button in a screen's app bar.
class HelpButton extends StatelessWidget {
  const HelpButton(this.topic, {super.key});
  final HelpTopic topic;
  @override
  Widget build(BuildContext context) => IconButton(
    key: ValueKey('help-${topic.name}'),
    tooltip: 'مساعدة: ${helpTexts[topic]!.title}',
    icon: const Icon(Icons.help_outline),
    onPressed: () => Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => HelpPage(topic)),
    ),
  );
}

/// A short help page: what the screen is for, a few steps, one mistake.
class HelpPage extends StatelessWidget {
  const HelpPage(this.topic, {super.key});
  final HelpTopic topic;
  @override
  Widget build(BuildContext context) {
    final h = helpTexts[topic]!;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text('مساعدة: ${h.title}')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            key: const ValueKey('help-page'),
            padding: const EdgeInsets.all(16),
            children: [
              Text(h.purpose, style: theme.textTheme.titleMedium),
              const SizedBox(height: 16),
              Text('الخطوات', style: theme.textTheme.titleSmall),
              const SizedBox(height: 8),
              for (final (i, step) in h.steps.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 12,
                        backgroundColor: Palette.primarySoft,
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Palette.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(step)),
                    ],
                  ),
                ),
              const SizedBox(height: 8),
              Card(
                key: const ValueKey('help-mistake'),
                color: Palette.warningSoft,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: Palette.warning,
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text('خطأ شائع: ${h.mistake}')),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Device setting that remembers the first-run tour was seen or skipped
/// (per device, never in backups).
const tourSettingKey = 'first_run_tour';

/// The first-run tour on the home screen: three cards, «تخطي» at any time,
/// shown until finished or skipped once on this device.
class FirstRunTour extends StatefulWidget {
  const FirstRunTour({required this.db, this.clock = DateTime.now, super.key});
  final AppDatabase db;
  final DateTime Function() clock;
  @override
  State<FirstRunTour> createState() => _FirstRunTourState();
}

class _FirstRunTourState extends State<FirstRunTour> {
  bool _show = false;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    Map<String, Object?>? seen;
    try {
      seen = await DeviceSettings(widget.db).read(tourSettingKey);
    } on Object {
      return; // Unreadable setting: better no tour than one every launch.
    }
    if (seen == null && mounted) setState(() => _show = true);
  }

  Future<void> _close(String how) async {
    setState(() => _show = false);
    try {
      await DeviceSettings(widget.db).write(tourSettingKey, {
        'closed': how,
        'at': widget.clock().toUtc().toIso8601String(),
      });
    } on Object {
      // Shown again next launch; nothing else to do.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    final card = tourCards[_index];
    final last = _index == tourCards.length - 1;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        key: const ValueKey('tour'),
        color: Palette.primarySoft,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      card.title,
                      key: ValueKey('tour-card-$_index'),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  Text(
                    '${_index + 1} من ${tourCards.length}',
                    style: const TextStyle(color: Palette.muted),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(card.text),
              Wrap(
                alignment: WrapAlignment.end,
                children: [
                  TextButton(
                    key: const ValueKey('tour-skip'),
                    onPressed: () => _close('skipped'),
                    child: const Text('تخطي الجولة'),
                  ),
                  FilledButton(
                    key: ValueKey(last ? 'tour-done' : 'tour-next'),
                    onPressed: last
                        ? () => _close('finished')
                        : () => setState(() => _index++),
                    child: Text(last ? 'ابدأ العمل' : 'التالي'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What a list screen shows when it has nothing yet: what to do next.
class EmptyState extends StatelessWidget {
  const EmptyState(this.id, this.text, {super.key});
  final String id;
  final String text;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        text,
        key: ValueKey(id),
        textAlign: TextAlign.center,
        style: const TextStyle(color: Palette.muted, fontSize: 16),
      ),
    ),
  );
}
