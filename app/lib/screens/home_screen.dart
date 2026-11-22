import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_state.dart';
import '../ui/notch_bar.dart';
import 'account_tab.dart';
import 'chat/public_chat_tab.dart';
import 'rooms/mode_rooms_screen.dart';

/// Three tabs: game types, public chat, my account.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Pick up dashboard changes and tell the server we're back.
      context.app.refreshConfigIfChanged().ignore();
      context.app.backend.touchLastSeen().ignore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      (Icons.sports_esports_rounded, 'home.tab.games'),
      (Icons.forum_rounded, 'home.tab.public_chat'),
      (Icons.person_rounded, 'home.tab.account'),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(context.t(tabs[_tab].$2))),
      body: SafeArea(
        child: IndexedStack(
          index: _tab,
          children: const [_GamesTab(), PublicChatTab(), AccountTab()],
        ),
      ),
      extendBody: true,
      bottomNavigationBar: NotchBar(
        selected: _tab,
        onSelected: (i) => setState(() => _tab = i),
        items: [
          for (final (icon, key) in tabs)
            NotchBarItem(icon: icon, label: context.t(key)),
        ],
      ),
    );
  }
}

class _GamesTab extends StatelessWidget {
  const _GamesTab();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final modes = context.app.config?.modes ?? const [];
    if (modes.isEmpty) {
      return Center(child: Text(context.t('games.empty')));
    }
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text(context.t('games.title'), style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.md),
        for (final m in modes)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ModeRoomsScreen(mode: m),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: theme.colorScheme.primaryContainer,
                        foregroundImage: m.iconUrl == null
                            ? null
                            : NetworkImage(m.iconUrl!),
                        child: Icon(
                          Icons.quiz,
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m.name, style: theme.textTheme.titleMedium),
                            if (m.description.isNotEmpty)
                              Text(
                                m.description,
                                style: theme.textTheme.bodyMedium,
                              ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
