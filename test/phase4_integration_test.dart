import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:mercato/core/models/player_pool_filter.dart';
import 'package:mercato/core/repositories/catalog_repository.dart';
import 'package:mercato/core/repositories/mercato_engine_adapter.dart';
import 'package:mercato/features/billion_auction/domain/ai_bidder_strategy.dart';
import 'package:mercato/features/billion_auction/domain/auction_card.dart';
import 'package:mercato/features/billion_auction/domain/auction_engine.dart';
import 'package:mercato/features/billion_auction/domain/auction_state.dart';
import 'package:mercato/features/billion_auction/domain/match_simulator.dart';
import 'package:mercato_engine/mercato_engine.dart' as eng;

MercatoCatalog _loadRealCatalogFromDisk() {
  final playersRaw =
      jsonDecode(File('assets/data/players.json').readAsStringSync()) as List;
  final managersRaw =
      jsonDecode(File('assets/data/managers.json').readAsStringSync()) as List;
  final clubsRaw =
      jsonDecode(File('assets/data/clubs.json').readAsStringSync()) as List;
  final registryRaw =
      jsonDecode(File('assets/data/asset_registry.json').readAsStringSync())
          as List;

  final players = playersRaw
      .map((e) => eng.Player.fromJson(e as Map<String, dynamic>))
      .map(MercatoEngineAdapter.toPlayerItem)
      .toList(growable: false);
  final managers = managersRaw
      .map((e) => eng.Manager.fromJson(e as Map<String, dynamic>))
      .map(MercatoEngineAdapter.toManagerItem)
      .toList(growable: false);
  final clubs = clubsRaw
      .map((e) => eng.Club.fromJson(e as Map<String, dynamic>))
      .map(MercatoEngineAdapter.toClubItem)
      .toList(growable: false);
  final registry = eng.AssetRegistry(
    registryRaw.map((e) => eng.AssetEntry.fromJson(e as Map<String, dynamic>)),
  );

  return MercatoCatalog(
    players: players,
    clubs: clubs,
    managers: managers,
    assetRegistry: registry,
  );
}

void main() {
  late MercatoCatalog realCatalog;

  setUpAll(() {
    realCatalog = _loadRealCatalogFromDisk();
  });

  test('Adapter loads all 1690 players, 188 managers, 200 clubs, 2238 registry and excludes 22 REVIEW from playable draws', () {
    expect(realCatalog.players.length, 1690);
    expect(realCatalog.managers.length, 188);
    expect(realCatalog.clubs.length, 200);
    expect(realCatalog.assetRegistry?.length, 2238);

    // 15 REVIEW players, 6 REVIEW managers, 1 REVIEW club = 22 REVIEW excluded from playable pools
    expect(realCatalog.playablePlayers.length, 1675);
    expect(realCatalog.playableManagers.length, 182);
    expect(realCatalog.playableClubs.length, 199);
  });

  test('Timers match confirmed rules: 20s bidding, 15s Secret Bid, 15s/player Steal Protect', () {
    final engine = AuctionEngine(
      catalog: realCatalog,
      poolFilter: PlayerPoolFilter.allPools().first,
      aiStrategy: SmartAiBidderStrategy(random: Random(7)),
      random: Random(7),
    );
    expect(engine.turnSeconds, 20);
    expect(engine.secretBidSeconds, 15);
    expect(engine.stealProtectSecondsPerPlayer, 15);
  });

  test('POW-01..16 card mappings match confirmed Drive reports', () {
    final byId = {
      for (final c in AuctionCard.allActionTemplates()) c.id: c,
    };
    expect(byId.length, 16);
    expect(byId['POW-05']!.timing, CardTiming.afterOrPreSim);
    expect(byId['POW-07']!.type, ActionCardType.goldenHidden);
    expect(byId['POW-07']!.timing, CardTiming.afterRound);
    expect(byId['POW-08']!.type, ActionCardType.stealProtect);
    expect(byId['POW-09']!.type, ActionCardType.hiddenReveal);
    expect(byId['POW-09']!.timing, CardTiming.duringRound);
    expect(byId['POW-11']!.type, ActionCardType.swapBench);
    expect(byId['POW-11']!.timing, CardTiming.afterOrPreSim);
  });

  test('Confirmed settlement, bankruptcy (owed >= budget), shortfall bands, and reserve sale', () {
    final a = eng.TeamState('A', 200);
    final b = eng.TeamState('B', 50);
    final core = eng.AuctionEngine([a, b], rng: Random(1));
    core.startRound(visibleId: 'LEG-157', hiddenId: 'GLD-001', firstTurnTeamId: 'A');
    core.bid('A', 101);
    // Opponent budget (50) <= bid (101) -> instant resolution!
    expect(core.shouldAutoResolve, true);
    final s = core.resolveInstant();
    expect(s.winnerId, 'A');
    expect(s.winnerPays, 101);
    // floor(101 / 2) = 50; exact equality owed (50) >= budget (50) triggers bankruptcy!
    expect(s.loserOwed, 50);
    expect(s.loserPays, 50);
    expect(s.loserShortfall, 0);
    expect(s.loserBankrupt, true);
    expect(b.budgetMillions, 0);
    expect(b.bankrupt, true);
    expect(s.hiddenDowngradeDrop, inInclusiveRange(3, 5));
    expect(s.existingDowngradeBand?.minDrop, 3);
    expect(s.existingDowngradeBand?.maxDrop, 4);

    // Reserve sale when budget == 0: refunds floor(50 / 2) = 25, replacement paid = 0
    expect(core.canSellReserve('B'), true);
    final sale = core.sellReservePlayer(
      teamId: 'B',
      soldPlayerId: 'GLD-001',
      replacementPlayerId: 'SLV-001',
    );
    expect(sale.refundMillions, 25);
    expect(b.budgetMillions, 25);
    expect(b.paidByPlayerId['SLV-001'], 0);
    expect(core.canSellReserve('B'), false);
  });

  test('Shortfall bands: <=30 (3-4), <=60 (4-6), >60 (6-8) and both-zero instant draw', () {
    expect(eng.DowngradeBand.forShortfall(30).minDrop, 3);
    expect(eng.DowngradeBand.forShortfall(30).maxDrop, 4);
    expect(eng.DowngradeBand.forShortfall(31).minDrop, 4);
    expect(eng.DowngradeBand.forShortfall(60).maxDrop, 6);
    expect(eng.DowngradeBand.forShortfall(61).minDrop, 6);
    expect(eng.DowngradeBand.forShortfall(120).maxDrop, 8);

    final z1 = eng.TeamState('A', 0);
    final z2 = eng.TeamState('B', 0);
    final core = eng.AuctionEngine([z1, z2], rng: Random(2));
    core.startRound(visibleId: 'LEG-001', hiddenId: 'GLD-002', firstTurnTeamId: 'A');
    expect(core.bothBudgetsZero, true);
    final s = core.resolveBothZeroRound();
    expect(s.winnerPays, 0);
    expect(s.loserPays, 0);
    expect(s.loserBankrupt, false);
  });

  test('Full 20-round playable loop against AI + reproducible seeded MatchSimulation', () {
    final engine = AuctionEngine(
      catalog: realCatalog,
      poolFilter: PlayerPoolFilter.allPools().first,
      aiStrategy: SmartAiBidderStrategy(
        difficulty: eng.AiDifficulty.hard,
        random: Random(99),
      ),
      random: Random(99),
    );

    var state = engine.startMatch(opponentType: MatchOpponentType.ai);
    state = engine.beginBidding(state);

    var safety = 0;
    while (state.phase != RoundPhase.preMatchCardsAndTactics && safety < 400) {
      safety++;
      if (state.phase == RoundPhase.bidding) {
        if (state.isPlayersTurn) {
          final minBid = engine.minNextBid();
          final maxBid = engine.maxPlayerBid();
          if (maxBid >= minBid && state.playerBidsThisRound == 0 && state.round.isOdd) {
            state = engine.submitPlayerBidLocked(state, minBid);
          } else {
            state = engine.foldPlayer(state);
          }
        } else {
          state = engine.runAiResponse(state);
        }
      } else if (state.phase == RoundPhase.roundTransition) {
        state = engine.completeRoundTransition(state);
      } else if (state.phase == RoundPhase.placePlayer) {
        final pending = state.pendingPlayerToPlace!;
        final slots = state.playerSquad.availableSlotsFor(pending.player.group);
        expect(slots, isNotEmpty,
            reason: 'Must always have a legal same-line slot in round ${state.round}');
        state = engine.placePlayerInSlot(state, slots.first.id);
      }
    }

    expect(state.phase, RoundPhase.preMatchCardsAndTactics);
    expect(state.playerSquad.filledCount, 18);
    expect(state.opponentSquad.filledCount, 18);
    expect(state.playerSquad.manager, isNotNull);
    expect(state.opponentSquad.manager, isNotNull);
    expect(state.playerSquad.club, isNotNull);
    expect(state.opponentSquad.club, isNotNull);

    // Zero duplicate players across both squads
    final allIds = [
      ...state.playerSquad.allSlots.map((s) => s.occupant!.player.id),
      ...state.opponentSquad.allSlots.map((s) => s.occupant!.player.id),
    ];
    expect(allIds.toSet().length, 36);

    // Both squads pass mercato_engine Squad validation (11 starters / 7 bench, 2/2/2/1)
    expect(MercatoEngineAdapter.toEngineSquad(state.playerSquad).isValid, true);
    expect(MercatoEngineAdapter.toEngineSquad(state.opponentSquad).isValid, true);

    // Seeded MatchSimulation is 100% reproducible
    final sim1 = MatchSimulator.simulate(
      home: state.playerSquad,
      away: state.opponentSquad,
      homeTactic: MatchTactic.balanced,
      awayTactic: MatchTactic.balanced,
      seed: 20261220,
    );
    final sim2 = MatchSimulator.simulate(
      home: state.playerSquad,
      away: state.opponentSquad,
      homeTactic: MatchTactic.balanced,
      awayTactic: MatchTactic.balanced,
      seed: 20261220,
    );
    expect(sim1.homeGoals, sim2.homeGoals);
    expect(sim1.awayGoals, sim2.awayGoals);
    expect(sim1.events.length, sim2.events.length);
    expect(sim1.motm?.id, sim2.motm?.id);
  });
}
