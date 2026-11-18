import 'dart:async';

import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/models.dart';
import 'create_room_screen.dart';
import 'join_identity_screen.dart';
import 'room_ui.dart';

/// Open rooms of one game mode, plus create and join by code.
class ModeRoomsScreen extends StatefulWidget {
  const ModeRoomsScreen({super.key, required this.mode});

  final GameModeInfo mode;

  @override
  State<ModeRoomsScreen> createState() => _ModeRoomsScreenState();
}

class _ModeRoomsScreenState extends State<ModeRoomsScreen> {
  List<RoomSummary>? _rooms;
  Object? _error;
  Timer? _timer;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_timer == null) {
      _load();
      final every = settingInt(context, 'room.list_refresh_ms', 5000);
      _timer = Timer.periodic(Duration(milliseconds: every), (_) => _load());
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rooms = await context.app.backend.listRooms(widget.mode.key);
      if (mounted) {
        setState(() {
          _rooms = rooms;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _openJoin(String code) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => JoinIdentityScreen(code: code)),
  );

  Future<void> _askCode() async {
    final code = await showDialog<String>(
      context: context,
      builder: (_) => const _CodeDialog(),
    );
    if (code != null && code.isNotEmpty && mounted) _openJoin(code);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rooms = _rooms;
    return Scaffold(
      appBar: AppBar(title: Text(widget.mode.name)),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => CreateRoomScreen(mode: widget.mode),
                        ),
                      ),
                      icon: const Icon(Icons.add),
                      label: Text(context.t('rooms.create')),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _askCode,
                      icon: const Icon(Icons.pin),
                      label: Text(context.t('rooms.join_code')),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: rooms == null
                  ? (_error == null
                        ? const Center(child: CircularProgressIndicator())
                        : Center(
                            child: TextButton.icon(
                              onPressed: _load,
                              icon: const Icon(Icons.refresh),
                              label: Text(context.t('common.retry')),
                            ),
                          ))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: rooms.isEmpty
                          ? ListView(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.all(AppSpacing.xxl),
                                  child: Text(
                                    context.t('rooms.empty'),
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyLarge,
                                  ),
                                ),
                              ],
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.lg,
                              ),
                              itemCount: rooms.length,
                              itemBuilder: (context, i) {
                                final r = rooms[i];
                                return Card(
                                  margin: const EdgeInsets.only(
                                    bottom: AppSpacing.md,
                                  ),
                                  child: ListTile(
                                    leading: const Icon(Icons.meeting_room),
                                    title: Text(
                                      context.t('rooms.host', {
                                        'name': r.hostName,
                                      }),
                                    ),
                                    subtitle: Wrap(
                                      spacing: AppSpacing.sm,
                                      children: [
                                        Text(
                                          '${r.players}/${r.maxPlayers}',
                                          textDirection: TextDirection.ltr,
                                        ),
                                        if (r.teamsEnabled)
                                          Text(context.t('rooms.teams_badge')),
                                      ],
                                    ),
                                    trailing: FilledButton.tonal(
                                      onPressed: r.isFull
                                          ? null
                                          : () => _openJoin(r.code),
                                      child: Text(
                                        context.t(
                                          r.isFull
                                              ? 'rooms.full'
                                              : 'rooms.join',
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CodeDialog extends StatefulWidget {
  const _CodeDialog();

  @override
  State<_CodeDialog> createState() => _CodeDialogState();
}

class _CodeDialogState extends State<_CodeDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final maxLen = settingInt(context, 'room.code_length', 6);
    return AlertDialog(
      title: Text(context.t('rooms.code_title')),
      content: Directionality(
        textDirection: TextDirection.ltr,
        child: TextField(
          controller: _c,
          autofocus: true,
          maxLength: maxLen,
          textCapitalization: TextCapitalization.characters,
          onSubmitted: (v) => Navigator.pop(context, v.trim().toUpperCase()),
          decoration: InputDecoration(labelText: context.t('rooms.code_label')),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.t('common.cancel')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _c.text.trim().toUpperCase()),
          child: Text(context.t('rooms.join')),
        ),
      ],
    );
  }
}
