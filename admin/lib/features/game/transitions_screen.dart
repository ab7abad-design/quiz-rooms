import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../ui/common.dart';
import '../../ui/value_fields.dart';

/// Animated transition screens: on/off, duration, animation, sound. Their
/// words live in the texts section under the shown key.
class TransitionsScreen extends StatelessWidget {
  const TransitionsScreen({super.key});

  /// Animation kinds the app knows how to play.
  static const animations = [
    'fade',
    'slide',
    'pulse',
    'spin',
    'countdown',
    'confetti',
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return AsyncLoader<(List<DbRow>, List<DbRow>)>(
      load: () async => (
        await backend.fetch(
          'transition_screens',
          orderBy: const [OrderBy('sort')],
        ),
        await backend.fetch('sounds', orderBy: const [OrderBy('key')]),
      ),
      builder: (context, data, reload) {
        final (screens, sounds) = data;
        return ListView(
          padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
          children: [
            PageHeader(
              title: l10n.sectionTransitions,
              subtitle: l10n.transitionsSubtitle,
            ),
            for (final s in screens)
              _TransitionCard(
                key: ValueKey(s['key']),
                row: s,
                sounds: [for (final x in sounds) x['key'] as String],
                onSaved: reload,
              ),
          ],
        );
      },
    );
  }
}

class _TransitionCard extends StatefulWidget {
  const _TransitionCard({
    super.key,
    required this.row,
    required this.sounds,
    required this.onSaved,
  });

  final DbRow row;
  final List<String> sounds;
  final VoidCallback onSaved;

  @override
  State<_TransitionCard> createState() => _TransitionCardState();
}

class _TransitionCardState extends State<_TransitionCard> {
  late bool _enabled = widget.row['enabled'] == true;
  late Object? _duration = widget.row['duration_ms'];
  late String _animation = widget.row['animation'] as String;
  late String? _sound = widget.row['sound_key'] as String?;

  Future<void> _save() async {
    final l10n = context.l10n;
    if (identical(_duration, invalid)) {
      showErrorSnack(context, UserMessage(l10n.fixInvalidFields));
      return;
    }
    final ok = await runSave(
      context,
      () => context.backend.update(
        'transition_screens',
        {'key': widget.row['key']},
        {
          'enabled': _enabled,
          'duration_ms': _duration,
          'animation': _animation,
          'sound_key': _sound,
        },
      ),
    );
    if (ok) widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final animations = {...TransitionsScreen.animations, _animation};
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        0,
        AppSpacing.xl,
        AppSpacing.md,
      ),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Wrap(
            spacing: AppSpacing.lg,
            runSpacing: AppSpacing.md,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 220,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    KeyLabel(widget.row['key'] as String),
                    Text(
                      l10n.textKeyIs(widget.row['text_key'] as String? ?? '-'),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_enabled ? l10n.enabled : l10n.disabled),
                  Switch(
                    value: _enabled,
                    onChanged: (v) => setState(() => _enabled = v),
                  ),
                ],
              ),
              SizedBox(
                width: 160,
                child: ValueEditor(
                  value: widget.row['duration_ms'],
                  kind: ValueKind.int,
                  label: l10n.durationMs,
                  onChanged: (v) => _duration = v,
                ),
              ),
              SizedBox(
                width: 180,
                child: DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: _animation,
                  decoration: InputDecoration(labelText: l10n.animation),
                  items: [
                    for (final a in animations)
                      DropdownMenuItem(value: a, child: Text(a)),
                  ],
                  onChanged: (v) => setState(() => _animation = v!),
                ),
              ),
              SizedBox(
                width: 180,
                child: DropdownButtonFormField<String?>(
                  isExpanded: true,
                  initialValue: _sound,
                  decoration: InputDecoration(labelText: l10n.sound),
                  items: [
                    DropdownMenuItem(value: null, child: Text(l10n.none)),
                    for (final s in widget.sounds)
                      DropdownMenuItem(value: s, child: Text(s)),
                  ],
                  onChanged: (v) => setState(() => _sound = v),
                ),
              ),
              FilledButton(onPressed: _save, child: Text(l10n.save)),
            ],
          ),
        ),
      ),
    );
  }
}
