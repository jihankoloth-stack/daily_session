import 'package:flutter/material.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/widgets/app_logo.dart';
import 'package:mini_project/screens/home/home_screen.dart';
import 'package:mini_project/screens/profile/profile_screen.dart';
import 'package:mini_project/screens/schedule/schedule_screen.dart';
import 'package:mini_project/screens/students/students_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BottomNavbarScreen extends StatefulWidget {
  final int initialIndex;

  const BottomNavbarScreen({super.key, this.initialIndex = 0});

  @override
  State<BottomNavbarScreen> createState() => _BottomNavbarScreenState();
}

class _BottomNavbarScreenState extends State<BottomNavbarScreen> {
  late int _currentIndex;
  late int _previousIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _previousIndex = widget.initialIndex;
  }

  Future<void> _switchTab(int index) async {
    if (index == _currentIndex) return;
    setState(() {
      _previousIndex = _currentIndex;
      _currentIndex = index;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(AppConstants.prefLastTabIndex, index);
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(onSwitchTab: _switchTab),
      const StudentsScreen(),
      const ScheduleScreen(),

      const ProfileScreen(),
    ];

    final desktop = MediaQuery.sizeOf(context).width >= 960;
    const destinations = [
      (Icons.home_outlined, Icons.home_rounded, 'Home'),
      (Icons.groups_outlined, Icons.groups_rounded, 'Students'),
      (Icons.calendar_today_outlined, Icons.calendar_month_rounded, 'Schedule'),
      (Icons.person_outline, Icons.person_rounded, 'Profile'),
    ];

    return Scaffold(
      body: Row(
        children: [
          if (desktop)
            Material(
              color: Colors.white,
              child: SafeArea(
                right: false,
                child: SizedBox(
                  width: 216,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(6, 8, 6, 26),
                        child: Row(
                          children: [
                            const AppLogo(size: 32),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                AppConstants.appName,
                                style: TextStyle(
                                  color: AppTheme.deepNavy,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      for (final (index, item) in destinations.indexed)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            selected: _currentIndex == index,
                            selectedColor: AppTheme.primaryColor,
                            selectedTileColor: AppTheme.cardSoftBlue,
                            leading: Icon(
                              _currentIndex == index ? item.$2 : item.$1,
                            ),
                            title: Text(item.$3),
                            onTap: () => _switchTab(index),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          if (desktop) const VerticalDivider(width: 1),

          Expanded(
            key: const ValueKey('tab-content'),
            child: TweenAnimationBuilder<double>(
              key: ValueKey('tab-anim-$_currentIndex'),
              tween: Tween(
                begin: MediaQuery.disableAnimationsOf(context) ? 1.0 : 0.0,
                end: 1.0,
              ),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : AppTheme.tabTransitionDuration,
              curve: Curves.easeOutCubic,
              builder: (context, v, child) {
                final dir = _currentIndex >= _previousIndex ? 1.0 : -1.0;
                return Opacity(
                  opacity: v.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset((1 - v) * 20 * dir, 0),
                    child: child,
                  ),
                );
              },
              child: IndexedStack(
                index: _currentIndex,
                children: [
                  for (final (index, page) in pages.indexed)
                    TickerMode(enabled: _currentIndex == index, child: page),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: desktop
          ? null
          : NavigationBar(
              backgroundColor: Colors.white,
              indicatorColor: AppTheme.cardLightBlue,
              surfaceTintColor: Colors.transparent,
              height: 70,
              selectedIndex: _currentIndex,
              onDestinationSelected: _switchTab,
              destinations: [
                for (final item in destinations)
                  NavigationDestination(
                    icon: Icon(item.$1),
                    selectedIcon: Icon(item.$2, color: AppTheme.deepNavy),
                    label: item.$3,
                  ),
              ],
            ),
    );
  }
}
