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

/// SRP: Manages Billion Auction state transitions across all 20 rounds & 16 cards.
class AuctionEngine {
  final MercatoCatalog catalog;
  final PlayerPoolFilter poolFilter;
  final AiBidderStrategy aiStrategy;
  final Random _rng;

  late final List<PlayerItem> _eligiblePlayers;
  final Set<String> _usedPlayerUuids = <String>{};
  final Set<String> _usedManagerUuids = <String>{};
  final Set<String> _usedClubUuids = <String>{};

  AuctionEngine({
    required this.catalog,
    required this.poolFilter,
    required this.aiStrategy,
    Random? random,
  }) : _rng = random ?? Random() {
    final filtered = catalog.players.where(poolFilter.predicate).toList();
    // Ensure enough players for 18 rounds (36+ players) even for narrow pools
    _eligiblePlayers = filtered.length >= 45 ? filtered : List.of(catalog.players);
  }

  AuctionState startMatch({
    required MatchOpponentType opponentType,
    String playerName = 'Mohamed_EL_Sayed',
    String opponentName = 'الكمبيوتر',
  }) {
    final pCards = _dealSixCards();
    final oCards = _dealSixCards();

    final initial = AuctionState(
      opponentType: opponentType,
      playerName: playerName,
      opponentName: opponentName,
      round: 1,
      phase: RoundPhase.introCards,
      playerBudgetM: AuctionRulesCalculator.initialBudgetM,
      opponentBudgetM: AuctionRulesCalculator.initialBudgetM,
      playerSquad: TeamSquad.empty(),
      opponentSquad: TeamSquad.empty(),
      playerCards: pCards,
      opponentCards: oCards,
    );
    return _prepareRound(initial, 1, keepIntroPhase: true);
  }

  List<AuctionCard> _dealSixCards() {
    final legends = _eligiblePlayers
        .where((p) => (p.isLegend || p.ovr >= 88) && !_usedPlayerUuids.contains(p.uuid))
        .toList()
      ..shuffle(_rng);

    final cards = <AuctionCard>[];
    for (var i = 0; i < 2 && i < legends.length; i++) {
      final leg = legends[i];
      _usedPlayerUuids.add(leg.uuid);
      cards.add(AuctionCard(
        id: 'legend_${leg.uuid}',
        type: ActionCardType.legendPlayer,
        titleAr: leg.nameEn,
        descriptionAr: 'استخدم اللاعب ده لتبديل لاعب مناسب قبل الماتش النهائي.',
        timing: CardTiming.beforeSimulation,
        legendPlayer: leg,
      ));
    }

    final actions = List<AuctionCard>.of(AuctionCard.allActionTemplates())..shuffle(_rng);
    cards.addAll(actions.take(4));
    return cards;
  }

  PlayerItem _drawPlayer({int minOvr = 0, PositionGroup? preferredGroup}) {
    var candidates = _eligiblePlayers
        .where((p) => !_usedPlayerUuids.contains(p.uuid) && p.ovr >= minOvr)
        .toList();
    if (preferredGroup != null) {
      final groupFiltered = candidates.where((p) => p.group == preferredGroup).toList();
      if (groupFiltered.isNotEmpty) candidates = groupFiltered;
    }
    if (candidates.isEmpty) {
      candidates = catalog.players.where((p) => !_usedPlayerUuids.contains(p.uuid)).toList();
    }
    if (candidates.isEmpty) candidates = List.of(catalog.players);
    final chosen = candidates[_rng.nextInt(candidates.length)];
    _usedPlayerUuids.add(chosen.uuid);
    return chosen;
  }

  ManagerItem _drawManager() {
    var candidates = catalog.managers.where((m) => !_usedManagerUuids.contains(m.uuid)).toList();
    if (candidates.isEmpty) candidates = List.of(catalog.managers);
    final chosen = candidates[_rng.nextInt(candidates.length)];
    _usedManagerUuids.add(chosen.uuid);
    return chosen;
  }

  ClubItem _drawClub() {
    var candidates = catalog.clubs.where((c) => !_usedClubUuids.contains(c.uuid)).toList();
    if (candidates.isEmpty) candidates = List.of(catalog.clubs);
    final chosen = candidates[_rng.nextInt(candidates.length)];
    _usedClubUuids.add(chosen.uuid);
    return chosen;
  }

  AuctionState _prepareRound(AuctionState state, int roundNum, {bool keepIntroPhase = false}) {
    if (roundNum <= 18) {
      // Pick a position group that still has empty slots in player's squad
      final emptyGroups = state.playerSquad.allSlots
          .where((s) => s.isEmpty)
          .map((s) => s.group)
          .toSet()
          .toList();
      final group = emptyGroups.isEmpty ? null : emptyGroups[_rng.nextInt(emptyGroups.length)];

      final featured = _drawPlayer(minOvr: 84, preferredGroup: group);
      final hidden = _drawPlayer(minOvr: 70, preferredGroup: group);
      return state.copyWith(
        round: roundNum,
        phase: keepIntroPhase ? RoundPhase.introCards : RoundPhase.bidding,
        featuredPlayer: featured,
        hiddenPlayer: hidden,
        currentBidM: 1,
        clearHighestBidder: true,
        isPlayersTurn: true,
        hiddenRevealedToPlayer: false,
        clearBanner: true,
        clearPendingPlayer: true,
      );
    } else if (roundNum == 19) {
      return state.copyWith(
        round: 19,
        phase: RoundPhase.bidding,
        featuredManager: _drawManager(),
        hiddenManager: _drawManager(),
        currentBidM: 1,
        clearHighestBidder: true,
        isPlayersTurn: true,
        hiddenRevealedToPlayer: false,
        lastEventBanner: 'الجولة 19: مزاد المدربين!',
      );
    } else {
      return state.copyWith(
        round: 20,
        phase: RoundPhase.bidding,
        featuredClub: _drawClub(),
        hiddenClub: _drawClub(),
        currentBidM: 1,
        clearHighestBidder: true,
        isPlayersTurn: true,
        hiddenRevealedToPlayer: false,
        lastEventBanner: 'الجولة 20: مزاد النادي!',
      );
    }
  }

  AuctionState beginBidding(AuctionState state) =>
      state.copyWith(phase: RoundPhase.bidding);

  /// Player submits a bid (must be >= currentBidM and <= playerBudgetM).
  AuctionState submitPlayerBid(AuctionState state, int bidM) {
    final safeBid = bidM.clamp(1, state.playerBudgetM);
    var next = state.copyWith(
      currentBidM: safeBid,
      highestBidderIsPlayer: true,
      isPlayersTurn: false,
      clearBanner: true,
    );

    if (next.opponentType == MatchOpponentType.ai) {
      return _runAiTurn(next);
    }
    return next;
  }

  /// Player folds/passes the current auction.
  AuctionState foldPlayer(AuctionState state) {
    final winningBid = state.highestBidderIsPlayer == null ? 1 : state.currentBidM;
    return _resolveRound(state, playerWon: false, winningBidM: winningBid);
  }

  AuctionState _runAiTurn(AuctionState state) {
    final itemRating = switch (state.roundKind) {
      RoundKind.player => state.featuredPlayer?.ovr ?? 85,
      RoundKind.manager => state.featuredManager?.level == 5 ? 92 : 85,
      RoundKind.club => state.featuredClub?.level == 5 ? 92 : 85,
    };

    final aiBid = aiStrategy.decideNextBid(
      currentBidM: state.currentBidM,
      aiBudgetM: state.opponentBudgetM,
      itemRating: itemRating,
      roundsRemaining: (21 - state.round).clamp(1, 20),
    );

    if (aiBid == null) {
      return _resolveRound(state, playerWon: true, winningBidM: state.currentBidM);
    }

    return state.copyWith(
      currentBidM: aiBid,
      highestBidderIsPlayer: false,
      isPlayersTurn: true,
      lastEventBanner: '${state.opponentName} زايد بـ ${aiBid}M',
    );
  }

  AuctionState _resolveRound(
    AuctionState state, {
    required bool playerWon,
    required int winningBidM,
  }) {
    final loserCost = AuctionRulesCalculator.loserCostM(winningBidM);
    final pCharge = playerWon ? winningBidM : loserCost;
    final oCharge = playerWon ? loserCost : winningBidM;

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

      // Auto-place opponent's player into best available slot
      final oppSlots = state.opponentSquad.availableSlotsFor(oPlayer.group);
      final oppTarget = oppSlots.firstWhere(
        (s) => s.isStarter && oPlayer.ovr >= 84,
        orElse: () => oppSlots.first,
      );
      final updatedOppSquad = state.opponentSquad.placeInSlot(oppTarget.id, oAcquired);

      return state.copyWith(
        phase: RoundPhase.placePlayer,
        playerBudgetM: pRes.newBudgetM,
        opponentBudgetM: oRes.newBudgetM,
        opponentSquad: updatedOppSquad,
        pendingPlayerToPlace: pAcquired,
        playerWonLastRound: playerWon,
        lastRoundPriceM: pCharge,
        lastEventBanner: playerWon
            ? 'كسبت ${pPlayer.nameEn} بـ ${pCharge}M'
            : 'الخصم كسب المزاد — حصلت على اللاعب الخفي ${pPlayer.nameEn} بـ ${pCharge}M',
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
      );
      return _prepareRound(updated, 20);
    }

    // Round 20: Club
    final pClub = playerWon ? state.featuredClub! : state.hiddenClub!;
    final oClub = playerWon ? state.hiddenClub! : state.featuredClub!;
    return state.copyWith(
      phase: RoundPhase.preMatchCardsAndTactics,
      playerBudgetM: pRes.newBudgetM,
      opponentBudgetM: oRes.newBudgetM,
      playerSquad: state.playerSquad.withClub(pClub),
      opponentSquad: state.opponentSquad.withClub(oClub),
      lastEventBanner: 'اكتمل الفريق! اختار كروت قبل المحاكاة وأسلوب اللعب.',
    );
  }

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

  /// Applies an action card during or after a round.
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
          lastEventBanner: 'استخدمت Budget 100M (+100M لميزانيتك)',
        );
      case ActionCardType.hiddenReveal:
        return state.copyWith(
          playerCards: updatedCards,
          hiddenRevealedToPlayer: true,
          lastEventBanner: 'تم كشف اللاعب الخفي لك فقط!',
        );
      case ActionCardType.reroll:
        if (state.roundKind == RoundKind.player) {
          final currentOvr = state.featuredPlayer?.ovr ?? 84;
          final stronger = _drawPlayer(
            minOvr: (currentOvr + 1).clamp(85, 95),
            preferredGroup: state.featuredPlayer?.group,
          );
          return state.copyWith(
            playerCards: updatedCards,
            featuredPlayer: stronger,
            currentBidM: 1,
            clearHighestBidder: true,
            isPlayersTurn: true,
            lastEventBanner: 'Reroll: تم تبديل لاعب المزاد إلى ${stronger.nameEn} (${stronger.ovr})',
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
          lastEventBanner: 'Tax $pct%: خُصم ${extra}M من ميزانية الخصم',
        );
      case ActionCardType.doubleBid:
        final extra = state.lastRoundPriceM;
        return state.copyWith(
          playerCards: updatedCards,
          opponentBudgetM: (state.opponentBudgetM - extra).clamp(0, 9999),
          lastEventBanner: 'Double Bid: تضاعف سعر لاعب الخصم (-${extra}M)',
        );
      case ActionCardType.goldenHidden:
        if (state.pendingPlayerToPlace != null && !state.playerWonLastRound) {
          final upgrade = _drawPlayer(
            minOvr: (state.pendingPlayerToPlace!.player.ovr + 3).clamp(85, 95),
            preferredGroup: state.pendingPlayerToPlace!.player.group,
          );
          return state.copyWith(
            playerCards: updatedCards,
            pendingPlayerToPlace: state.pendingPlayerToPlace!.copyWith(player: upgrade),
            lastEventBanner: 'Golden Hidden: ترقى لاعبك الخفي إلى ${upgrade.nameEn} (${upgrade.ovr})',
          );
        }
        return state.copyWith(playerCards: updatedCards);
      default:
        return state.copyWith(
          playerCards: updatedCards,
          lastEventBanner: 'تم تفعيل كارت ${card.titleAr}',
        );
    }
  }

  /// Uses a Legend Player card before simulation to replace a compatible slot.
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
      lastEventBanner: 'تم تبديل اللاعب بالأسطورة ${legend.nameEn} (${legend.ovr})',
    );
  }
}
