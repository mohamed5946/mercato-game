import 'dart:math';
import 'package:mercato_engine/mercato_engine.dart' as eng;
import '../../../core/models/club_item.dart';
import '../../../core/models/manager_item.dart';
import '../../../core/models/player_item.dart';
import '../../../core/models/player_pool_filter.dart';
import '../../../core/repositories/catalog_repository.dart';
import '../../../core/repositories/mercato_engine_adapter.dart';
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

/// Facade/Coordinator wiring Flutter UI state directly to `mercato_engine`:
/// - `eng.AuctionEngine` (20 rounds, budgets, single bid/turn, settlement, bankruptcy, reserve sale)
/// - `eng.CardsEngine` (POW-01..16 confirmed rules)
/// - `eng.Squad` (11 starters / 7 bench, line limits, bench 2/2/2/1, SwapBench validation)
/// - `eng.AiEngine` (via `AiBidderStrategy`)
class AuctionEngine {
  static const String playerTeamId = 'player';
  static const String opponentTeamId = 'opponent';

  final MercatoCatalog catalog;
  final PlayerPoolFilter poolFilter;
  final AiBidderStrategy aiStrategy;
  final int initialBudgetM;
  final eng.AuctionConfig config;
  final Random _rng;

  late final List<PlayerItem> _eligiblePlayers;
  late final List<ManagerItem> _eligibleManagers;
  late final List<ClubItem> _eligibleClubs;

  late eng.AuctionEngine _core;
  final Set<String> _usedPlayerIds = <String>{};
  final Set<String> _usedPersonKeys = <String>{};
  final Set<String> _usedManagerIds = <String>{};
  final Set<String> _usedClubIds = <String>{};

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
    eng.AuctionConfig? config,
    Random? random,
  })  : _rng = random ?? Random(),
        config = config ??
            eng.AuctionConfig(
              budgetMillions: initialBudgetM,
              turnSeconds: 20,
              secretBidSeconds: 15,
              stealProtectSecondsPerPlayer: 15,
              startingBidMillions: AuctionRulesCalculator.minStartingBidM,
            ) {
    // Exclude REVIEW records from playable draws per Mohamed's rule.
    final approvedPlayers = catalog.playablePlayers;
    final basePlayers =
        approvedPlayers.isNotEmpty ? approvedPlayers : catalog.players;
    final filtered = basePlayers.where(poolFilter.predicate).toList();
    _eligiblePlayers = filtered.length >= 60 ? filtered : List.of(basePlayers);

    final approvedManagers = catalog.playableManagers;
    _eligibleManagers =
        approvedManagers.isNotEmpty ? approvedManagers : catalog.managers;

    final approvedClubs = catalog.playableClubs;
    _eligibleClubs = approvedClubs.isNotEmpty ? approvedClubs : catalog.clubs;

    _resetCoreEngine();
  }

  eng.AuctionEngine get coreEngine => _core;
  int get turnSeconds => config.turnSeconds;
  int get secretBidSeconds => config.secretBidSeconds;
  int get stealProtectSecondsPerPlayer => config.stealProtectSecondsPerPlayer;

  void _resetCoreEngine() {
    _usedPlayerIds.clear();
    _usedPersonKeys.clear();
    _usedManagerIds.clear();
    _usedClubIds.clear();
    _core = eng.AuctionEngine(
      [
        eng.TeamState(playerTeamId, config.budgetMillions),
        eng.TeamState(opponentTeamId, config.budgetMillions),
      ],
      config: config,
      rng: _rng,
    );
  }

  eng.TeamState get _playerTeam =>
      _core.teams.firstWhere((t) => t.id == playerTeamId);
  eng.TeamState get _opponentTeam =>
      _core.teams.firstWhere((t) => t.id == opponentTeamId);

  static String _normName(String nameEn) =>
      nameEn.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static String _entityId(PlayerItem p) => p.id.isNotEmpty ? p.id : p.uuid;

  AuctionState startMatch({
    required MatchOpponentType opponentType,
    String playerName = 'Mohamed_EL_Sayed',
    String opponentName = 'الكمبيوتر',
  }) {
    _resetCoreEngine();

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
      playerBudgetM: _playerTeam.budgetMillions,
      opponentBudgetM: _opponentTeam.budgetMillions,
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
      _core.markUsed(_entityId(p));
      cards.add(AuctionCard(
        id: 'swap_${_entityId(p)}',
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
    final pid = _entityId(p);
    return _usedPlayerIds.contains(pid) ||
        _core.usedIds.contains(pid) ||
        _usedPersonKeys.contains(p.normalizedIdentityKey);
  }

  void _markPlayerUsed(PlayerItem p) {
    final pid = _entityId(p);
    _usedPlayerIds.add(pid);
    _usedPersonKeys.add(p.normalizedIdentityKey);
  }

  PlayerItem _drawPlayer({
    required PositionGroup group,
    String? exactPosition,
    int minOvr = 70,
    int? maxOvr,
    bool preferStrongest = false,
    bool preferWeakest = false,
  }) {
    List<PlayerItem> findIn(
      List<PlayerItem> source, {
      bool strictPos = true,
      int minR = 70,
      int? maxR,
    }) {
      return source.where((p) {
        if (_isPlayerUsed(p)) return false;
        if (p.group != group) return false;
        if (p.ovr < minR) return false;
        if (maxR != null && p.ovr > maxR) return false;
        if (strictPos && exactPosition != null && p.position != exactPosition) {
          return false;
        }
        return true;
      }).toList();
    }

    var pool = findIn(_eligiblePlayers,
        strictPos: true, minR: minOvr, maxR: maxOvr);
    if (pool.isEmpty) {
      pool = findIn(_eligiblePlayers,
          strictPos: false, minR: minOvr, maxR: maxOvr);
    }
    if (pool.isEmpty && maxOvr != null) {
      pool = findIn(_eligiblePlayers, strictPos: true, minR: 0, maxR: maxOvr);
    }
    if (pool.isEmpty) {
      pool = findIn(_eligiblePlayers, strictPos: false, minR: 0);
    }
    if (pool.isEmpty) {
      pool = findIn(catalog.players, strictPos: false, minR: 0);
    }

    late final PlayerItem chosen;
    if (preferStrongest) {
      pool.sort((a, b) => b.ovr.compareTo(a.ovr));
      chosen = pool.first;
    } else if (preferWeakest) {
      pool.sort((a, b) => a.ovr.compareTo(b.ovr));
      chosen = pool.first;
    } else {
      chosen = pool[_rng.nextInt(pool.length)];
    }
    _markPlayerUsed(chosen);
    return chosen;
  }

  /// Confirmed bankruptcy downgrade search: same position, lower rating, unused,
  /// random inside [ovr - maxDrop, ovr - minDrop], fallback closest weaker,
  /// fallback null (caller applies ratingOverride with min 0).
  PlayerItem? _findDowngradeCandidate(
    PlayerItem source, {
    required int minDrop,
    required int maxDrop,
  }) {
    final lower = (source.ovr - maxDrop).clamp(0, 99);
    final upper = (source.ovr - minDrop).clamp(0, 99);
    final allWeaker = _eligiblePlayers
        .where((p) =>
            !_isPlayerUsed(p) &&
            p.position == source.position &&
            p.ovr < source.ovr &&
            _entityId(p) != _entityId(source))
        .toList();
    if (allWeaker.isEmpty) return null;

    final inBand =
        allWeaker.where((p) => p.ovr >= lower && p.ovr <= upper).toList();
    if (inBand.isNotEmpty) {
      final pick = inBand[_rng.nextInt(inBand.length)];
      _markPlayerUsed(pick);
      return pick;
    }
    allWeaker.sort((a, b) => b.ovr.compareTo(a.ovr)); // closest weaker
    final pick = allWeaker.first;
    _markPlayerUsed(pick);
    return pick;
  }

  ManagerItem _drawManager() {
    var candidates = _eligibleManagers
        .where((m) =>
            !_usedManagerIds.contains(m.effectiveId) &&
            !_core.usedIds.contains(m.effectiveId) &&
            !_usedPersonKeys.contains(_normName(m.nameEn)))
        .toList();
    if (candidates.isEmpty) {
      candidates = _eligibleManagers
          .where((m) => !_usedManagerIds.contains(m.effectiveId))
          .toList();
    }
    final chosen = candidates[_rng.nextInt(candidates.length)];
    _usedManagerIds.add(chosen.effectiveId);
    _usedPersonKeys.add(_normName(chosen.nameEn));
    return chosen;
  }

  ClubItem _drawClub() {
    var candidates = _eligibleClubs
        .where((c) =>
            !_usedClubIds.contains(c.effectiveId) &&
            !_core.usedIds.contains(c.effectiveId))
        .toList();
    if (candidates.isEmpty) candidates = List.of(_eligibleClubs);
    final chosen = candidates[_rng.nextInt(candidates.length)];
    _usedClubIds.add(chosen.effectiveId);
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
      _core.startRound(
        visibleId: _entityId(featured),
        hiddenId: _entityId(hidden),
        firstTurnTeamId: playerTeamId,
      );
      final prepared = state.copyWith(
        round: roundNum,
        roundTargetLabel: spec.label,
        phase: keepIntroPhase ? RoundPhase.introCards : RoundPhase.bidding,
        featuredPlayer: featured,
        hiddenPlayer: hidden,
        currentBidM: config.startingBidMillions,
        clearHighestBidder: true,
        isPlayersTurn: true,
        hiddenRevealedToPlayer: false,
        playerHandsBidding: false,
        opponentBiddingPose: false,
        playerBidsThisRound: 0,
        opponentBidsThisRound: 0,
        canSellReservePlayer: _core.canSellReserve(playerTeamId),
        auctioneerPose: AuctioneerPose.idle,
        auctioneerSpeech: 'الجولة $roundNum (${spec.label}) — مين يفتح المزاد؟',
        clearBanner: true,
        clearPendingPlayer: true,
      );
      if (!keepIntroPhase && _core.bothBudgetsZero) {
        final s = _core.resolveBothZeroRound();
        return _applySettlement(prepared, s);
      }
      return prepared;
    }

    if (roundNum == 19) {
      final feat = _drawManager();
      final hid = _drawManager();
      _core.startRound(
        visibleId: feat.effectiveId,
        hiddenId: hid.effectiveId,
        firstTurnTeamId: playerTeamId,
      );
      final prepared = state.copyWith(
        round: 19,
        roundTargetLabel: spec.label,
        phase: RoundPhase.bidding,
        featuredManager: feat,
        hiddenManager: hid,
        currentBidM: config.startingBidMillions,
        clearHighestBidder: true,
        isPlayersTurn: true,
        hiddenRevealedToPlayer: false,
        playerHandsBidding: false,
        opponentBiddingPose: false,
        playerBidsThisRound: 0,
        opponentBidsThisRound: 0,
        canSellReservePlayer: _core.canSellReserve(playerTeamId),
        auctioneerPose: AuctioneerPose.idle,
        auctioneerSpeech: 'الجولة 19: مزاد المدرب الفني!',
        lastEventBanner: 'الجولة 19: مزاد المدرب الفني',
      );
      if (_core.bothBudgetsZero) {
        final s = _core.resolveBothZeroRound();
        return _applySettlement(prepared, s);
      }
      return prepared;
    }

    final featClub = _drawClub();
    final hidClub = _drawClub();
    _core.startRound(
      visibleId: featClub.effectiveId,
      hiddenId: hidClub.effectiveId,
      firstTurnTeamId: playerTeamId,
    );
    final prepared = state.copyWith(
      round: 20,
      roundTargetLabel: spec.label,
      phase: RoundPhase.bidding,
      featuredClub: featClub,
      hiddenClub: hidClub,
      currentBidM: config.startingBidMillions,
      clearHighestBidder: true,
      isPlayersTurn: true,
      hiddenRevealedToPlayer: false,
      playerHandsBidding: false,
      opponentBiddingPose: false,
      playerBidsThisRound: 0,
      opponentBidsThisRound: 0,
      canSellReservePlayer: _core.canSellReserve(playerTeamId),
      auctioneerPose: AuctioneerPose.idle,
      auctioneerSpeech: 'الجولة 20: مزاد شعار النادي!',
      lastEventBanner: 'الجولة 20: مزاد شعار النادي',
    );
    if (_core.bothBudgetsZero) {
      final s = _core.resolveBothZeroRound();
      return _applySettlement(prepared, s);
    }
    return prepared;
  }

  AuctionState beginBidding(AuctionState state) {
    final next = state.copyWith(phase: RoundPhase.bidding);
    if (_core.roundOpen && _core.bothBudgetsZero) {
      final s = _core.resolveBothZeroRound();
      return _applySettlement(next, s);
    }
    return next;
  }

  int minNextBid() => _core.roundOpen ? _core.minNextBid : 1;
  int maxPlayerBid() => _core.maxBidFor(playerTeamId);

  /// Step 1 of a player's bid: validates via `eng.AuctionEngine`, locks player turn
  /// until opponent responds (no stacked bids!). Auto-resolves if opponent cannot outbid.
  AuctionState submitPlayerBidLocked(AuctionState state, int bidM) {
    if (!state.isPlayersTurn || state.phase != RoundPhase.bidding) return state;
    if (!_core.roundOpen) return state;

    final minBid = _core.minNextBid;
    final maxBid = _core.maxBidFor(playerTeamId);
    if (maxBid < minBid) return foldPlayer(state);

    final safeBid = bidM.clamp(minBid, maxBid);
    _core.bid(playerTeamId, safeBid);

    final updated = state.copyWith(
      currentBidM: safeBid,
      highestBidderIsPlayer: true,
      isPlayersTurn: false,
      playerHandsBidding: true,
      opponentBiddingPose: false,
      playerBidsThisRound: state.playerBidsThisRound + 1,
      auctioneerPose: AuctioneerPose.raise,
      auctioneerSpeech: '${safeBid}M من ${state.playerName}!',
      clearBanner: true,
    );

    // Confirmed rule: instant resolution if maxBid hit or opponent budget <= bid.
    if (_core.shouldAutoResolve) {
      final settlement = _core.resolveInstant();
      return _applySettlement(updated, settlement);
    }
    return updated;
  }

  Map<eng.Line, int> _ownedByLine(TeamSquad squad) {
    final map = <eng.Line, int>{
      eng.Line.goalkeeper: 0,
      eng.Line.defense: 0,
      eng.Line.midfield: 0,
      eng.Line.attack: 0,
    };
    for (final s in squad.allSlots) {
      if (!s.isEmpty) {
        final line = MercatoEngineAdapter.lineFromPositionGroup(s.group);
        map[line] = (map[line] ?? 0) + 1;
      }
    }
    return map;
  }

  /// Step 2 (called after a brief UI delay): AI responds using `mercato_engine.AiEngine`
  /// with optional smart POW card usage + clear notification.
  AuctionState runAiResponse(AuctionState state) {
    if (state.phase != RoundPhase.bidding || state.isPlayersTurn) return state;
    if (!_core.roundOpen) return state;

    var working = state;

    // 1. Check if AI wants to play a during-auction card via AiEngine.suggestCard
    final aiHand = working.opponentCards
        .where((c) => !c.used && c.id.startsWith('POW-'))
        .map((c) => c.id)
        .toSet();
    final suggestedCard = aiStrategy.suggestCard(
      phase: eng.CardPhase.duringAuction,
      hand: aiHand,
      budgetMillions: _opponentTeam.budgetMillions,
      currentBid: _core.currentBid,
      aiHasBid: working.opponentBidsThisRound > 0,
      aiIsLeader: _core.leaderId == opponentTeamId,
      opponentLastPrice: working.lastRoundPriceM,
      ownLastPrice: working.opponentLastRoundPriceM,
    );

    if (suggestedCard == 'POW-03') {
      final idx =
          working.opponentCards.indexWhere((c) => !c.used && c.id == 'POW-03');
      if (idx != -1) {
        final cards = List<AuctionCard>.of(working.opponentCards);
        cards[idx] = cards[idx].markUsed();
        _opponentTeam.budgetMillions += AuctionRulesCalculator.budgetBoostM;
        working = working.copyWith(
          opponentCards: cards,
          opponentBudgetM: _opponentTeam.budgetMillions,
          lastEventBanner: 'الكمبيوتر استخدم Budget 100M (+100M لميزانيته)',
        );
      }
    } else if (suggestedCard == 'POW-02' &&
        working.opponentBidsThisRound > 0 &&
        _core.currentBid > 0 &&
        _opponentTeam.budgetMillions >= _core.currentBid) {
      final idx =
          working.opponentCards.indexWhere((c) => !c.used && c.id == 'POW-02');
      if (idx != -1) {
        final cards = List<AuctionCard>.of(working.opponentCards);
        cards[idx] = cards[idx].markUsed();
        final s = _core.settleDirect(
          winnerId: opponentTeamId,
          price: _core.currentBid,
        );
        return _applySettlement(
          working.copyWith(opponentCards: cards),
          s,
          extraBanner: ' • الكمبيوتر استخدم Freeze وكسب بـ ${_core.currentBid}M!',
        );
      }
    }

    // 2. Ask AI engine for bid decision
    final itemRating = switch (working.roundKind) {
      RoundKind.player => working.featuredPlayer?.ovr ?? 85,
      RoundKind.manager => working.featuredManager?.level == 5 ? 92 : 85,
      RoundKind.club => working.featuredClub?.level == 5 ? 92 : 85,
    };

    final roundsLeft = (21 - working.round).clamp(1, 20);
    int? aiBid;

    if (working.roundKind == RoundKind.player &&
        working.featuredPlayer != null) {
      final aiCtx = eng.AiContext(
        budgetMillions: _opponentTeam.budgetMillions,
        opponentBudgetMillions: _playerTeam.budgetMillions,
        currentBid: _core.currentBid,
        minNextBid: _core.minNextBid,
        visible: MercatoEngineAdapter.toSquadPlayer(working.featuredPlayer!),
        round: working.round,
        roundsRemaining: roundsLeft,
        ownedByLine: _ownedByLine(working.opponentSquad),
        isBenchRound: working.round >= 12 && working.round <= 18,
        modeBudgetMillions: config.budgetMillions,
      );
      final decision = aiStrategy.decideWithContext(aiCtx);
      if (decision != null) {
        aiBid = decision.bid ? decision.amountMillions : null;
      }
    }

    aiBid ??= aiStrategy.decideNextBid(
      currentBidM: _core.currentBid,
      aiBudgetM: _opponentTeam.budgetMillions,
      itemRating: itemRating,
      roundsRemaining: roundsLeft,
    );

    final minBid = _core.minNextBid;
    final maxAiBid = _core.maxBidFor(opponentTeamId);
    if (aiBid == null || aiBid < minBid || maxAiBid < minBid) {
      final settlement = _core.pass(opponentTeamId);
      return _applySettlement(working, settlement);
    }

    final safeAiBid = aiBid.clamp(minBid, maxAiBid);
    _core.bid(opponentTeamId, safeAiBid);

    final updated = working.copyWith(
      currentBidM: safeAiBid,
      highestBidderIsPlayer: false,
      isPlayersTurn: true,
      playerHandsBidding: false,
      opponentBiddingPose: true,
      opponentBidsThisRound: working.opponentBidsThisRound + 1,
      auctioneerPose: AuctioneerPose.point,
      auctioneerSpeech: '${working.opponentName} زايد بـ ${safeAiBid}M! دورك.',
      lastEventBanner:
          working.lastEventBanner ?? '${working.opponentName} زايد بـ ${safeAiBid}M',
    );

    if (_core.shouldAutoResolve) {
      final settlement = _core.resolveInstant();
      return _applySettlement(updated, settlement);
    }
    return updated;
  }

  /// Player folds -> opponent wins featured, player pays floor(price/2) & gets hidden.
  AuctionState foldPlayer(AuctionState state) {
    if (!_core.roundOpen) return state;
    final settlement = _core.pass(playerTeamId);
    return _applySettlement(state, settlement);
  }

  TeamSquad _applyBankruptcyDowngradeToExisting(
    TeamSquad squad,
    eng.DowngradeBand band,
    int currentRound,
  ) {
    final filled = squad.allSlots.where((s) => !s.isEmpty).toList();
    if (filled.isEmpty) return squad;

    // Confirmed rule: target first slot from previous round, fallback last filled slot.
    SquadSlot target = filled.last;
    for (final s in filled) {
      if (s.occupant!.acquiredRound == currentRound - 1) {
        target = s;
        break;
      }
    }

    final occ = target.occupant!;
    final cand = _findDowngradeCandidate(
      occ.player,
      minDrop: band.minDrop,
      maxDrop: band.maxDrop,
    );
    if (cand != null) {
      return squad.placeInSlot(
        target.id,
        occ.copyWith(player: cand, weakenedByBankruptcy: true),
      );
    }
    final drop = band.minDrop + _rng.nextInt(band.maxDrop - band.minDrop + 1);
    return squad.placeInSlot(
      target.id,
      occ.copyWith(
        weakenedByBankruptcy: true,
        ratingOverride: (occ.effectiveOvr - drop).clamp(0, 99),
      ),
    );
  }

  AuctionState _applySettlement(
    AuctionState state,
    eng.Settlement s, {
    String extraBanner = '',
  }) {
    final playerWon = s.winnerId == playerTeamId;
    var pCharge = playerWon ? s.winnerPays : s.loserPays;
    final oCharge = playerWon ? s.loserPays : s.winnerPays;

    var updatedOppCards = state.opponentCards;
    var aiBanner = extraBanner;

    // Smart AI post-round card via AiEngine.suggestCard (POW-12 Double Bid / POW-14 Tax)
    if (state.opponentType == MatchOpponentType.ai && playerWon && pCharge >= 40) {
      final aiHand = updatedOppCards
          .where((c) => !c.used && c.id.startsWith('POW-'))
          .map((c) => c.id)
          .toSet();
      final postCard = aiStrategy.suggestCard(
        phase: eng.CardPhase.afterRound,
        hand: aiHand,
        budgetMillions: _opponentTeam.budgetMillions,
        opponentLastPrice: pCharge,
        ownLastPrice: oCharge,
      );
      if (postCard == 'POW-12') {
        final idx =
            updatedOppCards.indexWhere((c) => !c.used && c.id == 'POW-12');
        if (idx != -1) {
          final copy = List<AuctionCard>.of(updatedOppCards);
          copy[idx] = copy[idx].markUsed();
          updatedOppCards = copy;
          final extra = pCharge.clamp(0, _playerTeam.budgetMillions);
          _playerTeam.budgetMillions -= extra;
          pCharge += extra;
          aiBanner += ' • الكمبيوتر استخدم Double Bid (+${extra}M)!';
        }
      } else if (postCard == 'POW-14') {
        final idx =
            updatedOppCards.indexWhere((c) => !c.used && c.id == 'POW-14');
        if (idx != -1) {
          final copy = List<AuctionCard>.of(updatedOppCards);
          copy[idx] = copy[idx].markUsed();
          updatedOppCards = copy;
          final pct = (1 + _rng.nextInt(10)) * 10;
          final rawTax = AuctionRulesCalculator.percentageAmountM(pCharge, pct);
          final charged = rawTax.clamp(0, _playerTeam.budgetMillions);
          _playerTeam.budgetMillions -= charged;
          pCharge += charged;
          aiBanner += ' • الكمبيوتر استخدم Tax $pct% (+${charged}M)!';
        }
      }
    }

    var pSquad = state.playerSquad;
    var oSquad = state.opponentSquad;

    if (state.roundKind == RoundKind.player) {
      var pPlayer = playerWon ? state.featuredPlayer! : state.hiddenPlayer!;
      var oPlayer = playerWon ? state.hiddenPlayer! : state.featuredPlayer!;
      int? pRatingOverride;
      int? oRatingOverride;

      // Confirmed bankruptcy rule on loser: downgrade hidden by 3-5 before adding,
      // and downgrade existing player by shortfall band (30/60).
      if (s.loserBankrupt) {
        final drop = s.hiddenDowngradeDrop ?? 4;
        final band = s.existingDowngradeBand ?? const eng.DowngradeBand(3, 4);
        if (!playerWon) {
          final cand = _findDowngradeCandidate(pPlayer, minDrop: 3, maxDrop: 5);
          if (cand != null) {
            pPlayer = cand;
          } else {
            pRatingOverride = (pPlayer.ovr - drop).clamp(0, 99);
          }
          pSquad = _applyBankruptcyDowngradeToExisting(pSquad, band, state.round);
          aiBanner += ' • إفلاس! تم تخفيض المخفي ولاعب سابق.';
        } else {
          final cand = _findDowngradeCandidate(oPlayer, minDrop: 3, maxDrop: 5);
          if (cand != null) {
            oPlayer = cand;
          } else {
            oRatingOverride = (oPlayer.ovr - drop).clamp(0, 99);
          }
          oSquad = _applyBankruptcyDowngradeToExisting(oSquad, band, state.round);
          aiBanner += ' • إفلاس الخصم!';
        }
      }

      final pAcquired = AcquiredPlayer(
        player: pPlayer,
        paidPriceM: pCharge,
        acquiredRound: state.round,
        weakenedByBankruptcy: !playerWon && s.loserBankrupt,
        acquiredAsHidden: !playerWon,
        ratingOverride: pRatingOverride,
      );
      final oAcquired = AcquiredPlayer(
        player: oPlayer,
        paidPriceM: oCharge,
        acquiredRound: state.round,
        weakenedByBankruptcy: playerWon && s.loserBankrupt,
        acquiredAsHidden: playerWon,
        ratingOverride: oRatingOverride,
      );

      // Auto-place opponent in strict same-line slot
      final oppStarter = oSquad.availableStarterSlotsFor(oPlayer.group);
      final oppBench = oSquad.availableBenchSlotsFor(oPlayer.group);
      final oppTarget =
          (oppStarter.isNotEmpty && (oPlayer.ovr >= 83 || oppBench.isEmpty))
              ? oppStarter.first
              : (oppBench.isNotEmpty ? oppBench.first : oppStarter.first);
      oSquad = oSquad.placeInSlot(oppTarget.id, oAcquired);

      return state.copyWith(
        phase: RoundPhase.roundTransition,
        playerBudgetM: _playerTeam.budgetMillions,
        opponentBudgetM: _opponentTeam.budgetMillions,
        playerSquad: pSquad,
        opponentSquad: oSquad,
        opponentCards: updatedOppCards,
        pendingPlayerToPlace: pAcquired,
        playerWonLastRound: playerWon,
        lastRoundPriceM: pCharge,
        opponentLastRoundPriceM: oCharge,
        playerBankrupt: _playerTeam.bankrupt,
        opponentBankrupt: _opponentTeam.bankrupt,
        canSellReservePlayer: _core.canSellReserve(playerTeamId),
        playerHandsBidding: false,
        opponentBiddingPose: false,
        auctioneerPose: AuctioneerPose.strike,
        auctioneerSpeech: playerWon
            ? 'مبروك! اتباع لـ ${state.playerName} بـ ${s.winnerPays}M!'
            : 'اتباع لـ ${state.opponentName} بـ ${s.winnerPays}M!',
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
        playerBudgetM: _playerTeam.budgetMillions,
        opponentBudgetM: _opponentTeam.budgetMillions,
        playerSquad: pSquad.withManager(pMgr),
        opponentSquad: oSquad.withManager(oMgr),
        opponentCards: updatedOppCards,
        lastRoundPriceM: pCharge,
        opponentLastRoundPriceM: oCharge,
        playerBankrupt: _playerTeam.bankrupt,
        opponentBankrupt: _opponentTeam.bankrupt,
        auctioneerPose: AuctioneerPose.strike,
      );
      return _prepareRound(updated, 20);
    }

    // Round 20: Club -> AI also uses its 2 swap cards if stronger before simulation
    var oppSquadFinal = oSquad.withClub(
      playerWon ? state.hiddenClub! : state.featuredClub!,
    );
    for (final c
        in updatedOppCards.where((c) => !c.used && c.legendPlayer != null)) {
      final leg = c.legendPlayer!;
      final lineSlots = oppSquadFinal.filledSlotsInLine(leg.group);
      if (lineSlots.isNotEmpty) {
        final sorted = List<SquadSlot>.of(lineSlots)
          ..sort((a, b) =>
              a.occupant!.effectiveOvr.compareTo(b.occupant!.effectiveOvr));
        if (leg.ovr > sorted.first.occupant!.effectiveOvr) {
          oppSquadFinal = oppSquadFinal.placeInSlot(
            sorted.first.id,
            AcquiredPlayer(player: leg, paidPriceM: 0, acquiredRound: 20),
          );
        }
      }
    }

    return state.copyWith(
      phase: RoundPhase.preMatchCardsAndTactics,
      playerBudgetM: _playerTeam.budgetMillions,
      opponentBudgetM: _opponentTeam.budgetMillions,
      playerSquad: pSquad.withClub(
        playerWon ? state.featuredClub! : state.hiddenClub!,
      ),
      opponentSquad: oppSquadFinal,
      opponentCards: updatedOppCards,
      lastRoundPriceM: pCharge,
      opponentLastRoundPriceM: oCharge,
      playerBankrupt: _playerTeam.bankrupt,
      opponentBankrupt: _opponentTeam.bankrupt,
      canSellReservePlayer: false,
      auctioneerPose: AuctioneerPose.strike,
      lastEventBanner:
          'اكتملت الـ 20 جولة! استخدم كروت التبديل واختار أسلوب اللعب.',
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

  /// Confirmed rule: Reserve sale when budget == 0 (max once per round).
  /// Priority: bench player with paidPriceM > 0, fallback starter with paidPriceM > 0.
  /// Refund = floor(paid / 2), replacement is weakest same-position player with paidPriceM = 0.
  AuctionState sellReservePlayer(AuctionState state) {
    if (!_core.canSellReserve(playerTeamId)) {
      return state.copyWith(
        lastEventBanner: 'بيع الاحتياطي متاح بس لما ميزانيتك تكون 0M ولمرة واحدة في الجولة.',
      );
    }

    SquadSlot? target;
    for (final s in state.playerSquad.bench) {
      if (!s.isEmpty && s.occupant!.paidPriceM > 0) {
        target = s;
        break;
      }
    }
    if (target == null) {
      for (final s in state.playerSquad.starters) {
        if (!s.isEmpty && s.occupant!.paidPriceM > 0) {
          target = s;
          break;
        }
      }
    }
    if (target == null) return state;

    final sold = target.occupant!;
    final replacement = _drawPlayer(
      group: sold.player.group,
      exactPosition: sold.player.position,
      minOvr: 0,
      preferWeakest: true,
    );

    final res = _core.sellReservePlayer(
      teamId: playerTeamId,
      soldPlayerId: _entityId(sold.player),
      replacementPlayerId: _entityId(replacement),
    );

    final updatedSquad = state.playerSquad.placeInSlot(
      target.id,
      AcquiredPlayer(
        player: replacement,
        paidPriceM: 0,
        acquiredRound: sold.acquiredRound,
      ),
    );

    return state.copyWith(
      playerBudgetM: _playerTeam.budgetMillions,
      playerSquad: updatedSquad,
      canSellReservePlayer: _core.canSellReserve(playerTeamId),
      lastEventBanner:
          'تم بيع ${sold.player.nameEn} واسترداد ${res.refundMillions}M (البديل: ${replacement.nameEn})',
    );
  }

  /// Consumes a card without effect (e.g., Release Clause declined or timed out).
  AuctionState consumeCardWithoutEffect(
    AuctionState state,
    String cardId, {
    String? banner,
  }) {
    final idx = state.playerCards.indexWhere((c) => c.id == cardId && !c.used);
    if (idx == -1) return state;
    final updatedCards = List<AuctionCard>.of(state.playerCards);
    updatedCards[idx] = updatedCards[idx].markUsed();
    return state.copyWith(
      playerCards: updatedCards,
      lastEventBanner: banner ?? 'انتهى وقت الكارت وتم استهلاكه.',
    );
  }

  /// Applies any of the 16 confirmed POW cards (POW-01..POW-16).
  AuctionState useActionCard(
    AuctionState state,
    String cardId, {
    String? ownSlotId,
    String? opponentSlotId,
    String? secondOwnSlotId,
    String? secondBenchSlotId,
    int? secretBidPlayerM,
    int? secretBidOpponentM,
    String? opponentProtectedSlotId,
    int? forcedWheelPercent,
  }) {
    final idx = state.playerCards.indexWhere((c) => c.id == cardId && !c.used);
    if (idx == -1) return state;
    final card = state.playerCards[idx];
    final updatedCards = List<AuctionCard>.of(state.playerCards);
    updatedCards[idx] = card.markUsed();

    switch (card.type) {
      case ActionCardType.budgetRefund: // POW-01 (afterRound)
        final refund = eng.halfMillions(state.lastRoundPriceM);
        _playerTeam.budgetMillions += refund;
        return state.copyWith(
          playerCards: updatedCards,
          playerBudgetM: _playerTeam.budgetMillions,
          lastEventBanner: 'Budget Refund: استرددت ${refund}M (50%)',
        );

      case ActionCardType.freeze: // POW-02 (duringRound)
        if (!_core.roundOpen ||
            state.playerBidsThisRound < 1 ||
            _core.currentBid <= 0) {
          return state.copyWith(
            lastEventBanner: 'Freeze يحتاج مزايدة واحدة منك على الأقل أولًا.',
          );
        }
        if (_playerTeam.budgetMillions < _core.currentBid) {
          return state.copyWith(
            lastEventBanner: 'ميزانيتك أقل من آخر سعر (${_core.currentBid}M).',
          );
        }
        final s = _core.settleDirect(
          winnerId: playerTeamId,
          price: _core.currentBid,
        );
        return _applySettlement(
          state.copyWith(playerCards: updatedCards),
          s,
          extraBanner: ' • Freeze!',
        );

      case ActionCardType.budget100m: // POW-03 (during/after/preSim)
        _playerTeam.budgetMillions += AuctionRulesCalculator.budgetBoostM;
        return state.copyWith(
          playerCards: updatedCards,
          playerBudgetM: _playerTeam.budgetMillions,
          canSellReservePlayer: _core.canSellReserve(playerTeamId),
          lastEventBanner: 'Budget 100M: زادت ميزانيتك +100M',
        );

      case ActionCardType.discount: // POW-04 (afterRound)
        final pct = forcedWheelPercent ?? ((1 + _rng.nextInt(10)) * 10);
        final refund =
            AuctionRulesCalculator.percentageAmountM(state.lastRoundPriceM, pct);
        _playerTeam.budgetMillions += refund;
        return state.copyWith(
          playerCards: updatedCards,
          playerBudgetM: _playerTeam.budgetMillions,
          lastEventBanner: 'Discount $pct%: استرددت ${refund}M',
        );

      case ActionCardType.joker: // POW-05 (afterRound / preSim)
        SquadSlot? ownSlot = ownSlotId != null
            ? state.playerSquad.allSlots
                .where((s) => s.id == ownSlotId && !s.isEmpty)
                .firstOrNull
            : null;
        SquadSlot? oppSlot = opponentSlotId != null
            ? state.opponentSquad.allSlots
                .where((s) => s.id == opponentSlotId && !s.isEmpty)
                .firstOrNull
            : null;
        // Auto-pick best same-position upgrade if caller didn't pass explicit slots.
        if (ownSlot == null || oppSlot == null) {
          for (final os in state.opponentSquad.allSlots.where((s) => !s.isEmpty)) {
            final match = state.playerSquad.allSlots
                .where((ms) =>
                    !ms.isEmpty &&
                    ms.occupant!.player.position == os.occupant!.player.position &&
                    os.occupant!.effectiveOvr > ms.occupant!.effectiveOvr)
                .firstOrNull;
            if (match != null) {
              ownSlot = match;
              oppSlot = os;
              break;
            }
          }
        }
        if (ownSlot == null ||
            oppSlot == null ||
            ownSlot.occupant!.player.position !=
                oppSlot.occupant!.player.position) {
          return state.copyWith(
            lastEventBanner: 'Joker يحتاج لاعب عندك ولاعب عند الخصم في نفس المركز بالضبط.',
          );
        }
        final copied = oppSlot.occupant!.player;
        final updatedSquad = state.playerSquad.placeInSlot(
          ownSlot.id,
          ownSlot.occupant!.copyWith(player: copied),
        );
        return state.copyWith(
          playerCards: updatedCards,
          playerSquad: updatedSquad,
          lastEventBanner:
              'Joker: نسخت ${copied.nameEn} بدل ${ownSlot.occupant!.player.nameEn} والخصم احتفظ بلاعبه.',
        );

      case ActionCardType.wildCard: // POW-06 (preSim)
        if (_playerTeam.budgetMillions < AuctionRulesCalculator.wildCardCostM) {
          return state.copyWith(
            lastEventBanner: 'Wild Card يحتاج 50M على الأقل من ميزانيتك.',
          );
        }
        final filled = state.playerSquad.allSlots.where((s) => !s.isEmpty).toList();
        if (filled.isEmpty) return state;
        final target = ownSlotId != null
            ? filled.firstWhere((s) => s.id == ownSlotId, orElse: () => filled.first)
            : (List<SquadSlot>.of(filled)
              ..sort((a, b) =>
                  a.occupant!.effectiveOvr.compareTo(b.occupant!.effectiveOvr)))
                .first;
        final current = target.occupant!.player;
        final upgrade = _drawPlayer(
          group: current.group,
          exactPosition: current.position,
          minOvr: (current.ovr + 4).clamp(70, 97),
          maxOvr: (current.ovr + 8).clamp(70, 99),
          preferStrongest: true,
        );
        _playerTeam.budgetMillions -= AuctionRulesCalculator.wildCardCostM;
        final updatedSquad = state.playerSquad.placeInSlot(
          target.id,
          target.occupant!.copyWith(player: upgrade, weakenedByBankruptcy: false),
        );
        return state.copyWith(
          playerCards: updatedCards,
          playerBudgetM: _playerTeam.budgetMillions,
          playerSquad: updatedSquad,
          lastEventBanner:
              'Wild Card (-50M): تم تبديل ${current.nameEn} بـ ${upgrade.nameEn} (${upgrade.ovr})',
        );

      case ActionCardType.goldenHidden: // POW-07 (afterRound: upgrade revealed hidden)
        if (state.pendingPlayerToPlace != null &&
            state.pendingPlayerToPlace!.acquiredAsHidden) {
          final hid = state.pendingPlayerToPlace!.player;
          final upgraded = _drawPlayer(
            group: hid.group,
            exactPosition: hid.position,
            minOvr: (hid.ovr + 1).clamp(75, 97),
            preferStrongest: true,
          );
          return state.copyWith(
            playerCards: updatedCards,
            pendingPlayerToPlace: state.pendingPlayerToPlace!.copyWith(
              player: upgraded,
              acquiredAsHidden: false,
            ),
            lastEventBanner:
                'Golden Hidden: خفيّك ${hid.nameEn} اترقّى إلى ${upgraded.nameEn} (${upgraded.ovr})!',
          );
        }
        final hiddenSlot = state.playerSquad.allSlots
            .where((s) => !s.isEmpty && s.occupant!.acquiredAsHidden)
            .lastOrNull;
        if (hiddenSlot == null) {
          return state.copyWith(
            lastEventBanner: 'Golden Hidden يشتغل بعد ظهور لاعبك الخفي فقط.',
          );
        }
        final hid = hiddenSlot.occupant!.player;
        final upgraded = _drawPlayer(
          group: hid.group,
          exactPosition: hid.position,
          minOvr: (hid.ovr + 1).clamp(75, 97),
          preferStrongest: true,
        );
        final updatedSquad = state.playerSquad.placeInSlot(
          hiddenSlot.id,
          hiddenSlot.occupant!.copyWith(player: upgraded, acquiredAsHidden: false),
        );
        return state.copyWith(
          playerCards: updatedCards,
          playerSquad: updatedSquad,
          lastEventBanner:
              'Golden Hidden: خفيّك ${hid.nameEn} اترقّى إلى ${upgraded.nameEn} (${upgraded.ovr})!',
        );

      case ActionCardType.stealProtect: // POW-08 (preSim, 15s per player)
        final oppFilled =
            state.opponentSquad.allSlots.where((s) => !s.isEmpty).toList();
        final ownFilled =
            state.playerSquad.allSlots.where((s) => !s.isEmpty).toList();
        if (oppFilled.isEmpty || ownFilled.isEmpty) return state;

        final oppTarget = opponentSlotId != null
            ? oppFilled.firstWhere((s) => s.id == opponentSlotId,
                orElse: () => oppFilled.first)
            : (List<SquadSlot>.of(oppFilled)
              ..sort((a, b) =>
                  b.occupant!.effectiveOvr.compareTo(a.occupant!.effectiveOvr)))
                .first;

        // Hidden protect pick: AI protects its strongest player if not passed explicitly.
        final protectedId = opponentProtectedSlotId ??
            (List<SquadSlot>.of(oppFilled)
              ..sort((a, b) =>
                  b.occupant!.effectiveOvr.compareTo(a.occupant!.effectiveOvr)))
                .first
                .id;

        if (protectedId == oppTarget.id ||
            state.protectedOpponentPlayerIds
                .contains(_entityId(oppTarget.occupant!.player))) {
          return state.copyWith(
            playerCards: updatedCards,
            protectedOpponentPlayerIds: {
              ...state.protectedOpponentPlayerIds,
              _entityId(oppTarget.occupant!.player),
            },
            lastEventBanner:
                'Steal Protect: الخصم حمى ${oppTarget.occupant!.player.nameEn} — مفيش تبديل حصل!',
          );
        }

        final compatibleOwn = ownFilled
            .where((s) =>
                s.occupant!.player.position ==
                    oppTarget.occupant!.player.position ||
                s.group == oppTarget.group)
            .toList();
        if (compatibleOwn.isEmpty) {
          return state.copyWith(
            lastEventBanner: 'مفيش لاعب متوافق في نفس المجموعة للسرقة.',
          );
        }
        final ownTarget = ownSlotId != null
            ? compatibleOwn.firstWhere((s) => s.id == ownSlotId,
                orElse: () => compatibleOwn.first)
            : (List<SquadSlot>.of(compatibleOwn)
              ..sort((a, b) =>
                  a.occupant!.effectiveOvr.compareTo(b.occupant!.effectiveOvr)))
                .first;

        final stolen = oppTarget.occupant!;
        final given = ownTarget.occupant!;
        final newPlayerSquad = state.playerSquad.placeInSlot(ownTarget.id, stolen);
        final newOppSquad = state.opponentSquad.placeInSlot(oppTarget.id, given);
        return state.copyWith(
          playerCards: updatedCards,
          playerSquad: newPlayerSquad,
          opponentSquad: newOppSquad,
          protectedPlayerIds: {
            ...state.protectedPlayerIds,
            _entityId(stolen.player),
          },
          lastEventBanner:
              'Steal Protect: سرقت ${stolen.player.nameEn} وحميته مقابل ${given.player.nameEn}!',
        );

      case ActionCardType.hiddenReveal: // POW-09 (duringRound)
        return state.copyWith(
          playerCards: updatedCards,
          hiddenRevealedToPlayer: true,
          lastEventBanner: 'Hidden Reveal: تم كشف اللاعب المخفي لك وحدك طول الجولة!',
        );

      case ActionCardType.releaseClause: // POW-10 (duringRound, own turn)
        if (!_core.roundOpen || !state.isPlayersTurn) {
          return state.copyWith(
            lastEventBanner: 'الشرط الجزائي يتفعل أثناء دورك بس.',
          );
        }
        final clausePrice = state.roundKind == RoundKind.manager
            ? AuctionRulesCalculator.managerReleaseClauseM(
                state.featuredManager?.level ?? 4)
            : eng.releaseClausePrice(state.featuredPlayer?.categoryAr ?? '');
        if (_playerTeam.budgetMillions < clausePrice) {
          return state.copyWith(
            playerCards: updatedCards,
            lastEventBanner:
                'الشرط الجزائي (${clausePrice}M) أعلى من ميزانيتك الحالية.',
          );
        }
        final s = _core.settleDirect(
          winnerId: playerTeamId,
          price: clausePrice,
          customLoserOwed: 0,
        );
        return _applySettlement(
          state.copyWith(playerCards: updatedCards),
          s,
          extraBanner: ' • الشرط الجزائي (${clausePrice}M)!',
        );

      case ActionCardType.swapBench: // POW-11 (afterRound / preSim)
        SquadSlot? starter = ownSlotId != null
            ? state.playerSquad.starters
                .where((s) => s.id == ownSlotId && !s.isEmpty)
                .firstOrNull
            : null;
        SquadSlot? bench = opponentSlotId != null
            ? state.playerSquad.bench
                .where((s) => s.id == opponentSlotId && !s.isEmpty)
                .firstOrNull
            : null;
        if (starter == null || bench == null) {
          for (final b in state.playerSquad.bench.where((s) => !s.isEmpty)) {
            final st = state.playerSquad.starters
                .where((s) => !s.isEmpty && s.group == b.group)
                .firstOrNull;
            if (st != null) {
              starter = st;
              bench = b;
              break;
            }
          }
        }
        if (starter == null || bench == null || starter.group != bench.group) {
          return state.copyWith(
            lastEventBanner: 'Swap Bench يحتاج أساسي واحتياطي من نفس المجموعة.',
          );
        }
        var updatedSquad = state.playerSquad
            .placeInSlot(starter.id, bench.occupant!)
            .placeInSlot(bench.id, starter.occupant!);

        // Optional second pair
        if (secondOwnSlotId != null && secondBenchSlotId != null) {
          final st2 = updatedSquad.starters
              .where((s) => s.id == secondOwnSlotId && !s.isEmpty)
              .firstOrNull;
          final b2 = updatedSquad.bench
              .where((s) => s.id == secondBenchSlotId && !s.isEmpty)
              .firstOrNull;
          if (st2 != null && b2 != null && st2.group == b2.group) {
            updatedSquad = updatedSquad
                .placeInSlot(st2.id, b2.occupant!)
                .placeInSlot(b2.id, st2.occupant!);
          }
        }
        return state.copyWith(
          playerCards: updatedCards,
          playerSquad: updatedSquad,
          lastEventBanner:
              'Swap Bench: تم تبديل ${starter.occupant!.player.nameEn} مع ${bench.occupant!.player.nameEn}.',
        );

      case ActionCardType.doubleBid: // POW-12 (afterRound)
        final extra = state.opponentLastRoundPriceM
            .clamp(0, _opponentTeam.budgetMillions);
        _opponentTeam.budgetMillions -= extra;
        return state.copyWith(
          playerCards: updatedCards,
          opponentBudgetM: _opponentTeam.budgetMillions,
          lastEventBanner: 'Double Bid: خُصم ${extra}M إضافية من الخصم',
        );

      case ActionCardType.reroll: // POW-13 (duringRound)
        if (!_core.roundOpen ||
            state.roundKind != RoundKind.player ||
            state.featuredPlayer == null) {
          return state.copyWith(playerCards: updatedCards);
        }
        final stronger = _drawPlayer(
          group: state.featuredPlayer!.group,
          exactPosition: state.featuredPlayer!.position,
          minOvr: (state.featuredPlayer!.ovr + 4).clamp(75, 97),
          maxOvr: (state.featuredPlayer!.ovr + 8).clamp(75, 99),
          preferStrongest: true,
        );
        // Reset current round bids in core engine while keeping hidden unchanged.
        _core.visibleId = _entityId(stronger);
        _core.currentBid = 0;
        _core.leaderId = null;
        _core.turnTeamId = playerTeamId;
        return state.copyWith(
          playerCards: updatedCards,
          featuredPlayer: stronger,
          currentBidM: config.startingBidMillions,
          clearHighestBidder: true,
          isPlayersTurn: true,
          playerBidsThisRound: 0,
          opponentBidsThisRound: 0,
          auctioneerPose: AuctioneerPose.idle,
          auctioneerSpeech: 'Reroll! لاعب جديد على المنصة: ${stronger.nameEn}',
          lastEventBanner:
              'Reroll: تم تبديل اللاعب إلى ${stronger.nameEn} (${stronger.ovr}) والخفي ثابت',
        );

      case ActionCardType.tax: // POW-14 (afterRound)
        final pct = forcedWheelPercent ?? ((1 + _rng.nextInt(10)) * 10);
        final rawExtra = AuctionRulesCalculator.percentageAmountM(
            state.opponentLastRoundPriceM, pct);
        final charged = rawExtra.clamp(0, _opponentTeam.budgetMillions);
        _opponentTeam.budgetMillions -= charged;
        return state.copyWith(
          playerCards: updatedCards,
          opponentBudgetM: _opponentTeam.budgetMillions,
          lastEventBanner: 'Tax $pct%: خُصم ${charged}M من الخصم',
        );

      case ActionCardType.secretBid: // POW-15 (duringRound, 15s, 0M allowed, tie re-pick)
        if (!_core.roundOpen) return state;
        final myOffer = (secretBidPlayerM ?? 0).clamp(0, _playerTeam.budgetMillions);
        final oppOffer = (secretBidOpponentM ??
                (_opponentTeam.budgetMillions == 0
                    ? 0
                    : _rng.nextInt((_opponentTeam.budgetMillions ~/ 4).clamp(1, 120) + 1)))
            .clamp(0, _opponentTeam.budgetMillions);

        // Confirmed rule: tie re-opens selection without consuming card!
        if (myOffer == oppOffer) {
          return state.copyWith(
            lastEventBanner:
                'Secret Bid: تعادل عند ${myOffer}M — أعيدوا الاختيار!',
          );
        }
        final playerWins = myOffer > oppOffer;
        final winPrice = playerWins ? myOffer : oppOffer;
        final s = _core.settleDirect(
          winnerId: playerWins ? playerTeamId : opponentTeamId,
          price: winPrice,
        );
        return _applySettlement(
          state.copyWith(playerCards: updatedCards),
          s,
          extraBanner:
              ' • Secret Bid (أنت ${myOffer}M / الخصم ${oppOffer}M)!',
        );

      case ActionCardType.sabotage: // POW-16 (afterRound)
        final oppFilled =
            state.opponentSquad.allSlots.where((s) => !s.isEmpty).toList();
        if (oppFilled.isEmpty) return state;
        oppFilled.sort(
            (a, b) => b.occupant!.acquiredRound.compareTo(a.occupant!.acquiredRound));
        final latest = oppFilled.first;
        if (state.protectedOpponentPlayerIds
            .contains(_entityId(latest.occupant!.player))) {
          return state.copyWith(
            lastEventBanner: 'أحدث لاعب عند الخصم محمي ومينفعش يتخرب.',
          );
        }
        final cur = latest.occupant!.player;
        final weaker = _drawPlayer(
          group: cur.group,
          exactPosition: cur.position,
          minOvr: (cur.ovr - 8).clamp(50, 95),
          maxOvr: (cur.ovr - 4).clamp(50, 95),
          preferWeakest: true,
        );
        final newOppSquad = state.opponentSquad.placeInSlot(
          latest.id,
          latest.occupant!.copyWith(player: weaker),
        );
        return state.copyWith(
          playerCards: updatedCards,
          opponentSquad: newOppSquad,
          lastEventBanner:
              'Sabotage: تم إضعاف ${cur.nameEn} عند الخصم إلى ${weaker.nameEn} (${weaker.ovr})!',
        );

      case ActionCardType.legendPlayer:
        return state;
    }
  }

  /// Manual swap card usage: replaces the exact slot chosen by the user in the horizontal bar.
  AuctionState useLegendCard(
      AuctionState state, String cardId, String targetSlotId) {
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

extension _IterableOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
  T? get lastOrNull => isEmpty ? null : last;
}
