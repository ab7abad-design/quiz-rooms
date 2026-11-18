import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/models.dart';
import '../account_tab.dart' show PlayerAvatar;
import 'room_ui.dart';
import 'waiting_room_screen.dart';

/// Name and ready-made avatar for this room. Not pre-filled (spec).
class JoinIdentityScreen extends StatefulWidget {
  const JoinIdentityScreen({super.key, required this.code});

  final String code;

  @override
  State<JoinIdentityScreen> createState() => _JoinIdentityScreenState();
}

class _JoinIdentityScreenState extends State<JoinIdentityScreen> {
  late final Future<List<AvatarInfo>> _avatars = context.app.backend.avatars();
  final _name = TextEditingController();
  String? _avatarId;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    setState(() => _busy = true);
    try {
      final roomId = await context.app.backend.joinRoom(
        widget.code,
        displayName: name,
        avatarId: _avatarId,
      );
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => WaitingRoomScreen(roomId: roomId),
        ),
      );
    } catch (e) {
      if (mounted) showRoomError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final maxLen = settingInt(context, 'profile.name_max_length', 20);
    return Scaffold(
      appBar: AppBar(title: Text(context.t('identity.title'))),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            TextField(
              controller: _name,
              maxLength: maxLen,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: context.t('identity.name'),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              context.t('identity.avatar'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            FutureBuilder<List<AvatarInfo>>(
              future: _avatars,
              builder: (context, snap) {
                final list = snap.data ?? const <AvatarInfo>[];
                return Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.md,
                  children: [
                    for (final a in list)
                      InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => setState(() => _avatarId = a.id),
                        child: Container(
                          padding: const EdgeInsets.all(AppSpacing.xs),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              width: 3,
                              color: a.id == _avatarId
                                  ? Theme.of(context).colorScheme.primary
                                  : Colors.transparent,
                            ),
                          ),
                          child: PlayerAvatar(url: a.url, radius: 28),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: AppSpacing.xl),
            FilledButton(
              onPressed: _busy || _name.text.trim().isEmpty ? null : _join,
              child: Text(context.t('identity.join')),
            ),
          ],
        ),
      ),
    );
  }
}
