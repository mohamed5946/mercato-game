import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/theme/mercato_theme.dart';
import '../domain/auction_card.dart';
import '../domain/auction_engine.dart';
import '../domain/auction_state.dart';
import 'pre_match_tactics_screen.dart';
import 'squad_placement_screen.dart';
import 'widgets/mercato_player_card.dart';

enum _PlatformStage {
  showingFeatured,
  featuredFlyingOut,
  hiddenDroppingAndSpinning,
  hiddenRevealed,
  hiddenFlyingOut,
}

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

class _AuctionTableScreenState extends State<AuctionTableScreen>
    with SingleTickerProviderStateMixin {
  late AuctionState _state;
  int _draftBidM = 1;
  int _secondsLeft = 20; // Mandatory 20s renewable timer (from AuctionConfig)
  Timer? _timer;
  _PlatformStage _platformStage = _PlatformStage.showingFeatured;
  late final AnimationController _spinCtrl;

  @override
  void initState() {
    super.initState();
    _spinCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _state = widget.engine.startMatch(
      opponentType: widget.opponentType,
      opponentName: widget.opponentType == MatchOpponentType.ai
          ? 'الكمبيوتر'
          : 'اللاعب 2',
    );
    _secondsLeft = widget.engine.turnSeconds;
    _draftBidM = 1;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _spinCtrl.dispose();
    super.dispose();
  }

  void _resetTurnTimer() {
    _timer?.cancel();
    setState(() => _secondsLeft = widget.engine.turnSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _state.phase != RoundPhase.bidding) {
        t.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        t.cancel();
        if (_state.isPlayersTurn) {
          _onFold();
        }
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  void _beginMatch() {
    setState(() {
      _state = widget.engine.beginBidding(_state);
      _draftBidM = 1;
      _platformStage = _PlatformStage.showingFeatured;
    });
    _resetTurnTimer();
  }

  void _adjustBid(int delta) {
    if (!_state.isPlayersTurn) return;
    final minBid = widget.engine.minNextBid();
    final maxBid = widget.engine.maxPlayerBid();
    if (maxBid < minBid) return;
    setState(() {
      _draftBidM = (_draftBidM + delta).clamp(minBid, maxBid);
    });
  }

  void _onSubmitBid() {
    if (!_state.isPlayersTurn || _state.phase != RoundPhase.bidding) return;
    final locked = widget.engine.submitPlayerBidLocked(_state, _draftBidM);
    setState(() {
      _state = locked;
    });

    if (locked.phase == RoundPhase.roundTransition) {
      _runFiveStepTransition(locked);
      return;
    }

    // Reset 15s timer for opponent's turn
    _resetTurnTimer();

    if (locked.opponentType == MatchOpponentType.ai) {
      Future<void>.delayed(const Duration(milliseconds: 850), () {
        if (!mounted || _state.phase != RoundPhase.bidding) return;
        final afterAi = widget.engine.runAiResponse(_state);
        _applyEngineState(afterAi);
      });
    }
  }

  void _onFold() {
    if (!_state.isPlayersTurn || _state.phase != RoundPhase.bidding) return;
    final next = widget.engine.foldPlayer(_state);
    _applyEngineState(next);
  }

  Future<void> _onUseCard(AuctionCard card) async {
    if (card.used) return;
    if (card.type == ActionCardType.legendPlayer) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('كارت التبديل يُستخدم قبل المحاكاة بعد الجولة 20.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (card.type == ActionCardType.secretBid) {
      await _openSecretBidDialog(card);
      return;
    }
    if (card.type == ActionCardType.releaseClause) {
      await _openReleaseClauseDialog(card);
      return;
    }
    final next = widget.engine.useActionCard(_state, card.id);
    _applyEngineState(next);
  }

  Future<void> _openSecretBidDialog(AuctionCard card) async {
    _timer?.cancel();
    int offer = 0; // Confirmed rule: 0M allowed
    int secondsLeft = widget.engine.secretBidSeconds; // 15s
    Timer? secretTimer;

    final submitted = await showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) {
          secretTimer ??= Timer.periodic(const Duration(seconds: 1), (t) {
            if (secondsLeft <= 1) {
              t.cancel();
              if (Navigator.of(ctx).canPop()) {
                Navigator.of(ctx).pop(-1); // Timeout = no submission (loses)
              }
            } else {
              setDlgState(() => secondsLeft--);
            }
          });
          return AlertDialog(
            backgroundColor: MercatoColors.bgCard,
            title: Text('Secret Bid • $secondsLeft ثانية'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'أرسل عرضك السري النهائي (مسموح 0M، والتعادل يعيد الاختيار):',
                  style: TextStyle(fontSize: 12, color: MercatoColors.textSecondary),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _stepBtn('-10', () => setDlgState(() => offer = (offer - 10).clamp(0, _state.playerBudgetM))),
                    _stepBtn('-1', () => setDlgState(() => offer = (offer - 1).clamp(0, _state.playerBudgetM))),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        '${offer}M',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: MercatoColors.gold,
                        ),
                      ),
                    ),
                    _stepBtn('+1', () => setDlgState(() => offer = (offer + 1).clamp(0, _state.playerBudgetM))),
                    _stepBtn('+10', () => setDlgState(() => offer = (offer + 10).clamp(0, _state.playerBudgetM))),
                  ],
                ),
              ],
            ),
            actions: [
              FilledButton(
                onPressed: () {
                  secretTimer?.cancel();
                  Navigator.of(ctx).pop(offer);
                },
                child: Text('إرسال ${offer}M'),
              ),
            ],
          );
        },
      ),
    );
    secretTimer?.cancel();
    if (!mounted) return;
    if (submitted == null || submitted < 0) {
      _applyEngineState(widget.engine.foldPlayer(_state));
      return;
    }
    final next = widget.engine.useActionCard(
      _state,
      card.id,
      secretBidPlayerM: submitted,
    );
    _applyEngineState(next);
  }

  Future<void> _openReleaseClauseDialog(AuctionCard card) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MercatoColors.bgCard,
        title: const Text('الشرط الجزائي (Release Clause)'),
        content: const Text(
          'تقبل تشتري لاعب المزاد فورًا بسعر الشرط الجزائي؟ الرفض يستهلك الكارت.',
          style: TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('رفض'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('قبول وشراء فوري'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (accepted == true) {
      _applyEngineState(widget.engine.useActionCard(_state, card.id));
    } else if (accepted == false) {
      _applyEngineState(
        widget.engine.consumeCardWithoutEffect(
          _state,
          card.id,
          banner: 'تم رفض الشرط الجزائي واستهلاك الكارت.',
        ),
      );
    }
  }

  void _onSellReserve() {
    final next = widget.engine.sellReservePlayer(_state);
    _applyEngineState(next);
  }

  void _applyEngineState(AuctionState next) {
    _timer?.cancel();
    final minBid = widget.engine.minNextBid();
    final maxBid = widget.engine.maxPlayerBid();
    setState(() {
      _state = next;
      _draftBidM = maxBid >= minBid ? minBid : maxBid.clamp(0, 2000);
    });

    if (next.phase == RoundPhase.roundTransition) {
      _runFiveStepTransition(next);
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
      setState(() => _platformStage = _PlatformStage.showingFeatured);
      _resetTurnTimer();
    }
  }

  /// Exact mandatory 5-step single-platform animation on AUC-PLATFORM:
  /// 1. Featured card on AUC-PLATFORM
  /// 2. Featured card flies off platform to winner
  /// 3. FRM-HIDDEN drops from above onto SAME platform and spins
  /// 4. Hidden player reveals with its true tier frame (FRM-LEG / FRM-GLD / etc.)
  /// 5. Hidden card flies off platform to its new owner -> open Squad Placement
  Future<void> _runFiveStepTransition(AuctionState resolved) async {
    _timer?.cancel();

    // Step 2: Featured flies to winner
    setState(() => _platformStage = _PlatformStage.featuredFlyingOut);
    await Future<void>.delayed(const Duration(milliseconds: 520));
    if (!mounted) return;

    // Step 3: FRM-HIDDEN drops onto SAME platform & spins
    setState(() => _platformStage = _PlatformStage.hiddenDroppingAndSpinning);
    _spinCtrl.repeat();
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    if (!mounted) return;

    // Step 4: Reveal real hidden player with its true tier frame
    _spinCtrl.stop();
    _spinCtrl.value = 0;
    setState(() => _platformStage = _PlatformStage.hiddenRevealed);
    await Future<void>.delayed(const Duration(milliseconds: 950));
    if (!mounted) return;

    // Step 5: Hidden card flies to folder/new owner
    setState(() => _platformStage = _PlatformStage.hiddenFlyingOut);
    await Future<void>.delayed(const Duration(milliseconds: 480));
    if (!mounted) return;

    final toPlace = widget.engine.completeRoundTransition(resolved);
    setState(() => _state = toPlace);

    final slotId = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => SquadPlacementScreen(state: toPlace),
      ),
    );
    if (!mounted) return;
    final chosenSlot = slotId ??
        toPlace.playerSquad
            .availableSlotsFor(toPlace.pendingPlayerToPlace!.player.group)
            .first
            .id;
    final nextRoundState = widget.engine.placePlayerInSlot(toPlace, chosenSlot);
    _applyEngineState(nextRoundState);
  }

  String _auctioneerAsset(AuctioneerPose pose) => switch (pose) {
        AuctioneerPose.idle => 'assets/images/auction/AUC-AUCTIONEER-IDLE.webp',
        AuctioneerPose.point => 'assets/images/auction/AUC-AUCTIONEER-POINT.webp',
        AuctioneerPose.raise => 'assets/images/auction/AUC-AUCTIONEER-RAISE.webp',
        AuctioneerPose.strike => 'assets/images/auction/AUC-AUCTIONEER-STRIKE.webp',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0D14),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // LAYER 1: AUC-BG (Golden room + black-and-gold oval table)
                Positioned.fill(
                  child: Image.asset(
                    'assets/images/auction/AUC-BG.png',
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      color: const Color(0xFF1A140A),
                    ),
                  ),
                ),

                // LAYER 2: Auctioneer on AUC-CHAIR-AUCTIONEER + Opponent left
                Positioned(
                  top: 155,
                  left: 0,
                  right: 0,
                  height: 220,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Auctioneer chair + 4-frame auctioneer
                      Positioned(
                        top: 12,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Image.asset(
                              'assets/images/auction/AUC-CHAIR-AUCTIONEER.webp',
                              height: 150,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                            ),
                            Image.asset(
                              _auctioneerAsset(_state.auctioneerPose),
                              height: 155,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      ),
                      // Auctioneer speech bubble
                      Positioned(
                        top: 0,
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 260),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.94),
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: const [
                              BoxShadow(color: Colors.black38, blurRadius: 8),
                            ],
                          ),
                          child: Text(
                            _state.auctioneerSpeech,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Color(0xFF111827),
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                      // Opponent on the left (IDLE / BIDDING)
                      Positioned(
                        left: 10,
                        bottom: 0,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          child: Image.asset(
                            _state.opponentBiddingPose
                                ? 'assets/images/auction/AUC-OPP-BIDDING.webp'
                                : 'assets/images/auction/AUC-OPP-IDLE.webp',
                            key: ValueKey<bool>(_state.opponentBiddingPose),
                            height: 165,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // LAYER 3: Single AUC-PLATFORM on right of table + 5-step animated card
                Positioned(
                  top: 290,
                  right: 18,
                  width: 195,
                  height: 290,
                  child: _buildSingleAuctionPlatform(),
                ),

                // Golden Hidden / Hidden Reveal private preview (owner only!)
                if (_state.hiddenRevealedToPlayer &&
                    _state.phase == RoundPhase.bidding &&
                    _state.hiddenPlayer != null)
                  Positioned(
                    top: 330,
                    left: 16,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.75),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: MercatoColors.gold),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'المخفي (لك وحدك)',
                            style: TextStyle(
                              color: MercatoColors.gold,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 4),
                          MercatoPlayerCard(
                            player: _state.hiddenPlayer!,
                            width: 92,
                          ),
                        ],
                      ),
                    ),
                  ),

                // LAYER 4: Player from behind at bottom (AUC-CHAIR-ME + AUC-ME-BACK + HANDS)
                Positioned(
                  bottom: 112,
                  left: 0,
                  right: 0,
                  height: 150,
                  child: IgnorePointer(
                    child: Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        Image.asset(
                          'assets/images/auction/AUC-CHAIR-ME.webp',
                          height: 135,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                        ),
                        Image.asset(
                          'assets/images/auction/AUC-ME-BACK.webp',
                          height: 135,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                        ),
                        Positioned(
                          bottom: 14,
                          child: Image.asset(
                            _state.playerHandsBidding
                                ? 'assets/images/auction/AUC-HANDS-BIDDING.webp'
                                : 'assets/images/auction/AUC-HANDS-REST.webp',
                            height: 68,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // LAYER 5: Top HUD + 6 Cards bar + Bidding controls
                Column(
                  children: [
                    _buildTopHud(),
                    _buildSixCardsBar(),
                    if (_state.lastEventBanner != null) _buildBanner(),
                    const Spacer(),
                    _buildBiddingPanel(),
                    const SizedBox(height: 8),
                  ],
                ),

                if (_state.phase == RoundPhase.introCards)
                  _buildIntroCardsModal(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSingleAuctionPlatform() {
    Widget cardWidget;
    Offset targetOffset = Offset.zero;
    double targetOpacity = 1.0;

    if (_state.roundKind == RoundKind.player && _state.featuredPlayer != null) {
      switch (_platformStage) {
        case _PlatformStage.showingFeatured:
          cardWidget = MercatoPlayerCard(
            player: _state.featuredPlayer!,
            width: 150,
          );
        case _PlatformStage.featuredFlyingOut:
          cardWidget = MercatoPlayerCard(
            player: _state.featuredPlayer!,
            width: 150,
          );
          targetOffset = _state.playerWonLastRound
              ? const Offset(-0.5, 1.3)
              : const Offset(-1.5, -0.7);
          targetOpacity = 0.0;
        case _PlatformStage.hiddenDroppingAndSpinning:
          cardWidget = AnimatedBuilder(
            animation: _spinCtrl,
            builder: (_, child) => Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.0015)
                ..rotateY(_spinCtrl.value * 2 * math.pi),
              child: child,
            ),
            child: const MercatoHiddenCard(width: 150),
          );
        case _PlatformStage.hiddenRevealed:
          cardWidget = MercatoPlayerCard(
            player: _state.hiddenPlayer!,
            width: 150,
          );
        case _PlatformStage.hiddenFlyingOut:
          cardWidget = MercatoPlayerCard(
            player: _state.hiddenPlayer!,
            width: 150,
          );
          targetOffset = _state.playerWonLastRound
              ? const Offset(-1.5, -0.7) // Opponent lost -> gets hidden
              : const Offset(-0.5, 1.3); // Player lost -> gets hidden
          targetOpacity = 0.0;
      }
    } else if (_state.roundKind == RoundKind.manager &&
        _state.featuredManager != null) {
      final m = _state.featuredManager!;
      cardWidget = _simpleEntityCard(
        title: m.nameEn,
        subtitle: m.nameAr,
        badge: 'المدرب • المستوى ${m.level}',
        assetPath: m.assetPath,
      );
    } else if (_state.roundKind == RoundKind.club &&
        _state.featuredClub != null) {
      final c = _state.featuredClub!;
      cardWidget = _simpleEntityCard(
        title: c.nameEn,
        subtitle: c.nameAr,
        badge: 'النادي • المستوى ${c.level}',
        assetPath: c.assetPath,
      );
    } else {
      cardWidget = const SizedBox.shrink();
    }

    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        // The single AUC-PLATFORM pedestal
        Positioned(
          bottom: 0,
          child: Image.asset(
            'assets/images/auction/AUC-PLATFORM.webp',
            width: 185,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Container(
              width: 160,
              height: 36,
              decoration: BoxDecoration(
                color: MercatoColors.goldDark.withOpacity(0.5),
                borderRadius: BorderRadius.circular(30),
              ),
            ),
          ),
        ),
        // Card mounted on the same AUC-PLATFORM
        Positioned(
          bottom: 34,
          child: AnimatedSlide(
            duration: const Duration(milliseconds: 450),
            curve: Curves.easeInOutCubic,
            offset: targetOffset,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 360),
              opacity: targetOpacity,
              child: cardWidget,
            ),
          ),
        ),
      ],
    );
  }

  Widget _simpleEntityCard({
    required String title,
    required String subtitle,
    required String badge,
    required String assetPath,
  }) {
    return Container(
      width: 155,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: MercatoColors.bgCard.withOpacity(0.95),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: MercatoColors.gold, width: 2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            badge,
            style: const TextStyle(
              color: MercatoColors.gold,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 110,
            child: Image.asset(
              assetPath,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) =>
                  const Icon(Icons.shield, size: 60, color: MercatoColors.gold),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
          ),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: MercatoColors.textSecondary,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopHud() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _budgetBox(
                  name: _state.opponentBankrupt
                      ? '${_state.opponentName} • مفلس'
                      : _state.opponentName,
                  budgetM: _state.opponentBudgetM,
                  accent: MercatoColors.danger,
                ),
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 8),
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: MercatoColors.bgCard.withOpacity(0.92),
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
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              Expanded(
                child: _budgetBox(
                  name: _state.playerBankrupt
                      ? '${_state.playerName} • مفلس'
                      : _state.playerName,
                  budgetM: _state.playerBudgetM,
                  accent: MercatoColors.pitchBright,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.68),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: MercatoColors.gold.withOpacity(0.6)),
            ),
            child: Text(
              'الجولة ${_state.round} / 20 • ${_state.roundTargetLabel} • أعلى عرض: €${_state.currentBidM}M',
              style: const TextStyle(
                color: MercatoColors.gold,
                fontSize: 11,
                fontWeight: FontWeight.w800,
              ),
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.75),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withOpacity(0.65)),
      ),
      child: Column(
        children: [
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: MercatoColors.textSecondary,
            ),
          ),
          Text(
            '${budgetM}M',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: MercatoColors.gold,
            ),
          ),
        ],
      ),
    );
  }

  /// 6 cards bar: 2 swap players + 4 Mercato action cards (POW-01..16, NO OVR or stars on action cards).
  Widget _buildSixCardsBar() {
    return SizedBox(
      height: 74,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        scrollDirection: Axis.horizontal,
        itemCount: _state.playerCards.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (context, i) {
          final card = _state.playerCards[i];
          return Opacity(
            opacity: card.used ? 0.32 : 1.0,
            child: InkWell(
              onTap: card.used ? null : () => _onUseCard(card),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                width: 66,
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.72),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: card.type == ActionCardType.legendPlayer
                        ? MercatoColors.gold
                        : MercatoColors.info.withOpacity(0.7),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Expanded(
                      child: card.imageAsset != null
                          ? Image.asset(
                              card.imageAsset!,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const Icon(
                                Icons.auto_awesome,
                                color: MercatoColors.gold,
                                size: 22,
                              ),
                            )
                          : (card.legendPlayer != null
                              ? Image.asset(
                                  card.legendPlayer!.assetPath,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.person,
                                    color: MercatoColors.gold,
                                  ),
                                )
                              : const Icon(Icons.star, color: MercatoColors.gold)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      card.legendPlayer != null
                          ? card.legendPlayer!.position
                          : card.titleAr,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9,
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
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.78),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: MercatoColors.gold.withOpacity(0.5)),
      ),
      child: Text(
        _state.lastEventBanner!,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }

  /// Bidding controls: +1/+5/+10 and -1/-5/-10 + single-turn Confirm (✓) + Fold.
  Widget _buildBiddingPanel() {
    final minBid = widget.engine.minNextBid();
    final maxBid = widget.engine.maxPlayerBid();
    final canAct = _state.isPlayersTurn &&
        _state.phase == RoundPhase.bidding &&
        maxBid >= minBid;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.82),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: MercatoColors.gold.withOpacity(0.45)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_state.canSellReservePlayer) ...[
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: MercatoColors.gold,
                  side: const BorderSide(color: MercatoColors.gold),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                ),
                onPressed: _onSellReserve,
                icon: const Icon(Icons.sell_rounded, size: 16),
                label: const Text(
                  'بيع لاعب احتياطي (استرداد 50% من سعره)',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(height: 6),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _stepBtn('-10', canAct ? () => _adjustBid(-10) : null),
              _stepBtn('-5', canAct ? () => _adjustBid(-5) : null),
              _stepBtn('-1', canAct ? () => _adjustBid(-1) : null),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 6),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: MercatoColors.bgCard,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: MercatoColors.gold, width: 1.6),
                ),
                child: Text(
                  '€${_draftBidM}M',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: MercatoColors.gold,
                  ),
                ),
              ),
              _stepBtn('+1', canAct ? () => _adjustBid(1) : null),
              _stepBtn('+5', canAct ? () => _adjustBid(5) : null),
              _stepBtn('+10', canAct ? () => _adjustBid(10) : null),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: MercatoColors.pitchGreen,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.grey.shade800,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: canAct ? _onSubmitBid : null,
                  icon: const Icon(Icons.check_rounded, size: 20),
                  label: Text(
                    canAct ? 'تأكيد €${_draftBidM}M' : 'بانتظار رد الخصم...',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: MercatoColors.danger,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.grey.shade800,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: canAct ? _onFold : null,
                  icon: const Icon(Icons.exit_to_app_rounded, size: 20),
                  label: const Text(
                    'انسحاب (المخفي)',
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

  Widget _stepBtn(String label, VoidCallback? onPressed) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: const BorderSide(color: MercatoColors.borderSubtle),
          minimumSize: const Size(38, 34),
          padding: EdgeInsets.zero,
        ),
        onPressed: onPressed,
        child: Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }

  Widget _buildIntroCardsModal() {
    return Container(
      color: Colors.black.withOpacity(0.86),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(18),
      child: Container(
        padding: const EdgeInsets.all(16),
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
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: MercatoColors.gold,
              ),
            ),
            const SizedBox(height: 10),
            ..._state.playerCards.asMap().entries.map(
                  (e) => Container(
                    margin: const EdgeInsets.only(bottom: 7),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: MercatoColors.bgElevated,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        if (e.value.imageAsset != null)
                          Image.asset(
                            e.value.imageAsset!,
                            width: 34,
                            height: 34,
                            fit: BoxFit.contain,
                          )
                        else
                          const Icon(Icons.star, color: MercatoColors.gold, size: 28),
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
            const SizedBox(height: 10),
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
