import 'package:flutter/material.dart';
import 'package:mercato_engine/mercato_engine.dart' as eng;
import '../../../core/models/player_pool_filter.dart';
import '../../../core/repositories/catalog_repository.dart';
import '../../../core/repositories/room_repository.dart';
import '../../../core/theme/mercato_theme.dart';
import '../domain/ai_bidder_strategy.dart';
import '../domain/auction_engine.dart';
import '../domain/auction_state.dart';
import 'auction_table_screen.dart';
import 'how_to_play_sheet.dart';

class BillionSetupScreen extends StatefulWidget {
  final CatalogRepository catalogRepository;
  final RoomRepository roomRepository;

  const BillionSetupScreen({
    super.key,
    required this.catalogRepository,
    required this.roomRepository,
  });

  @override
  State<BillionSetupScreen> createState() => _BillionSetupScreenState();
}

class _BillionSetupScreenState extends State<BillionSetupScreen> {
  final List<PlayerPoolFilter> _pools = PlayerPoolFilter.allPools();
  int _selectedPoolIndex = 0;
  eng.AiDifficulty _difficulty = eng.AiDifficulty.normal;
  bool _classicBudget = false; // false = 1000M (Billion), true = 100M (Classic)
  bool _loading = false;

  Future<void> _startMatch(MatchOpponentType opponentType) async {
    setState(() => _loading = true);
    try {
      final catalog = await widget.catalogRepository.loadCatalog();
      if (!mounted) return;
      final engine = AuctionEngine(
        catalog: catalog,
        poolFilter: _pools[_selectedPoolIndex],
        aiStrategy: SmartAiBidderStrategy(difficulty: _difficulty),
        config: _classicBudget
            ? eng.AuctionConfig.classic
            : eng.AuctionConfig.billion,
      );
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AuctionTableScreen(
            engine: engine,
            opponentType: opponentType,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openOnlineDialog() async {
    final room = await widget.roomRepository.createRoom(
      hostName: 'Mohamed_EL_Sayed',
      modeId: 'billion_auction',
      poolId: _pools[_selectedPoolIndex].id,
    );
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MercatoColors.bgCard,
        title: const Text('غرفة أونلاين'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'كود الغرفة (اعزم صاحبك):',
              style: TextStyle(color: MercatoColors.textSecondary),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: MercatoColors.bgElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: MercatoColors.gold),
              ),
              child: Text(
                room.roomCode,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: MercatoColors.gold,
                  letterSpacing: 3,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'مربوط حالياً بـ LocalRoomRepository وجاهز للتبديل مع Firebase Firestore.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: MercatoColors.textSecondary),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('إغلاق'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _startMatch(MatchOpponentType.ai);
            },
            child: const Text('جرب ضد AI'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('مزاد المليار'),
        actions: [
          IconButton(
            tooltip: 'إزاي تلعب',
            onPressed: () => showHowToPlaySheet(context),
            icon: const Icon(Icons.info_outline, color: MercatoColors.gold),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Center(
                child: SizedBox(
                  height: 130,
                  child: Image.asset(
                    'assets/images/games/billion.webp',
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.gavel_rounded,
                      size: 80,
                      color: MercatoColors.gold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'صعوبة الخصم (AI) والميزانية',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final entry in const [
                    (eng.AiDifficulty.easy, 'سهل'),
                    (eng.AiDifficulty.normal, 'عادي'),
                    (eng.AiDifficulty.hard, 'صعب'),
                    (eng.AiDifficulty.legend, 'أسطوري'),
                  ])
                    ChoiceChip(
                      label: Text(entry.$2),
                      selected: _difficulty == entry.$1,
                      onSelected: (_) => setState(() => _difficulty = entry.$1),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  ChoiceChip(
                    label: const Text('مزاد المليار (1000M)'),
                    selected: !_classicBudget,
                    onSelected: (_) => setState(() => _classicBudget = false),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: const Text('كلاسيكي (100M)'),
                    selected: _classicBudget,
                    onSelected: (_) => setState(() => _classicBudget = true),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'اختر اللاعبين',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 145,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _pools.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (context, i) {
                    final pool = _pools[i];
                    final selected = i == _selectedPoolIndex;
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => setState(() => _selectedPoolIndex = i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 112,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: selected
                                ? MercatoColors.gold
                                : MercatoColors.borderSubtle,
                            width: selected ? 2.2 : 1,
                          ),
                          color: MercatoColors.bgCard,
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.asset(
                                pool.bannerAsset,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
                                  color: MercatoColors.bgElevated,
                                ),
                              ),
                              Container(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.transparent,
                                      Colors.black.withOpacity(0.85),
                                    ],
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.bottomCenter,
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Text(
                                    pool.titleAr,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: selected
                                          ? MercatoColors.gold
                                          : Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 22),
              if (_loading)
                const Center(child: CircularProgressIndicator())
              else ...[
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: MercatoColors.info,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _openOnlineDialog,
                        icon: const Icon(Icons.bolt),
                        label: const Text(
                          'العب أونلاين',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFB91C1C),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 15),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () => _startMatch(MatchOpponentType.ai),
                        icon: const Icon(Icons.smart_toy_outlined),
                        label: const Text(
                          'العب ضد AI',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: MercatoColors.goldDark,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => _startMatch(MatchOpponentType.passAndPlay),
                  icon: const Icon(Icons.group_outlined),
                  label: const Text(
                    'جهاز واحد',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: MercatoColors.pitchGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () => showHowToPlaySheet(context),
                  icon: const Icon(Icons.school_outlined),
                  label: const Text(
                    'اتعلم اللعبة',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
