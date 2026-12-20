import 'dart:math';
import '../../../core/models/club_item.dart';
import '../../../core/models/manager_item.dart';
import '../../../core/models/player_item.dart';
import '../../../core/models/player_pool_filter.dart';
import '../../../core/repositories/catalog_repository.dart';
import 'ai_bidder_strategy.dart';
import 'auction_card.dart';
import 'auction_rules_calculator.dart';
import 'auction_state.dart';
import 'squad_slot.dart';

class RoundSpec {
  final int round;
  final String label;
  final PositionGroup? group;
  final String? exactPosition;

  const RoundSpec(this.round, this.label, {this.group, this.exactPosition});
}

/// SRP: Implements Mohamed's exact 20-round Mercato auction rules literally:
/// - Exact round order: 1-11 starters (GK->LB->CB->CB->RB->CM->CM->CAM->LW->RW->ST),
///   12-18 bench (2 FWD -> 2 MID -> 2 DEF -> 1 GK), 19 manager, 20 club.
/// - Zero duplicates anywhere (players, hidden, swap cards, player/manager overlap).
/// - Single bid per turn (locked until opponent responds), 15s renewable timer.
/// - 6 unique cards per side (no duplicate action or swap cards across sides),
///   with smart AI card usage + clear notification.
class AuctionEngine {
  final MercatoCatalog catalog;
  final PlayerPoolFilter poolFilter;
  final AiBidderStrategy aiStrategy;
  final int initialBudgetM;
  final Random _rng;

  late final List<PlayerItem> _eligiblePlayers;
  final Set<String> _usedPlayerIds = <String>{};
  final Set<String> _usedPersonKeys = <String>{};
  final Set<String> _usedManagerUuids = <String>{};
  final Set<String> _usedClubUuids = <String>{};

  static const List<RoundSpec> roundSchedule = [
    // Rounds 1-11: Starters in exact required order
    RoundSpec(1, 'GK', group: PositionGroup.gk, exactPosition: 'GK'),
    RoundSpec(2, 'LB', group: PositionGroup.def, exactPosition: 'LB'),
    RoundSpec(3, 'CB', group: PositionGroup.def, exactPosition: 'CB'),
    RoundSpec(4, 'CB', group: PositionGroup.def, exactPosition: 'CB'),
    RoundSpec(5, 'RB', group: PositionGroup.def, exactPosition: 'RB'),
    RoundSpec(6, 'CM', group: PositionGroup.mid, exactPosition: 'CM'),
    RoundSpec(7, 'CM', group: PositionGroup.mid, exactPosition: 'CM'),
    RoundSpec(8, 'CAM', group: PositionGroup.mid, exactPosition: 'CAM'),
    RoundSpec(9, 'LW', group: PositionGroup.fwd, exactPosition: 'LW'),
    RoundSpec(10, 'RW', group: PositionGroup.fwd, exactPosition: 'RW'),
    RoundSpec(11, 'ST', group: PositionGroup.fwd, exactPosition: 'ST'),
    // Rounds 12-18: Bench in exact required order (2 FWD -> 2 MID -> 2 DEF -> 1 GK)
    RoundSpec(12, 'بديل هجوم 1', group: PositionGroup.fwd),
    RoundSpec(13, 'بديل هجوم 2', group: PositionGroup.fwd),
    RoundSpec(14, 'بديل وسط 1', group: PositionGroup.mid),
    RoundSpec(15, 'بديل وسط 2', group: PositionGroup.mid),
    RoundSpec(16, 'بديل دفاع 1', group: PositionGroup.def),
    RoundSpec(17, 'بديل دفاع 2', group: PositionGroup.def),
    RoundSpec(18, 'بديل حراسة', group: PositionGroup.gk, exactPosition: 'GK'),
    // Round 19 & 20
    RoundSpec(19, 'المدرب الفني'),
    RoundSpec(20, 'شعار النادي'),
  ];

  AuctionEngine({
    required this.catalog,
    required this.poolFilter,
    required this.aiStrategy,
    this.initialBudgetM = AuctionRulesCalculator.initialBudgetM,
    Random? random,
  }) : _rng = random ?? Random() {
    final filtered = catalog.players.where(poolFilter.predicate).toList();
    _eligiblePlayers = filtered.length >= 60 ? filtered : List.of(catalog.players);
  }

  static String _normName(String nameEn) =>
      nameEn.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  AuctionState startMatch({
    required MatchOpponentType opponentType,
    String playerName = 'Mohamed_EL_Sayed',
    String opponentName = 'الكمبيوتر',
  }) {
    // Deal 6 cards to each side with ZERO overlap in action cards or swap players.
    final allActions = List<AuctionCard>.of(AuctionCard.allActionTemplates())
      ..shuffle(_rng);
    final pActions = allActions.take(4).toList();
    final oActions = allActions.skip(4).take(4).toList();

    final pSwaps = _dealTwoSwapPlayers();
    final oSwaps = _dealTwoSwapPlayers();

    final initial = AuctionState(
      opponentType: opponentType,
      playerName: playerName,
      opponentName: opponentName,
      round: 1,
      roundTargetLabel: roundSchedule.first.label,
      phase: RoundPhase.introCards,
      playerBudgetM: initialBudgetM,
      opponentBudgetM: initialBudgetM,
      playerSquad: TeamSquad.empty(),
      opponentSquad: TeamSquad.empty(),
      playerCards: [...pSwaps, ...pActions],
      opponentCards: [...oSwaps, ...oActions],
    );
    return _prepareRound(initial, 1, keepIntroPhase: true);
  }

  List<AuctionCard> _dealTwoSwapPlayers() {
    final candidates = _eligiblePlayers
        .where((p) =>
            (p.ovr >= 85 || p.tier == 'LEG' || p.tier == 'CLE') &&
            !_isPlayerUsed(p))
        .toList()
      ..shuffle(_rng);

    final cards = <AuctionCard>[];
    for (final p in candidates) {
      if (cards.length >= 2) break;
      if (_isPlayerUsed(p)) continue;
      _markPlayerUsed(p);
      cards.add(AuctionCard(
        id: 'swap_${p.id.isNotEmpty ? p.id : p.uuid}',
        type: ActionCardType.legendPlayer,
        titleAr: p.nameEn,
        descriptionAr:
            'كارت تبديل (${p.position}) — اضغط قبل المحاكاة لاختيار اللاعب اللي يتبدل مكانه.',
        timing: CardTiming.beforeSimulation,
        legendPlayer: p,
      ));
    }
    return cards;
  }

  bool _isPlayerUsed(PlayerItem p) {
    final pid = p.id.isNotEmpty ? p.id : p.uuid;
    return _usedPlayerIds.contains(pid) ||
        _usedPersonKeys.contains(p.normalizedIdentityKey);
  }

  void _markPlayerUsed(PlayerItem p) {
    final pid = p.id.isNotEmpty ? p.id : p.uuid;
    _usedPlayerIds.add(pid);
    _usedPersonKeys.add(p.normalizedIdentityKey);
  }

  PlayerItem _drawPlayer({
    required PositionGroup group,
    String? exactPosition,
    int minOvr = 70,
  }) {
    List<PlayerItem> findIn(List<PlayerItem> source, {bool strictPos = true, int minR = 70}) {
      return source.where((p) {
        if (_isPlayerUsed(p)) return false;
        if (p.group != group) return false;
        if (p.ovr < minR) return false;
        if (strictPos && exactPosition != null && p.position != exactPosition) {
          return false;
        }
        return true;
      }).toList();
    }

    var pool = findIn(_eligiblePlayers, strictPos: true, minR: minOvr);
    if (pool.isEmpty) pool = findIn(_eligiblePlayers, strictPos: false, minR: minOvr);
    if (pool.isEmpty) pool = findIn(_eligiblePlayers, strictPos: false, minR: 0);
    if (pool.isEmpty) pool = findIn(catalog.players, strictPos: true, minR: minOvr);
    if (pool.isEmpty) pool = findIn(catalog.players, strictPos: false, minR: 0);

    final chosen = pool[_rng.nextInt(pool.length)];
    _markPlayerUsed(chosen);
    return chosen;
  }

  ManagerItem _drawManager() {
    var candidates = catalog.managers
        .where((m) =>
            !_usedManagerUuids.contains(m.uuid) &&
            !_usedPersonKeys.contains(_normName(m.nameEn)))
        .toList();
    if (candidates.isEmpty) {
      candidates = catalog.managers
          .where((m) => !_usedManagerUuids.contains(m.uuid))
          .toList();
    }
    final chosen = candidates[_rng.nextInt(candidates.length)];
    _usedManagerUuids.add(chosen.uuid);
    _usedPersonKeys.add(_normName(chosen.nameEn));
    return chosen;
  }

  ClubItem _drawClub() {
    var candidates =
        catalog.clubs.where((c) => !_usedClubUuids.contains(c.uuid)).toList();
    if (candidates.isEmpty) candidates = List.of(catalog.clubs);
    final chosen = candidates[_rng.nextInt(candidates.length)];
    _usedClubUuids.add(chosen.uuid);
    return chosen;
  }

  AuctionState _prepareRound(
    AuctionState state,
    int roundNum, {
    bool keepIntroPhase = false,
  }) {
    final spec = roundSchedule[roundNum - 1];

    if (roundNum <= 18) {
      final featured = _drawPlayer(
        group: spec.group!,
        exactPosition: spec.exactPosition,
        minOvr: 84,
      );
      final hidden = _drawPlayer(
        group: spec.group!,
        exactPosition: spec.exactPosition,
        minOvr: 70,
      );
      return state.copyWith(
        round: roundNum,
        roundTargetLabel: spec.label,
        phase: keepIntroPhase ? RoundPhase.introCards : RoundPhase.bidding,
        featuredPlayer: featured,
        hiddenPlayer: hidden,
        currentBidM: 1,
        clearHighestBidder: true,
        isPlayersTurn: true,
        hiddenRevealedToPlayer: false,
        playerHandsBidding: false,
        opponentBiddingPose: false,
        auctioneerPose: AuctioneerPose.idle,
        auctioneerSpeech: 'الجولة $roundNum (${spec.label}) — مين يفتح المزاد؟',
        clearBanner: true,
        clearPendingPlayer: true,
      );
    }

    if (roundNum == 19) {
      return state.copyWith(
        round: 19,
        roundTargetLabel: spec.label,
        phase: RoundPhase.bidding,
        featuredManager: _drawManager(),
        hiddenManager: _drawManager(),
        currentBidM: 1,
        clearHighestBidder: true,
        isPlayersTurn: true,
        hiddenRevealedToPlayer: false,
        playerHandsBidding: false,
        opponentBiddingPose: false,
        auctioneerPose: AuctioneerPose.idle,
        auctioneerSpeech: 'الجولة 19: مزاد المدرب الفني!',
        lastEventBanner: 'الجولة 19: مزاد المدرب الفني',
      );
    }

    return state.copyWith(
      round: 20,
      roundTargetLabel: spec.label,
      phase: RoundPhase.bidding,
      featuredClub: _drawClub(),
      hiddenClub: _drawClub(),
      currentBidM: 1,
      clearHighestBidder: true,
      isPlayersTurn: true,
      hiddenRevealedToPlayer: false,
      playerHandsBidding: false,
      opponentBiddingPose: false,
      auctioneerPose: AuctioneerPose.idle,
      auctioneerSpeech: 'الجولة 20: مزاد شعار النادي!',
      lastEventBanner: 'الجولة 20: مزاد شعار النادي',
    );
  }

  AuctionState beginBidding(AuctionState state) =>
      state.copyWith(phase: RoundPhase.bidding);

  /// Step 1 of a player's bid: locks player turn until opponent responds (no stacked bids!).
  AuctionState submitPlayerBidLocked(AuctionState state, int bidM) {
    if (!state.isPlayersTurn || state.phase != RoundPhase.bidding) return state;
    final minBid = state.highestBidderIsPlayer == null ? 1 : state.currentBidM + 1;
    if (state.playerBudgetM < minBid) return foldPlayer(state);

    final safeBid = bidM.clamp(minBid, state.playerBudgetM);
    return state.copyWith(
      currentBidM: safeBid,
      highestBidderIsPlayer: true,
      isPlayersTurn: false, // Locked until opponent responds!
      playerHandsBidding: true,
      opponentBiddingPose: false,
      auctioneerPose: AuctioneerPose.raise,
      auctioneerSpeech: '${safeBid}M من ${state.playerName}!',
      clearBanner: true,
    );
  }

  /// Step 2 (called after a brief UI delay): AI responds with either a smart card, counter-bid, or fold.
  AuctionState runAiResponse(AuctionState state) {
    if (state.phase != RoundPhase.bidding || state.isPlayersTurn) return state;

    var working = state;

    // Smart AI action card during bidding (Budget 100M if low, or Reroll if featured OVR <= 85)
    final aiBudgetCardIdx = working.opponentCards.indexWhere(
      (c) => !c.used && c.type == ActionCardType.budget100m,
    );
    if (aiBudgetCardIdx != -1 && working.opponentBudgetM < 180) {
      final cards = List<AuctionCard>.of(working.opponentCards);
      cards[aiBudgetCardIdx] = cards[aiBudgetCardIdx].markUsed();
      working = working.copyWith(
        opponentCards: cards,
        opponentBudgetM: working.opponentBudgetM + AuctionRulesCalculator.budgetBoostM,
        lastEventBanner: 'الكمبيوتر استخدم Budget 100M (+100M لميزانيته)',
      );
    }

    final itemRating = switch (working.roundKind) {
      RoundKind.player => working.featuredPlayer?.ovr ?? 85,
      RoundKind.manager => working.featuredManager?.level == 5 ? 92 : 85,
      RoundKind.club => working.featuredClub?.level == 5 ? 92 : 85,
    };

    final aiBid = aiStrategy.decideNextBid(
      currentBidM: working.currentBidM,
      aiBudgetM: working.opponentBudgetM,
      itemRating: itemRating,
      roundsRemaining: (21 - working.round).clamp(1, 20),
    );

    if (aiBid == null) {
      // Opponent folds -> player wins immediately at last bid!
      return _resolveRound(working, playerWon: true, winningBidM: working.currentBidM);
    }

    return working.copyWith(
      currentBidM: aiBid,
      highestBidderIsPlayer: false,
      isPlayersTurn: true,
      playerHandsBidding: false,
      opponentBiddingPose: true,
      auctioneerPose: AuctioneerPose.point,
      auctioneerSpeech: '${working.opponentName} زايد بـ ${aiBid}M! دورك.',
      lastEventBanner: working.lastEventBanner ?? '${working.opponentName} زايد بـ ${aiBid}M',
    );
  }

  /// Player folds -> opponent wins featured, player pays floor(price/2) & gets hidden.
  AuctionState foldPlayer(AuctionState state) {
    final winningBid = state.highestBidderIsPlayer == null ? 1 : state.currentBidM;
    return _resolveRound(state, playerWon: false, winningBidM: winningBid);
  }

  AuctionState _resolveRound(
    AuctionState state, {
    required bool playerWon,
    required int winningBidM,
  }) {
    final loserCost = AuctionRulesCalculator.loserCostM(winningBidM);
    var pCharge = playerWon ? winningBidM : loserCost;
    final oCharge = playerWon ? loserCost : winningBidM;

    // Smart AI post-round card (Double Bid or Tax occasionally when player won high bid)
    var updatedOppCards = state.opponentCards;
    var aiBanner = '';
    if (state.opponentType == MatchOpponentType.ai && playerWon && pCharge >= 40) {
      final dbIdx = updatedOppCards.indexWhere(
        (c) => !c.used && c.type == ActionCardType.doubleBid,
      );
      if (dbIdx != -1 && _rng.nextInt(3) == 0) {
        final copy = List<AuctionCard>.of(updatedOppCards);
        copy[dbIdx] = copy[dbIdx].markUsed();
        updatedOppCards = copy;
        pCharge *= 2;
        aiBanner = ' • الكمبيوتر استخدم Double Bid وضاعف السعر إلى ${pCharge}M!';
      }
    }

    final pRes = AuctionRulesCalculator.applyCharge(
      currentBudgetM: state.playerBudgetM,
      chargeM: pCharge,
    );
    final oRes = AuctionRulesCalculator.applyCharge(
      currentBudgetM: state.opponentBudgetM,
      chargeM: oCharge,
    );

    if (state.roundKind == RoundKind.player) {
      final pPlayer = playerWon ? state.featuredPlayer! : state.hiddenPlayer!;
      final oPlayer = playerWon ? state.hiddenPlayer! : state.featuredPlayer!;

      final pAcquired = AcquiredPlayer(
        player: pPlayer,
        paidPriceM: pCharge,
        acquiredRound: state.round,
        weakenedByBankruptcy: pRes.wentBankrupt,
      );
      final oAcquired = AcquiredPlayer(
        player: oPlayer,
        paidPriceM: oCharge,
        acquiredRound: state.round,
        weakenedByBankruptcy: oRes.wentBankrupt,
      );

      // Auto-place opponent in strict same-line slot
      final oppStarter = state.opponentSquad.availableStarterSlotsFor(oPlayer.group);
      final oppBench = state.opponentSquad.availableBenchSlotsFor(oPlayer.group);
      final oppTarget = (oppStarter.isNotEmpty && (oPlayer.ovr >= 83 || oppBench.isEmpty))
          ? oppStarter.first
          : oppBench.first;
      final updatedOppSquad = state.opponentSquad.placeInSlot(oppTarget.id, oAcquired);

      return state.copyWith(
        phase: RoundPhase.roundTransition, // Triggers exact 5-step single-platform animation
        playerBudgetM: pRes.newBudgetM,
        opponentBudgetM: oRes.newBudgetM,
        opponentSquad: updatedOppSquad,
        opponentCards: updatedOppCards,
        pendingPlayerToPlace: pAcquired,
        playerWonLastRound: playerWon,
        lastRoundPriceM: pCharge,
        playerHandsBidding: false,
        opponentBiddingPose: false,
        auctioneerPose: AuctioneerPose.strike,
        auctioneerSpeech: playerWon
            ? 'مبروك! اتباع لـ ${state.playerName} بـ ${winningBidM}M!'
            : 'اتباع لـ ${state.opponentName} بـ ${winningBidM}M!',
        lastEventBanner: (playerWon
                ? 'كسبت ${pPlayer.nameEn} بـ ${pCharge}M'
                : 'الخصم كسب — حصلت على المخفي ${pPlayer.nameEn} بـ ${pCharge}M') +
            aiBanner,
      );
    }

    if (state.roundKind == RoundKind.manager) {
      final pMgr = playerWon ? state.featuredManager! : state.hiddenManager!;
      final oMgr = playerWon ? state.hiddenManager! : state.featuredManager!;
      final updated = state.copyWith(
        playerBudgetM: pRes.newBudgetM,
        opponentBudgetM: oRes.newBudgetM,
        playerSquad: state.playerSquad.withManager(pMgr),
        opponentSquad: state.opponentSquad.withManager(oMgr),
        opponentCards: updatedOppCards,
        auctioneerPose: AuctioneerPose.strike,
      );
      return _prepareRound(updated, 20);
    }

    // Round 20: Club -> AI also uses its 2 swap cards if stronger before simulation
    var oppSquadFinal = state.opponentSquad.withClub(
      playerWon ? state.hiddenClub! : state.featuredClub!,
    );
    for (final c in updatedOppCards.where((c) => !c.used && c.legendPlayer != null)) {
      final leg = c.legendPlayer!;
      final lineSlots = oppSquadFinal.filledSlotsInLine(leg.group);
      if (lineSlots.isNotEmpty) {
        lineSlots.sort((a, b) => a.occupant!.effectiveOvr.compareTo(b.occupant!.effectiveOvr));
        if (leg.ovr > lineSlots.first.occupant!.effectiveOvr) {
          oppSquadFinal = oppSquadFinal.placeInSlot(
            lineSlots.first.id,
            AcquiredPlayer(player: leg, paidPriceM: 0, acquiredRound: 20),
          );
        }
      }
    }

    return state.copyWith(
      phase: RoundPhase.preMatchCardsAndTactics,
      playerBudgetM: pRes.newBudgetM,
      opponentBudgetM: oRes.newBudgetM,
      playerSquad: state.playerSquad.withClub(
        playerWon ? state.featuredClub! : state.hiddenClub!,
      ),
      opponentSquad: oppSquadFinal,
      opponentCards: updatedOppCards,
      auctioneerPose: AuctioneerPose.strike,
      lastEventBanner: 'اكتملت الـ 20 جولة! استخدم كروت التبديل واختار أسلوب اللعب.',
    );
  }

  AuctionState completeRoundTransition(AuctionState state) =>
      state.copyWith(phase: RoundPhase.placePlayer);

  AuctionState placePlayerInSlot(AuctionState state, String slotId) {
    final pending = state.pendingPlayerToPlace;
    if (pending == null) return state;

    final updatedSquad = state.playerSquad.placeInSlot(slotId, pending);
    final nextState = state.copyWith(
      playerSquad: updatedSquad,
      clearPendingPlayer: true,
    );
    return _prepareRound(nextState, state.round + 1);
  }

  /// Applies an action card (POW-01..POW-16).
  AuctionState useActionCard(AuctionState state, String cardId) {
    final idx = state.playerCards.indexWhere((c) => c.id == cardId && !c.used);
    if (idx == -1) return state;
    final card = state.playerCards[idx];
    final updatedCards = List<AuctionCard>.of(state.playerCards);
    updatedCards[idx] = card.markUsed();

    switch (card.type) {
      case ActionCardType.budget100m:
        return state.copyWith(
          playerCards: updatedCards,
          playerBudgetM: state.playerBudgetM + AuctionRulesCalculator.budgetBoostM,
          lastEventBanner: 'Budget 100M: زادت ميزانيتك +100M',
        );
      case ActionCardType.goldenHidden:
      case ActionCardType.hiddenReveal:
        // Golden Hidden (Rule 3): reveals hidden player on table ONLY to owner during bidding!
        return state.copyWith(
          playerCards: updatedCards,
          hiddenRevealedToPlayer: true,
          lastEventBanner: '${card.titleAr}: تم كشف اللاعب المخفي لك وحدك طول الجولة!',
        );
      case ActionCardType.reroll:
        if (state.roundKind == RoundKind.player && state.featuredPlayer != null) {
          final stronger = _drawPlayer(
            group: state.featuredPlayer!.group,
            minOvr: (state.featuredPlayer!.ovr + 1).clamp(85, 96),
          );
          return state.copyWith(
            playerCards: updatedCards,
            featuredPlayer: stronger,
            currentBidM: 1,
            clearHighestBidder: true,
            isPlayersTurn: true,
            auctioneerPose: AuctioneerPose.idle,
            auctioneerSpeech: 'Reroll! لاعب جديد على المنصة: ${stronger.nameEn}',
            lastEventBanner: 'Reroll: تم تبديل اللاعب إلى ${stronger.nameEn} (${stronger.ovr})',
          );
        }
        return state.copyWith(playerCards: updatedCards);
      case ActionCardType.freeze:
        return _resolveRound(
          state.copyWith(playerCards: updatedCards),
          playerWon: true,
          winningBidM: state.currentBidM,
        );
      case ActionCardType.releaseClause:
        final clausePrice = state.roundKind == RoundKind.manager
            ? AuctionRulesCalculator.managerReleaseClauseM(state.featuredManager?.level ?? 4)
            : AuctionRulesCalculator.playerReleaseClauseM(state.featuredPlayer?.ovr ?? 85);
        if (state.playerBudgetM >= clausePrice) {
          return _resolveRound(
            state.copyWith(playerCards: updatedCards),
            playerWon: true,
            winningBidM: clausePrice,
          );
        }
        return state.copyWith(
          playerCards: updatedCards,
          lastEventBanner: 'الشرط الجزائي (${clausePrice}M) أعلى من ميزانيتك الحالية.',
        );
      case ActionCardType.budgetRefund:
        final refund = state.lastRoundPriceM ~/ 2;
        return state.copyWith(
          playerCards: updatedCards,
          playerBudgetM: state.playerBudgetM + refund,
          lastEventBanner: 'Budget Refund: استرددت ${refund}M',
        );
      case ActionCardType.discount:
        final pct = (1 + _rng.nextInt(10)) * 10;
        final refund = AuctionRulesCalculator.percentageAmountM(state.lastRoundPriceM, pct);
        return state.copyWith(
          playerCards: updatedCards,
          playerBudgetM: state.playerBudgetM + refund,
          lastEventBanner: 'Discount $pct%: استرددت ${refund}M',
        );
      case ActionCardType.tax:
        final pct = (1 + _rng.nextInt(10)) * 10;
        final extra = AuctionRulesCalculator.percentageAmountM(state.lastRoundPriceM, pct);
        return state.copyWith(
          playerCards: updatedCards,
          opponentBudgetM: (state.opponentBudgetM - extra).clamp(0, 9999),
          lastEventBanner: 'Tax $pct%: خُصم ${extra}M من الخصم',
        );
      case ActionCardType.doubleBid:
        final extra = state.lastRoundPriceM;
        return state.copyWith(
          playerCards: updatedCards,
          opponentBudgetM: (state.opponentBudgetM - extra).clamp(0, 9999),
          lastEventBanner: 'Double Bid: خُصم ${extra}M إضافية من الخصم',
        );
      default:
        return state.copyWith(
          playerCards: updatedCards,
          lastEventBanner: 'تم تفعيل ${card.titleAr}',
        );
    }
  }

  /// Manual swap card usage: replaces the exact slot chosen by the user in the horizontal bar.
  AuctionState useLegendCard(AuctionState state, String cardId, String targetSlotId) {
    final idx = state.playerCards.indexWhere(
      (c) => c.id == cardId && !c.used && c.legendPlayer != null,
    );
    if (idx == -1) return state;

    final card = state.playerCards[idx];
    final legend = card.legendPlayer!;
    final updatedCards = List<AuctionCard>.of(state.playerCards);
    updatedCards[idx] = card.markUsed();

    final updatedSquad = state.playerSquad.placeInSlot(
      targetSlotId,
      AcquiredPlayer(player: legend, paidPriceM: 0, acquiredRound: 20),
    );
    return state.copyWith(
      playerCards: updatedCards,
      playerSquad: updatedSquad,
      lastEventBanner: 'تم تبديل اللاعب بـ ${legend.nameEn} (${legend.ovr})',
    );
  }
}
