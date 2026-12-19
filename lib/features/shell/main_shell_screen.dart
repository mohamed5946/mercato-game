import 'package:flutter/material.dart';
import '../../core/repositories/catalog_repository.dart';
import '../../core/repositories/room_repository.dart';
import '../../core/theme/mercato_theme.dart';
import '../../core/widgets/floating_pill_nav.dart';
import '../games_hub/game_mode_registry.dart';
import '../home/home_screen.dart';
import '../settings/settings_screen.dart';

class MainShellScreen extends StatefulWidget {
  final CatalogRepository catalogRepository;
  final RoomRepository roomRepository;

  const MainShellScreen({
    super.key,
    required this.catalogRepository,
    required this.roomRepository,
  });

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  int _tabIndex = 0;

  late final GameModeRegistry _registry = GameModeRegistry(
    catalogRepository: widget.catalogRepository,
    roomRepository: widget.roomRepository,
  );

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        catalogRepository: widget.catalogRepository,
        registry: _registry,
      ),
      const _PlaceholderTab(
        icon: Icons.leaderboard_outlined,
        title: 'التصنيفات',
        subtitle: 'قائمة المتصدرين هتشتغل تلقائياً بعد ربط Firebase.',
      ),
      const _PlaceholderTab(
        icon: Icons.person_outline,
        title: 'ملفي',
        subtitle: 'Mohamed_EL_Sayed • #1008102',
      ),
      const SettingsScreen(),
    ];

    return Scaffold(
      extendBody: true, // Screen shows through transparent corners behind floating pill
      body: IndexedStack(index: _tabIndex, children: pages),
      bottomNavigationBar: FloatingPillNav(
        currentIndex: _tabIndex,
        onTap: (i) => setState(() => _tabIndex = i),
        items: const [
          FloatingPillItem(icon: Icons.home_rounded, label: 'الرئيسية'),
          FloatingPillItem(icon: Icons.bar_chart_rounded, label: 'التصنيفات'),
          FloatingPillItem(icon: Icons.person_rounded, label: 'ملفي'),
          FloatingPillItem(icon: Icons.settings_rounded, label: 'الإعدادات'),
        ],
      ),
    );
  }
}

class _PlaceholderTab extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _PlaceholderTab({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 54, color: MercatoColors.gold),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(color: MercatoColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
