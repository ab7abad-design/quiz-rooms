import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../ui/common.dart';

/// Words the public chat refuses (reject) or stars out (mask). Matching
/// ignores hamza, diacritics and «ال», like answers.
class BannedWordsScreen extends StatefulWidget {
  const BannedWordsScreen({super.key});

  @override
  State<BannedWordsScreen> createState() => _BannedWordsScreenState();
}

class _BannedWordsScreenState extends State<BannedWordsScreen> {
  final _word = TextEditingController();
  String _action = 'reject';

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    String actionLabel(String a) =>
        a == 'mask' ? l10n.wordActionMask : l10n.wordActionReject;
    return AsyncLoader<List<DbRow>>(
      load: () =>
          backend.fetch('banned_words', orderBy: const [OrderBy('word')]),
      builder: (context, rows, reload) => ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          PageHeader(
            title: l10n.sectionBannedWords,
            subtitle: l10n.bannedWordsSubtitle,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _word,
                    decoration: InputDecoration(labelText: l10n.word),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                      value: 'reject',
                      label: Text(l10n.wordActionReject),
                    ),
                    ButtonSegment(
                      value: 'mask',
                      label: Text(l10n.wordActionMask),
                    ),
                  ],
                  selected: {_action},
                  onSelectionChanged: (s) => setState(() => _action = s.single),
                ),
                const SizedBox(width: AppSpacing.md),
                FilledButton(
                  onPressed: () async {
                    final w = _word.text.trim();
                    if (w.isEmpty) return;
                    if (await runSave(
                      context,
                      () => backend.insert('banned_words', {
                        'word': w,
                        'action': _action,
                      }),
                    )) {
                      _word.clear();
                      reload();
                    }
                  },
                  child: Text(l10n.add),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (rows.isEmpty)
            SizedBox(
              height: 160,
              child: EmptyState(
                message: l10n.bannedWordsEmpty,
                icon: Icons.block,
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final r in rows)
                  InputChip(
                    label: Text(
                      '${r['word']} · ${actionLabel(r['action'] as String)}',
                    ),
                    onDeleted: () async {
                      if (await runSave(
                        context,
                        () => backend.remove('banned_words', {'id': r['id']}),
                      )) {
                        reload();
                      }
                    },
                    deleteButtonTooltipMessage: l10n.delete,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
