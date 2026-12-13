import 'package:flutter/material.dart';

import 'core/ui/adaptive_layout.dart';
import 'core/ui/app_theme.dart';
import 'core/ui/kit/navigation.dart';
import 'family_settings_page.dart';
import 'features/kenkou/ui/home_page.dart';
import 'features/live_chat/ui/live_chat_home_page.dart';
import 'features/records/ui/records_page.dart';
import 'games_home_page.dart';

class FutureModeApp extends StatelessWidget {
  const FutureModeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '健康動一動',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      builder: (context, child) => TabletTextScale(child: child!),
      home: const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  static const tabs = [
    NavItem(
        icon: Icons.face_retouching_natural_outlined,
        selectedIcon: Icons.face_retouching_natural,
        label: '健口操'),
    NavItem(
        icon: Icons.videogame_asset_outlined,
        selectedIcon: Icons.videogame_asset,
        label: '小遊戲'),
    NavItem(
        icon: Icons.auto_awesome_outlined,
        selectedIcon: Icons.auto_awesome,
        label: '玩AI'),
    NavItem(
        icon: Icons.calendar_month_outlined,
        selectedIcon: Icons.calendar_month,
        label: '紀錄'),
  ];

  static const recordsTab = 3;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  int _settingsVersion = 0;

  void _select(int tab) => setState(() => _tab = tab);

  void _showRecords() => _select(HomeShell.recordsTab);

  Future<void> _openFamilySettings() async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => const FamilySettingsPage(),
      ),
    );
    if (mounted) setState(() => _settingsVersion++);
  }

  @override
  Widget build(BuildContext context) {
    final rail = MediaQuery.sizeOf(context).width >= kSideRailMinWidth;
    final body = AppShellScope(
      openFamilySettings: _openFamilySettings,
      showRecords: _showRecords,
      familyInRail: rail,
      child: KeyedSubtree(
        key: ValueKey((_tab, _settingsVersion)),
        child: switch (_tab) {
          0 => const KenkouHomePage(),
          1 => const GamesHomePage(),
          2 => const LiveChatHomePage(),
          _ => const RecordsPage(),
        },
      ),
    );

    if (rail) {
      return Scaffold(
        backgroundColor: kPageBackground,
        body: Row(
          children: [
            AppRail(
              items: HomeShell.tabs,
              selected: _tab,
              onSelect: _select,
              onFamily: _openFamilySettings,
            ),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: kPageBackground,
      body: body,
      bottomNavigationBar: AppBottomBar(
        items: HomeShell.tabs,
        selected: _tab,
        onSelect: _select,
      ),
    );
  }
}
