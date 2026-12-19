import 'package:flutter/material.dart';
import '../../core/repositories/catalog_repository.dart';
import '../../core/theme/mercato_theme.dart';
import '../games_hub/game_mode_registry.dart';
import '../games_hub/games_hub_screen.dart';

class HomeScreen extends StatelessWidget {
  final CatalogRepository catalogRepository;
  final GameModeRegistry registry;

  const HomeScreen({
    super.key,
    required this.catalogRepository,
    required this.registry,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 110),
            children: [
              _buildTopHeader(),
              const SizedBox(height: 18),
              _buildHeroCard(context),
              const SizedBox(height: 16),
              _buildPrimaryActions(context),
              const SizedBox(height: 16),
              _buildCatalogBadge(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopHeader() {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: MercatoColors.bgCard,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: MercatoColors.gold.withOpacity(0.5)),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.sports_soccer, color: MercatoColors.gold, size: 18),
              SizedBox(width: 6),
              Text(
                'ميركاتو',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                  color: MercatoColors.gold,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: MercatoColors.bgCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: MercatoColors.borderSubtle),
          ),
          child: const Row(
            children: [
              Icon(Icons.monetization_on, color: MercatoColors.gold, size: 16),
              SizedBox(width: 4),
              Text(
                '1,770',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ],
          ),
        ),
        const Spacer(),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              'Mohamed_EL_Sayed',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            Text(
              '#1008102',
              style: TextStyle(
                color: MercatoColors.gold,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildHeroCard(BuildContext context) {
    return Container(
      height: 220,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [Color(0xFF1D2B45), Color(0xFF0E1726)],
        ),
        border: Border.all(color: MercatoColors.gold.withOpacity(0.45)),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(21),
              child: Opacity(
                opacity: 0.25,
                child: Image.asset(
                  'assets/images/banners/all-players-mazad.jpg',
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: MercatoColors.gold,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'الطور الرئيسي متاح الآن',
                    style: TextStyle(
                      color: MercatoColors.bgDark,
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'مزاد المليار',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Text(
                  'كوّن فريقك من 11 أساسي + 7 احتياطي + مدرب + نادي بـ 1,000M',
                  style: TextStyle(
                    color: MercatoColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrimaryActions(BuildContext context) {
    final billionMode = registry.buildAllModes().first;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: MercatoColors.info,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => GamesHubScreen(registry: registry),
                    ),
                  );
                },
                icon: const Icon(Icons.play_arrow_rounded, size: 26),
                label: const Text(
                  'العب الآن',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: MercatoColors.gold,
                  side: const BorderSide(color: MercatoColors.gold),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: () {
                  if (billionMode.screenBuilder != null) {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(builder: billionMode.screenBuilder!),
                    );
                  }
                },
                icon: const Icon(Icons.bolt, size: 20),
                label: const Text(
                  'ماتش سريع',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: MercatoColors.textPrimary,
              side: const BorderSide(color: MercatoColors.borderSubtle),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('المسابقات الأونلاين هتتفعل بعد ربط مشروع Firebase.'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
            icon: const Icon(Icons.emoji_events, color: MercatoColors.gold),
            label: const Text(
              'المسابقات',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCatalogBadge() {
    return FutureBuilder<MercatoCatalog>(
      future: catalogRepository.loadCatalog(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        final c = snapshot.data!;
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: MercatoColors.bgCard,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: MercatoColors.borderSubtle),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _statChip('اللاعبين', '${c.players.length}'),
              _statChip('المدربين', '${c.managers.length}'),
              _statChip('الأندية', '${c.clubs.length}'),
            ],
          ),
        );
      },
    );
  }

  Widget _statChip(String label, String count) {
    return Column(
      children: [
        Text(
          count,
          style: const TextStyle(
            color: MercatoColors.gold,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        Text(
          label,
          style: const TextStyle(
            color: MercatoColors.textSecondary,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}
