import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/theme/mercato_theme.dart';
import '../domain/auction_card.dart';
import '../domain/auction_engine.dart';
import '../domain/auction_state.dart';
import 'pre_match_tactics_screen.dart';
import 'squad_placement_screen.dart';

class AuctionTableScreen extends StatefulWidget {
  final AuctionEngine engine;
  final MatchOpponentType opponentType;

  const AuctionTableScreen({
    super.key,
    required this.engine,
    required this.opponentType,
  });

  @override
  State<AuctionTableScreen> createState() => _AuctionTableScreenState();
}

class _AuctionTableScreenState extends State<AuctionTableScreen> {
  late AuctionState _state;
  int _draftBidM = 1;
  int _secondsLeft = 20;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _state = widget.engine.startMatch(
      opponentType: widget.opponentType,
      opponentName: widget.opponentType == MatchOpponentType.ai
          ? 'الكمبيوتر'
          : 'اللاعب 2',
    );
    _draftBidM = 1;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTurnTimer() {
    _timer?.cancel();
    _secondsLeft = 20;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_state.phase != RoundPhase.bidding) {
        t.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        t.cancel();
        _onFold();
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  void _beginMatch() {
    setState(() {
      _state = widget.engine.beginBidding(_state);
      _draftBidM = 1;
    });
    _startTurnTimer();
  }

  void _adjustBid(int delta) {
    final minBid = _state.highestBidderIsPlayer == null
        ? 1
        : _state.currentBidM + 1;
    final maxBid = _state.playerBudgetM.clamp(1, 2000);
    setState(() {
      _draftBidM = (_draftBidM + delta).clamp(minBid, maxBid);
    });
  }

  void _onSubmitBid() {
    final minBid = _state.highestBidderIsPlayer == null
        ? 1
        : _state.currentBidM + 1;
    if (_state.playerBudgetM < minBid) {
      _onFold();
      return;
    }
    final bidToSend = _draftBidM.clamp(minBid, _state.playerBudgetM);
    final next = widget.engine.submitPlayerBid(_state, bidToSend);
    _handleStateTransition(next);
  }

  void _onFold() {
    final next = widget.engine.foldPlayer(_state);
    _handleStateTransition(next);
  }

  void _onUseCard(AuctionCard card) {
    if (card.used) return;
    if (card.type == ActionCardType.legendPlayer) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('كارت الأسطورة يُستخدم قبل المحاكاة بعد الجولة 20.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final next = widget.engine.useActionCard(_state, card.id);
    _handleStateTransition(next);
  }

  Future<void> _handleStateTransition(AuctionState next) async {
    _timer?.cancel();
    setState(() {
      _state = next;
      _draftBidM = (next.currentBidM + 1).clamp(1, next.playerBudgetM.clamp(1, 2000));
    });

    if (next.phase == RoundPhase.placePlayer && next.pendingPlayerToPlace != null) {
      final slotId = await Navigator.of(context).push<String>(
        MaterialPageRoute<String>(
          builder: (_) => SquadPlacementScreen(state: next),
        ),
      );
      if (!mounted) return;
      final chosenSlot = slotId ??
          next.playerSquad
              .availableSlotsFor(next.pendingPlayerToPlace!.player.group)
              .first
              .id;
      final afterPlace = widget.engine.placePlayerInSlot(next, chosenSlot);
      _handleStateTransition(afterPlace);
      return;
    }

    if (next.phase == RoundPhase.preMatchCardsAndTactics) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => PreMatchTacticsScreen(
            engine: widget.engine,
            initialState: next,
          ),
        ),
      );
      return;
    }

    if (next.phase == RoundPhase.bidding) {
      _startTurnTimer();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.center,
            radius: 1.1,
            colors: [Color(0xFF282012), Color(0xFF0A0D14)],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Stack(
                children: [
                  Column(
                    children: [
                      _buildScoreboardBar(),
                      _buildRoundPill(),
                      _buildSixCardsRow(),
                      if (_state.lastEventBanner != null) _buildBanner(),
                      Expanded(child: _buildAuctionCenter()),
                      _buildBidControls(),
                      const SizedBox(height: 12),
                    ],
                  ),
                  if (_state.phase == RoundPhase.introCards) _buildIntroCardsModal(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildScoreboardBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Row(
        children: [
          Expanded(
            child: _budgetBox(
              name: _state.opponentName,
              budgetM: _state.opponentBudgetM,
              accent: MercatoColors.danger,
            ),
          ),
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 10),
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: MercatoColors.bgCard,
              border: Border.all(
                color: _secondsLeft <= 5
                    ? MercatoColors.danger
                    : MercatoColors.gold,
                width: 2.2,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              '$_secondsLeft',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
          ),
          Expanded(
            child: _budgetBox(
              name: _state.playerName,
              budgetM: _state.playerBudgetM,
              accent: MercatoColors.pitchBright,
            ),
          ),
        ],
      ),
    );
  }

  Widget _budgetBox({
    required String name,
    required int budgetM,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: MercatoColors.bgCard.withOpacity(0.92),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withOpacity(0.55)),
      ),
      child: Column(
        children: [
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: MercatoColors.textSecondary),
          ),
          Text(
            '${budgetM}M',
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: MercatoColors.gold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoundPill() {
    final kindLabel = switch (_state.roundKind) {
      RoundKind.player => 'مزاد لاعب',
      RoundKind.manager => 'مزاد المدربين',
      RoundKind.club => 'مزاد النادي',
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: MercatoColors.gold.withOpacity(0.16),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: MercatoColors.gold.withOpacity(0.5)),
      ),
      child: Text(
        'الجولة ${_state.round} / 20 • $kindLabel',
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: MercatoColors.gold,
        ),
      ),
    );
  }

  Widget _buildSixCardsRow() {
    return SizedBox(
      height: 76,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        scrollDirection: Axis.horizontal,
        itemCount: _state.playerCards.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final card = _state.playerCards[i];
          return Opacity(
            opacity: card.used ? 0.35 : 1.0,
            child: InkWell(
              onTap: card.used ? null : () => _onUseCard(card),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: 92,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: MercatoColors.bgElevated,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: card.type == ActionCardType.legendPlayer
                        ? MercatoColors.gold
                        : MercatoColors.info.withOpacity(0.6),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      card.type == ActionCardType.legendPlayer
                          ? Icons.star_rounded
                          : Icons.auto_awesome,
                      color: MercatoColors.gold,
                      size: 18,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      card.titleAr,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildBanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: MercatoColors.bgCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MercatoColors.gold.withOpacity(0.4)),
      ),
      child: Text(
        _state.lastEventBanner!,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildAuctionCenter() {
    String title = '';
    String subtitle = '';
    String? imgPath;
    String badge = '';

    if (_state.roundKind == RoundKind.player && _state.featuredPlayer != null) {
      final p = _state.featuredPlayer!;
      title = p.nameEn;
      subtitle = p.nameAr;
      imgPath = p.assetPath;
      badge = '${p.ovr} • ${p.position}';
    } else if (_state.roundKind == RoundKind.manager && _state.featuredManager != null) {
      final m = _state.featuredManager!;
      title = m.nameEn;
      subtitle = m.nameAr;
      imgPath = m.assetPath;
      badge = 'المستوى ${m.level} ★';
    } else if (_state.roundKind == RoundKind.club && _state.featuredClub != null) {
      final c = _state.featuredClub!;
      title = c.nameEn;
      subtitle = c.nameAr;
      imgPath = c.assetPath;
      badge = 'المستوى ${c.level} ★';
    }

    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 210,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF1E3A8A), Color(0xFF0F172A)],
                ),
                border: Border.all(color: MercatoColors.gold, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: MercatoColors.gold.withOpacity(0.22),
                    blurRadius: 24,
                  ),
                ],
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: MercatoColors.gold,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      badge,
                      style: const TextStyle(
                        color: MercatoColors.bgDark,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 120,
                    child: imgPath == null
                        ? const Icon(Icons.person, size: 70, color: Colors.white54)
                        : Image.asset(
                            imgPath,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.sports_soccer,
                              size: 64,
                              color: MercatoColors.gold,
                            ),
                          ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: MercatoColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            if (_state.hiddenRevealedToPlayer && _state.hiddenPlayer != null) ...[
              const SizedBox(height: 8),
              Text(
                'اللاعب الخفي المكشوف: ${_state.hiddenPlayer!.nameEn} (${_state.hiddenPlayer!.ovr})',
                style: const TextStyle(
                  color: MercatoColors.gold,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Text(
              'أعلى عرض حالي: €${_state.currentBidM}M',
              style: const TextStyle(
                color: MercatoColors.textSecondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBidControls() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _stepBtn('-10', () => _adjustBid(-10)),
              _stepBtn('-5', () => _adjustBid(-5)),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 10),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                decoration: BoxDecoration(
                  color: MercatoColors.bgCard,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: MercatoColors.gold, width: 1.8),
                ),
                child: Text(
                  '€${_draftBidM}M',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: MercatoColors.gold,
                  ),
                ),
              ),
              _stepBtn('+5', () => _adjustBid(5)),
              _stepBtn('+10', () => _adjustBid(10)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: MercatoColors.pitchGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _onSubmitBid,
                  icon: const Icon(Icons.check_rounded),
                  label: Text(
                    'زايد بـ €${_draftBidM}M',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: MercatoColors.danger,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _onFold,
                  icon: const Icon(Icons.skip_next_rounded),
                  label: const Text(
                    'تخطي (خد الخفي)',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stepBtn(String label, VoidCallback onPressed) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: const BorderSide(color: MercatoColors.borderSubtle),
          minimumSize: const Size(48, 42),
          padding: EdgeInsets.zero,
        ),
        onPressed: onPressed,
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
    );
  }

  Widget _buildIntroCardsModal() {
    return Container(
      color: Colors.black.withOpacity(0.84),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(20),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: MercatoColors.bgCard,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: MercatoColors.gold),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'كروتك الستة للماتش',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: MercatoColors.gold,
              ),
            ),
            const SizedBox(height: 12),
            ..._state.playerCards.asMap().entries.map(
                  (e) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: MercatoColors.bgElevated,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 12,
                          backgroundColor: MercatoColors.gold,
                          child: Text(
                            '${e.key + 1}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: MercatoColors.bgDark,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.value.titleAr,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                e.value.descriptionAr,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: MercatoColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: MercatoColors.gold,
                  foregroundColor: MercatoColors.bgDark,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _beginMatch,
                child: const Text(
                  'ابدأ المزاد',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
