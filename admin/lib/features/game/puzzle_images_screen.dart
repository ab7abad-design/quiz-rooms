import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../platform/media_pick.dart';
import '../../ui/common.dart';
import '../bank/question_editor.dart' show mediaFileName;

/// Dedicated manager for pictures used in the «لغز ترتيب الصورة» mode.
class PuzzleImagesScreen extends StatelessWidget {
  const PuzzleImagesScreen({super.key});

  static const bucket = 'puzzle-images';
  static const folder = 'puzzles';

  Future<void> _add(
    BuildContext context,
    List<DbRow> items,
    VoidCallback reload,
  ) async {
    final l10n = context.l10n;
    final backend = context.backend;
    final PickedMedia? picked;
    try {
      picked = await pickMedia(video: false);
    } catch (_) {
      if (context.mounted) {
        showErrorSnack(context, UserMessage(l10n.mediaUnreadable));
      }
      return;
    }
    if (picked == null || !context.mounted) return;
    final limits = await backend.fetch(
      'app_settings',
      where: const {'key': 'media.image_max_bytes'},
    );
    final max = limits.isEmpty ? null : limits.first['value'] as num?;
    if (!context.mounted) return;
    if (max != null && picked.bytes.length > max) {
      showErrorSnack(
        context,
        UserMessage(
          l10n.mediaTooBig(
            (picked.bytes.length / (1024 * 1024)).toStringAsFixed(1),
            (max / (1024 * 1024)).toStringAsFixed(1),
          ),
        ),
      );
      return;
    }
    final meta = await showDialog<({String title, int difficulty})>(
      context: context,
      builder: (_) => const _PuzzleMetaDialog(),
    );
    if (meta == null || !context.mounted) return;

    final nextSort =
        items.fold<int>(
          0,
          (m, a) => ((a['sort'] as num?)?.toInt() ?? 0) > m
              ? (a['sort'] as num).toInt()
              : m,
        ) +
        10;
    final ok = await runSave(context, () async {
      final path = '$folder/${mediaFileName(picked!.extension)}';
      await backend.uploadFile(
        bucket,
        path,
        picked.bytes,
        contentType: picked.mimeType,
      );
      await backend.insert('puzzle_images', {
        'title': {'ar': meta.title},
        'file_path': path,
        'difficulty': meta.difficulty,
        'enabled': true,
        'sort': nextSort,
      });
    });
    if (ok) reload();
  }

  Future<void> _edit(
    BuildContext context,
    DbRow row,
    VoidCallback reload,
  ) async {
    final backend = context.backend;
    final meta = await showDialog<({String title, int difficulty})>(
      context: context,
      builder: (_) => _PuzzleMetaDialog(
        initialTitle: arText(row['title']),
        initialDifficulty: (row['difficulty'] as num?)?.toInt() ?? 1,
      ),
    );
    if (meta == null || !context.mounted) return;
    final ok = await runSave(
      context,
      () => backend.update('puzzle_images', {'id': row['id']}, {
        'title': {'ar': meta.title},
        'difficulty': meta.difficulty,
      }),
    );
    if (ok) reload();
  }

  Future<void> _delete(
    BuildContext context,
    DbRow row,
    VoidCallback reload,
  ) async {
    final l10n = context.l10n;
    final yes = await confirmAction(
      context,
      title: l10n.puzzleDeleteTitle,
      body: l10n.puzzleDeleteBody,
      destructive: true,
    );
    if (!yes || !context.mounted) return;
    final ok = await runSave(
      context,
      () => context.backend.remove('puzzle_images', {'id': row['id']}),
    );
    if (ok) reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    final theme = Theme.of(context);
    return AsyncLoader<List<DbRow>>(
      load: () => backend.fetch(
        'puzzle_images',
        orderBy: const [OrderBy('sort'), OrderBy('created_at', ascending: false)],
      ),
      builder: (context, items, reload) => ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          PageHeader(
            title: l10n.sectionPuzzleImages,
            subtitle: l10n.puzzleImagesSubtitle,
            actions: [
              FilledButton.icon(
                onPressed: () => _add(context, items, reload),
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text(l10n.puzzleAddImage),
              ),
            ],
          ),
          if (items.isEmpty)
            SizedBox(
              height: 240,
              child: EmptyState(
                message: l10n.puzzleImagesEmpty,
                icon: Icons.extension_outlined,
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Wrap(
                spacing: AppSpacing.lg,
                runSpacing: AppSpacing.lg,
                children: [
                  for (final row in items)
                    SizedBox(
                      width: 240,
                      child: Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Opacity(
                              opacity: row['enabled'] == true ? 1 : 0.45,
                              child: AspectRatio(
                                aspectRatio: 1,
                                child: Image.network(
                                  backend.fileUrl(
                                    bucket,
                                    row['file_path'] as String,
                                  ),
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Container(
                                    color: theme
                                        .colorScheme
                                        .surfaceContainerHighest,
                                    child: const Icon(
                                      Icons.broken_image_outlined,
                                      size: 40,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    arText(row['title']),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Wrap(
                                    spacing: AppSpacing.xs,
                                    runSpacing: AppSpacing.xs,
                                    children: [
                                      Chip(
                                        visualDensity: VisualDensity.compact,
                                        label: Text(
                                          _difficultyLabel(
                                            l10n,
                                            (row['difficulty'] as num?)
                                                    ?.toInt() ??
                                                1,
                                          ),
                                        ),
                                      ),
                                      Chip(
                                        visualDensity: VisualDensity.compact,
                                        label: Text(
                                          l10n.puzzleTimesUsed(
                                            (row['times_used'] as num?)
                                                    ?.toInt() ??
                                                0,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: AppSpacing.sm),
                                  Row(
                                    children: [
                                      Switch(
                                        value: row['enabled'] == true,
                                        onChanged: (v) async {
                                          final ok = await runSave(
                                            context,
                                            () => backend.update(
                                              'puzzle_images',
                                              {'id': row['id']},
                                              {'enabled': v},
                                            ),
                                          );
                                          if (ok) reload();
                                        },
                                      ),
                                      const Spacer(),
                                      IconButton(
                                        tooltip: l10n.edit,
                                        icon: const Icon(Icons.edit_outlined),
                                        onPressed: () =>
                                            _edit(context, row, reload),
                                      ),
                                      IconButton(
                                        tooltip: l10n.delete,
                                        icon: const Icon(Icons.delete_outline),
                                        onPressed: () =>
                                            _delete(context, row, reload),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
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

  static String _difficultyLabel(dynamic l10n, int d) => switch (d) {
    2 => l10n.puzzleDifficultyMedium as String,
    3 => l10n.puzzleDifficultyHard as String,
    _ => l10n.puzzleDifficultyEasy as String,
  };
}

class _PuzzleMetaDialog extends StatefulWidget {
  const _PuzzleMetaDialog({
    this.initialTitle = '',
    this.initialDifficulty = 1,
  });

  final String initialTitle;
  final int initialDifficulty;

  @override
  State<_PuzzleMetaDialog> createState() => _PuzzleMetaDialogState();
}

class _PuzzleMetaDialogState extends State<_PuzzleMetaDialog> {
  late final _title = TextEditingController(text: widget.initialTitle);
  late int _difficulty = widget.initialDifficulty.clamp(1, 3);

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(
        widget.initialTitle.isEmpty
            ? l10n.puzzleAddImage
            : l10n.puzzleEditImage,
      ),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _title,
              autofocus: true,
              decoration: InputDecoration(
                labelText: l10n.puzzleImageTitle,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SegmentedButton<int>(
              segments: [
                ButtonSegment(value: 1, label: Text(l10n.puzzleDifficultyEasy)),
                ButtonSegment(
                  value: 2,
                  label: Text(l10n.puzzleDifficultyMedium),
                ),
                ButtonSegment(value: 3, label: Text(l10n.puzzleDifficultyHard)),
              ],
              selected: {_difficulty},
              onSelectionChanged: (s) =>
                  setState(() => _difficulty = s.first),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: () {
            final t = _title.text.trim();
            if (t.isEmpty) return;
            Navigator.pop(context, (title: t, difficulty: _difficulty));
          },
          child: Text(l10n.save),
        ),
      ],
    );
  }
}
