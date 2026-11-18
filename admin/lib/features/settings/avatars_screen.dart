import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/admin_scope.dart';
import '../../backend/admin_backend.dart';
import '../../platform/media_pick.dart';
import '../../ui/common.dart';
import '../bank/question_editor.dart' show mediaFileName;

/// Ready-made avatars players can pick (guests included).
class AvatarsScreen extends StatelessWidget {
  const AvatarsScreen({super.key});

  static const bucket = 'app-assets';
  static const folder = 'avatars';

  Future<void> _upload(
    BuildContext context,
    List<DbRow> avatars,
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
      where: const {'key': 'media.avatar_max_bytes'},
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
    final ok = await runSave(context, () async {
      final path = '$folder/${mediaFileName(picked!.extension)}';
      await backend.uploadFile(
        bucket,
        path,
        picked.bytes,
        contentType: picked.mimeType,
      );
      await backend.insert('avatars', {
        'file_path': path,
        'sort':
            avatars.fold<int>(
              0,
              (m, a) => (a['sort'] as int) > m ? a['sort'] as int : m,
            ) +
            10,
      });
    });
    if (ok) reload();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final backend = context.backend;
    return AsyncLoader<List<DbRow>>(
      load: () => backend.fetch('avatars', orderBy: const [OrderBy('sort')]),
      builder: (context, avatars, reload) => ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          PageHeader(
            title: l10n.sectionAvatars,
            subtitle: l10n.avatarsSubtitle,
            actions: [
              FilledButton.icon(
                onPressed: () => _upload(context, avatars, reload),
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text(l10n.avatarAdd),
              ),
            ],
          ),
          if (avatars.isEmpty)
            SizedBox(
              height: 240,
              child: EmptyState(message: l10n.avatarsEmpty, icon: Icons.face),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: Wrap(
              spacing: AppSpacing.lg,
              runSpacing: AppSpacing.lg,
              children: [
                for (final a in avatars)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Opacity(
                            opacity: a['enabled'] == true ? 1 : 0.4,
                            child: CircleAvatar(
                              radius: 40,
                              foregroundImage: NetworkImage(
                                backend.fileUrl(
                                  bucket,
                                  a['file_path'] as String,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Switch(
                                value: a['enabled'] == true,
                                onChanged: (v) async {
                                  final ok = await runSave(
                                    context,
                                    () => backend.update(
                                      'avatars',
                                      {'id': a['id']},
                                      {'enabled': v},
                                    ),
                                  );
                                  if (ok) reload();
                                },
                              ),
                              IconButton(
                                tooltip: l10n.delete,
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () async {
                                  final yes = await confirmAction(
                                    context,
                                    title: l10n.avatarDeleteTitle,
                                    body: l10n.avatarDeleteBody,
                                    destructive: true,
                                  );
                                  if (!yes || !context.mounted) return;
                                  final ok = await runSave(
                                    context,
                                    () => backend.remove('avatars', {
                                      'id': a['id'],
                                    }),
                                  );
                                  if (ok) reload();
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
}
