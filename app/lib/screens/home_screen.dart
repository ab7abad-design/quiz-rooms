import 'package:material_ui/material_ui.dart';

import '../core/app_state.dart';
import '../ui/notch_bar.dart';
import 'account_tab.dart';
import 'chat/public_chat_tab.dart';
import 'modes/modes_tab.dart';
import 'news/news_tab.dart';
import 'rooms/rooms_tab.dart';

/// The five places of the bottom bar, in bar order (the first sits at the
/// start, i.e. on the right in Arabic).
enum HomePlace { account, rooms, modes, chat, news }

/// The app's home: the bottom bar and its five pages. Pages can move the
/// player to another place with `HomeShell.of(context)`.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => HomeShell();
}

class HomeShell extends State<HomeScreen> with WidgetsBindingObserver {
  HomePlace _place = HomePlace.modes;

  /// A page outside the home (a finished room) asks for a place.
  static final requests = ValueNotifier<HomePlace?>(null);

  void _onRequest() {
    final place = requests.value;
    if (place == null) return;
    requests.value = null;
    go(place);
  }

  /// The rooms page listens to this to open a given mode's tab.
  final roomsMode = ValueNotifier<String?>(null);

  static HomeShell of(BuildContext context) =>
      context.findAncestorStateOfType<HomeShell>()!;

  void go(HomePlace place) => setState(() => _place = place);

  /// Opens the rooms page on [modeKey]'s tab.
  void openRooms(String modeKey) {
    roomsMode.value = modeKey;
    go(HomePlace.rooms);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    requests.addListener(_onRequest);
    NewsSeen.unread.addListener(_redraw);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => NewsSeen.refresh(context.app),
    );
  }

  void _redraw() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    requests.removeListener(_onRequest);
    NewsSeen.unread.removeListener(_redraw);
    roomsMode.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Pick up dashboard changes and tell the server we're back.
      context.app.refreshConfigIfChanged().ignore();
      context.app.backend.touchLastSeen().ignore();
      NewsSeen.refresh(context.app).ignore();
    }
  }

  @override
  Widget build(BuildContext context) {
    final places = [
      (HomePlace.account, Icons.person_rounded, 'nav.account'),
      (HomePlace.rooms, Icons.meeting_room_rounded, 'nav.rooms'),
      (HomePlace.modes, Icons.sports_esports_rounded, 'nav.modes'),
      (HomePlace.chat, Icons.forum_rounded, 'nav.chat'),
      (HomePlace.news, Icons.campaign_rounded, 'nav.news'),
    ];
    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: _place.index,
        children: [
          const AccountTab(),
          RoomsTab(modeRequest: roomsMode),
          const ModesTab(),
          const PublicChatTab(),
          const NewsTab(),
        ],
      ),
      bottomNavigationBar: NotchBar(
        selected: _place.index,
        onSelected: (i) => go(HomePlace.values[i]),
        items: [
          for (final (place, icon, key) in places)
            NotchBarItem(
              icon: icon,
              label: context.t(key),
              dot: place == HomePlace.news && NewsSeen.unread.value > 0,
            ),
        ],
      ),
    );
  }
}
