import 'dart:math';
import '../lib/mercato_engine.dart';

int passed = 0;
void check(bool c, String name) {
  if (!c) throw StateError('FAIL: $name');
  passed++;
  print('ok - $name');
}

bool throws(void Function() f) {
  try {
    f();
    return false;
  } catch (_) {
    return true;
  }
}

SquadPlayer sp(String id, String pos, int power, [String cat = 'جولد']) =>
    SquadPlayer(id: id, position: pos, power: power, category: cat);

const xiPositions = ['GK', 'LB', 'CB', 'CB', 'RB', 'CM', 'CM', 'CAM', 'LW', 'RW', 'ST'];
const benchPositions = ['ST', 'ST', 'CM', 'CM', 'CB', 'CB', 'GK'];

Squad fullSquad(String prefix, int basePower) => Squad.of(
      [
        for (var i = 0; i < 11; i++)
          sp('$prefix-S$i', xiPositions[i], basePower + (i % 5))
      ],
      [
        for (var i = 0; i < 7; i++)
          sp('$prefix-B$i', benchPositions[i], basePower - 4 + (i % 3))
      ],
    );

CardTeam teamWith(String id, int budget, List<OwnedPlayer> owned,
    List<String> cards) {
  final t = CardTeam(id, budget);
  t.owned.addAll(owned);
  for (final c in cards) {
    t.giveCard(c);
  }
  return t;
}

CardContext ctx(CardTeam self, CardTeam opp, CardPhase phase,
        {AuctionView? auction, List<SquadPlayer>? pool, int seed = 7}) =>
    CardContext(
        self: self,
        opponent: opp,
        phase: phase,
        auction: auction,
        pool: pool ?? [],
        rng: Random(seed));

void main() {
  final engine = CardsEngine();

  // ---------- card registry ----------
  check(powCards.length == 16, 'registry has 16 POW cards');
  check(
      powCards.map((c) => c.id).toSet().length == 16 &&
          powCards.first.id == 'POW-01' &&
          powCards.last.id == 'POW-16',
      'POW ids POW-01..POW-16 unique');
  check(powCards.every((c) => c.phases.isNotEmpty && c.nameEn.isNotEmpty),
      'every card has name + activation phase');

  // ---------- POW-01 Budget Refund ----------
  {
    final me = teamWith('ME', 500,
        [OwnedPlayer(sp('P1', 'ST', 90), pricePaid: 101)], ['POW-01']);
    final opp = teamWith('OP', 500, [], []);
    final r = engine.activate(
        'POW-01', ctx(me, opp, CardPhase.afterRound));
    check(r.data['refund'] == 50 && me.budgetMillions == 550,
        'POW-01 refunds 50% floored (101 -> 50)');
    check(!me.hasCard('POW-01'), 'POW-01 consumed after use');
    final me2 = teamWith('ME', 500,
        [OwnedPlayer(sp('P1', 'ST', 90), pricePaid: 100)], ['POW-01']);
    check(
        throws(() => engine.activate(
            'POW-01', ctx(me2, opp, CardPhase.duringAuction))) &&
            me2.hasCard('POW-01') &&
            me2.budgetMillions == 500,
        'POW-01 wrong phase rejected, card and budget untouched');
  }

  // ---------- POW-02 Freeze ----------
  {
    AuctionView auction() => AuctionView(
        visible: sp('V1', 'ST', 92),
        hidden: sp('H1', 'ST', 80),
        turnTeamId: 'OP',
        currentBid: 80,
        leaderId: 'OP')
      ..bidsByTeam['ME'] = 1
      ..bidsByTeam['OP'] = 1;
    final me = teamWith('ME', 500, [], ['POW-02']);
    final opp = teamWith('OP', 500, [], []);
    final a = auction();
    final r = engine.activate(
        'POW-02', ctx(me, opp, CardPhase.duringAuction, auction: a));
    check(
        r.data['price'] == 80 &&
            me.budgetMillions == 420 &&
            opp.budgetMillions == 460 &&
            me.byId('V1') != null &&
            opp.byId('H1') != null &&
            !a.open,
        'POW-02 freeze wins at last price, opponent hidden pays half');
    final meNoBid = teamWith('ME', 500, [], ['POW-02']);
    final a2 = auction()..bidsByTeam.remove('ME');
    check(
        throws(() => engine.activate('POW-02',
            ctx(meNoBid, opp, CardPhase.duringAuction, auction: a2))),
        'POW-02 rejected without one bid from activator');
    final mePoor = teamWith('ME', 79, [], ['POW-02']);
    check(
        throws(() => engine.activate('POW-02',
            ctx(mePoor, opp, CardPhase.duringAuction, auction: auction()))),
        'POW-02 rejected when budget below last price');
  }

  // ---------- POW-03 Budget 100M ----------
  {
    final me = teamWith('ME', 1000, [], ['POW-03']);
    engine.activate('POW-03', ctx(me, teamWith('OP', 0, [], []),
        CardPhase.duringAuction));
    check(me.budgetMillions == 1100, 'POW-03 +100M even above one billion');
  }

  // ---------- POW-04 Discount wheel ----------
  {
    final me = teamWith('ME', 100,
        [OwnedPlayer(sp('P1', 'CM', 88), pricePaid: 200)], ['POW-04']);
    final r = engine.activate('POW-04',
        ctx(me, teamWith('OP', 0, [], []), CardPhase.afterRound),
        const CardParams(forcedWheelPercent: 30));
    check(r.data['percent'] == 30 && me.budgetMillions == 160,
        'POW-04 wheel 30% of 200 refunds 60');
    final me2 = teamWith('ME', 100,
        [OwnedPlayer(sp('P1', 'CM', 88), pricePaid: 200)], ['POW-04']);
    check(
        throws(() => engine.activate(
            'POW-04',
            ctx(me2, teamWith('OP', 0, [], []), CardPhase.afterRound),
            const CardParams(forcedWheelPercent: 15))),
        'POW-04 wheel percent must be 10..100 step 10');
    // Unforced wheel stays inside 10..100 step 10 for many seeds.
    var wheelOk = true;
    for (var seed = 0; seed < 50; seed++) {
      final m = teamWith('ME', 0,
          [OwnedPlayer(sp('P1', 'CM', 88), pricePaid: 100)], ['POW-04']);
      final rr = engine.activate('POW-04',
          ctx(m, teamWith('OP', 0, [], []), CardPhase.afterRound, seed: seed));
      final pct = rr.data['percent'] as int;
      if (pct < 10 || pct > 100 || pct % 10 != 0) wheelOk = false;
    }
    check(wheelOk, 'POW-04 unforced wheel always 10..100 step 10');
  }

  // ---------- POW-05 Joker ----------
  {
    final me = teamWith(
        'ME', 100, [OwnedPlayer(sp('MY-ST', 'ST', 82))], ['POW-05']);
    final opp = teamWith(
        'OP', 100, [OwnedPlayer(sp('OP-ST', 'ST', 95))], []);
    engine.activate('POW-05', ctx(me, opp, CardPhase.preSimulation),
        const CardParams(ownPlayerId: 'MY-ST', opponentPlayerId: 'OP-ST'));
    check(
        me.owned.single.player.power == 95 &&
            me.owned.single.id == 'OP-ST#copy-ME' &&
            opp.byId('OP-ST') != null,
        'POW-05 copies opponent same-position player, opponent keeps his');
    final me2 = teamWith(
        'ME', 100, [OwnedPlayer(sp('MY-GK', 'GK', 82))], ['POW-05']);
    check(
        throws(() => engine.activate(
            'POW-05',
            ctx(me2, opp, CardPhase.preSimulation),
            const CardParams(
                ownPlayerId: 'MY-GK', opponentPlayerId: 'OP-ST'))),
        'POW-05 different position rejected');
  }

  // ---------- POW-06 Wild Card ----------
  {
    final pool = [sp('C1', 'LW', 86), sp('C2', 'LW', 90), sp('C3', 'LW', 95)];
    final me = teamWith(
        'ME', 200, [OwnedPlayer(sp('MY-LW', 'LW', 82))], ['POW-06']);
    final r = engine.activate(
        'POW-06',
        ctx(me, teamWith('OP', 0, [], []), CardPhase.preSimulation,
            pool: pool));
    check(
        r.data['newId'] == 'C2' && me.budgetMillions == 150,
        'POW-06 pays 50M, strongest in +4..+8 band (90, not 95)');
    final poor = teamWith(
        'ME', 49, [OwnedPlayer(sp('MY-LW', 'LW', 82))], ['POW-06']);
    check(
        throws(() => engine.activate(
            'POW-06',
            ctx(poor, teamWith('OP', 0, [], []), CardPhase.preSimulation,
                pool: [sp('C2', 'LW', 90)]))),
        'POW-06 rejected below 50M budget');
    final noCand = teamWith(
        'ME', 200, [OwnedPlayer(sp('MY-LW', 'LW', 82))], ['POW-06']);
    check(
        throws(() => engine.activate(
            'POW-06',
            ctx(noCand, teamWith('OP', 0, [], []), CardPhase.preSimulation,
                pool: [sp('C9', 'LW', 84)]))) &&
            noCand.budgetMillions == 200,
        'POW-06 no candidate in band: rejected, no charge');
  }

  // ---------- POW-07 Golden Hidden ----------
  {
    final pool = [sp('G1', 'CB', 88), sp('G2', 'CB', 93), sp('G3', 'ST', 99)];
    final me = teamWith('ME', 100,
        [OwnedPlayer(sp('HID', 'CB', 78), hidden: true)], ['POW-07']);
    final r = engine.activate('POW-07',
        ctx(me, teamWith('OP', 0, [], []), CardPhase.afterRound, pool: pool));
    check(r.data['newId'] == 'G2' && !me.owned.single.hidden,
        'POW-07 hidden replaced by strongest same position');
    final me2 = teamWith(
        'ME', 100, [OwnedPlayer(sp('VIS', 'CB', 78))], ['POW-07']);
    check(
        throws(() => engine.activate(
            'POW-07',
            ctx(me2, teamWith('OP', 0, [], []), CardPhase.afterRound,
                pool: [sp('G2', 'CB', 93)]))),
        'POW-07 non-hidden player rejected');
  }

  // ---------- POW-08 Steal & Protect ----------
  {
    final me = teamWith(
        'ME', 100, [OwnedPlayer(sp('MY-CM', 'CM', 84))], ['POW-08']);
    final opp = teamWith(
        'OP', 100, [OwnedPlayer(sp('OP-CM', 'CM', 93))], []);
    engine.activate('POW-08', ctx(me, opp, CardPhase.preSimulation),
        const CardParams(ownPlayerId: 'MY-CM', opponentPlayerId: 'OP-CM'));
    check(
        me.byId('OP-CM') != null &&
            opp.byId('MY-CM') != null &&
            me.protectedIds.contains('OP-CM'),
        'POW-08 same-position steal swap + stolen player protected');
    final me2 = teamWith(
        'ME', 100, [OwnedPlayer(sp('MY-CM', 'CM', 84))], ['POW-08']);
    final oppProtected = teamWith(
        'OP', 100, [OwnedPlayer(sp('OP-CM', 'CM', 93))], [])
      ..protectedIds.add('OP-CM');
    check(
        throws(() => engine.activate(
            'POW-08',
            ctx(me2, oppProtected, CardPhase.preSimulation),
            const CardParams(
                ownPlayerId: 'MY-CM', opponentPlayerId: 'OP-CM'))),
        'POW-08 protected player cannot be stolen');
    final late = ctx(me2, opp, CardPhase.preSimulation)
      ..secondsIntoPreSimWindow = 16;
    check(
        throws(() => engine.activate('POW-08', late,
            const CardParams(
                ownPlayerId: 'MY-CM', opponentPlayerId: 'OP-CM'))),
        'POW-08 rejected after the 15s window');
  }

  // ---------- POW-09 Hidden Reveal ----------
  {
    final a = AuctionView(
        visible: sp('V1', 'RW', 90), hidden: sp('H1', 'RW', 85),
        turnTeamId: 'ME');
    final me = teamWith('ME', 100, [], ['POW-09']);
    final c = ctx(me, teamWith('OP', 100, [], []),
        CardPhase.duringAuction, auction: a);
    final r = engine.activate('POW-09', c);
    check(
        r.data['hiddenId'] == 'H1' &&
            c.revealedHiddenTo.contains('ME') &&
            !c.revealedHiddenTo.contains('OP'),
        'POW-09 hidden revealed to activator only');
  }

  // ---------- POW-10 Release Clause ----------
  {
    AuctionView auction(String turn) => AuctionView(
        visible: sp('LEG', 'ST', 96, 'اسطوري'),
        hidden: sp('H1', 'ST', 80),
        turnTeamId: turn);
    final me = teamWith('ME', 600, [], ['POW-10']);
    final opp = teamWith('OP', 600, [], []);
    final r = engine.activate('POW-10',
        ctx(me, opp, CardPhase.duringAuction, auction: auction('ME')));
    check(
        r.data['price'] == releaseClausePrice('اسطوري') &&
            me.budgetMillions == 600 - releaseClausePrice('اسطوري') &&
            me.byId('LEG') != null &&
            opp.byId('H1') != null &&
            opp.budgetMillions == 600,
        'POW-10 clause by category buys instantly, opponent hidden free');
    final me2 = teamWith('ME', 600, [], ['POW-10']);
    check(
        throws(() => engine.activate(
            'POW-10',
            ctx(me2, opp, CardPhase.duringAuction, auction: auction('OP')))),
        'POW-10 rejected outside activator turn');
    final mePoor = teamWith('ME', 10, [], ['POW-10']);
    check(
        throws(() => engine.activate(
            'POW-10',
            ctx(mePoor, opp, CardPhase.duringAuction, auction: auction('ME')))),
        'POW-10 rejected when clause above budget');
  }

  // ---------- POW-11 Swap Bench ----------
  {
    CardTeam fullTeam() {
      final t = CardTeam('ME', 100);
      final s = fullSquad('ME', 85);
      for (final p in s.starters) {
        t.owned.add(OwnedPlayer(p, starter: true));
      }
      for (final p in s.bench) {
        t.owned.add(OwnedPlayer(p, starter: false));
      }
      t.giveCard('POW-11');
      return t;
    }

    final me = fullTeam();
    // ME-S10 = ST starter, ME-B0 = ST bench; ME-S5 = CM, ME-B2 = CM bench.
    engine.activate('POW-11', ctx(me, teamWith('OP', 0, [], []),
        CardPhase.preSimulation),
        const CardParams(
            ownPlayerId: 'ME-S10',
            opponentPlayerId: 'ME-B0',
            secondOwnPlayerId: 'ME-S5',
            secondBenchPlayerId: 'ME-B2'));
    check(
        !me.byId('ME-S10')!.starter &&
            me.byId('ME-B0')!.starter &&
            !me.byId('ME-S5')!.starter &&
            me.byId('ME-B2')!.starter &&
            me.toSquad().isValid,
        'POW-11 swaps two starters with same-line bench, squad stays valid');
    final me2 = fullTeam();
    check(
        throws(() => engine.activate(
            'POW-11',
            ctx(me2, teamWith('OP', 0, [], []), CardPhase.preSimulation),
            const CardParams(
                ownPlayerId: 'ME-S10', opponentPlayerId: 'ME-B6'))) &&
            me2.byId('ME-S10')!.starter,
        'POW-11 cross-line swap (ST vs GK) rejected atomically');
  }

  // ---------- POW-12 Double Bid ----------
  {
    final me = teamWith('ME', 100, [], ['POW-12']);
    final opp = teamWith('OP', 500,
        [OwnedPlayer(sp('OP1', 'ST', 92), pricePaid: 120)], []);
    final r = engine.activate(
        'POW-12', ctx(me, opp, CardPhase.afterRound));
    check(
        r.data['charged'] == 120 &&
            opp.budgetMillions == 380 &&
            opp.owned.single.pricePaid == 240,
        'POW-12 doubles opponent price and charges the extra');
    final me2 = teamWith('ME', 100, [], ['POW-12']);
    final oppPoor = teamWith('OP', 50,
        [OwnedPlayer(sp('OP1', 'ST', 92), pricePaid: 120)], []);
    final r2 = engine.activate(
        'POW-12', ctx(me2, oppPoor, CardPhase.afterRound));
    check(r2.data['charged'] == 50 && oppPoor.budgetMillions == 0,
        'POW-12 charge capped at opponent budget');
  }

  // ---------- POW-13 Reroll ----------
  {
    final a = AuctionView(
        visible: sp('V1', 'CAM', 84),
        hidden: sp('H1', 'CAM', 81),
        turnTeamId: 'OP',
        currentBid: 70,
        leaderId: 'OP')
      ..bidsByTeam['OP'] = 2;
    final me = teamWith('ME', 100, [], ['POW-13']);
    final pool = [sp('R1', 'CAM', 88), sp('R2', 'CAM', 91), sp('R3', 'CAM', 96)];
    final r = engine.activate(
        'POW-13',
        ctx(me, teamWith('OP', 100, [], []), CardPhase.duringAuction,
            auction: a, pool: pool));
    check(
        r.data['newId'] == 'R2' &&
            a.visible.id == 'R2' &&
            a.hidden.id == 'H1' &&
            a.currentBid == 0 &&
            a.leaderId == null &&
            a.bidsByTeam.isEmpty &&
            a.turnTeamId == 'ME',
        'POW-13 reroll stronger +4..+8, bids cancelled, hidden unchanged');
  }

  // ---------- POW-14 Tax ----------
  {
    final me = teamWith('ME', 100, [], ['POW-14']);
    final opp = teamWith('OP', 500,
        [OwnedPlayer(sp('OP1', 'RW', 91), pricePaid: 150)], []);
    final r = engine.activate('POW-14',
        ctx(me, opp, CardPhase.afterRound),
        const CardParams(forcedWheelPercent: 20));
    check(
        r.data['tax'] == 30 &&
            opp.budgetMillions == 470 &&
            opp.owned.single.pricePaid == 180,
        'POW-14 wheel 20% tax on opponent price');
  }

  // ---------- POW-15 Secret Bid ----------
  {
    AuctionView auction() => AuctionView(
        visible: sp('V1', 'ST', 93),
        hidden: sp('H1', 'ST', 82),
        turnTeamId: 'ME',
        currentBid: 60,
        leaderId: 'OP');
    final me = teamWith('ME', 500, [], ['POW-15']);
    final opp = teamWith('OP', 500, [], []);
    final r = engine.activate(
        'POW-15',
        ctx(me, opp, CardPhase.duringAuction, auction: auction()),
        const CardParams(secretBidSelf: 180, secretBidOpponent: 150));
    check(
        r.data['winnerId'] == 'ME' &&
            me.budgetMillions == 320 &&
            opp.budgetMillions == 410 &&
            me.byId('V1') != null &&
            opp.byId('H1') != null,
        'POW-15 higher secret offer wins, loser hidden pays half');
    final meTie = teamWith('ME', 500, [], ['POW-15']);
    final oppTie = teamWith('OP', 500, [], []);
    final tieAuction = auction();
    final rTie = engine.activate(
        'POW-15',
        ctx(meTie, oppTie, CardPhase.duringAuction, auction: tieAuction),
        const CardParams(secretBidSelf: 100, secretBidOpponent: 100));
    check(
        rTie.data['tie'] == true && tieAuction.open && meTie.hasCard('POW-15'),
        'POW-15 tie re-opens selection without consuming card');
    final meZero = teamWith('ME', 500, [], ['POW-15']);
    final oppZero = teamWith('OP', 500, [], []);
    final rZero = engine.activate(
        'POW-15',
        ctx(meZero, oppZero, CardPhase.duringAuction, auction: auction()),
        const CardParams(secretBidSelf: 0, secretBidOpponent: 10));
    check(rZero.data['winnerId'] == 'OP' && rZero.data['price'] == 10,
        'POW-15 allows 0M offer');
    final meOver = teamWith('ME', 90, [], ['POW-15']);
    check(
        throws(() => engine.activate(
            'POW-15',
            ctx(meOver, oppTie, CardPhase.duringAuction, auction: auction()),
            const CardParams(secretBidSelf: 100, secretBidOpponent: 50))),
        'POW-15 offer above budget rejected');
    final meLate = teamWith('ME', 500, [], ['POW-15']);
    final lateCtx = ctx(meLate, oppTie, CardPhase.duringAuction,
        auction: auction())
      ..secretBidElapsedSeconds = 16;
    check(
        throws(() => engine.activate('POW-15', lateCtx,
            const CardParams(secretBidSelf: 100, secretBidOpponent: 50))),
        'POW-15 rejected after the 15s window');
  }

  // ---------- POW-16 Sabotage ----------
  {
    final pool = [sp('W1', 'ST', 86), sp('W2', 'ST', 84), sp('W3', 'ST', 80)];
    final me = teamWith('ME', 100, [], ['POW-16']);
    final opp = teamWith('OP', 100, [
      OwnedPlayer(sp('OLD', 'GK', 90)),
      OwnedPlayer(sp('NEW', 'ST', 92)),
    ], []);
    final r = engine.activate('POW-16',
        ctx(me, opp, CardPhase.afterRound, pool: pool));
    check(
        r.data['replacedId'] == 'NEW' && r.data['newId'] == 'W2',
        'POW-16 most recent opponent player -> weakest in -8..-4 band');
    final me2 = teamWith('ME', 100, [], ['POW-16']);
    final oppProtected = teamWith(
        'OP', 100, [OwnedPlayer(sp('NEW', 'ST', 92))], [])
      ..protectedIds.add('NEW');
    check(
        throws(() => engine.activate(
            'POW-16',
            ctx(me2, oppProtected, CardPhase.afterRound,
                pool: [sp('W2', 'ST', 84)]))),
        'POW-16 protected player cannot be sabotaged');
    final me3 = teamWith('ME', 100, [], ['POW-16']);
    check(
        throws(() => engine.activate(
            'POW-16',
            ctx(me3, opp, CardPhase.afterRound, pool: [sp('W9', 'ST', 70)]))),
        'POW-16 no candidate in band rejected');
  }

  // ---------- squad engine ----------
  {
    final s = fullSquad('A', 88);
    check(s.isComplete && s.isValid, 'squad 11+7 complete and valid');
    check(
        s.totalStrength == s.starterPower + s.benchPowerHalf &&
            s.benchPowerHalf ==
                s.bench.fold(0, (sum, p) => sum + p.power) / 2,
        'strength = starters full + bench half');
    check(throws(() => Squad.of([sp('X', 'GK', 80), sp('X', 'CB', 80)], [])),
        'duplicate player in squad rejected');
    check(
        throws(() => Squad.of(
            [sp('G1', 'GK', 80), sp('G2', 'GK', 81)], [])),
        'second starting GK rejected (line max 1)');
    check(
        throws(() => Squad.of([], [
              sp('B1', 'ST', 80),
              sp('B2', 'ST', 80),
              sp('B3', 'ST', 80),
            ])),
        'bench quota: third bench attacker rejected (quota 2)');
    check(
        throws(() => Squad.of([
              for (var i = 0; i < 6; i++) sp('D$i', 'CB', 80)
            ], [])),
        'starter line max: sixth defender rejected');
    final partial = Squad.of([sp('G', 'GK', 80)], []);
    check(
        partial.validate().isEmpty &&
            partial.validate(requireComplete: true).isNotEmpty,
        'partial squad: no rule breach but incomplete when required');
    final swapSquad = fullSquad('S', 85);
    swapSquad.swapStarterBench('S-S10', 'S-B0'); // ST <-> ST
    check(swapSquad.isValid && swapSquad.isStarter('S-B0'),
        'same-line starter/bench swap keeps squad valid');
    check(throws(() => swapSquad.swapStarterBench('S-S10', 'S-B6')),
        'cross-line swap rejected in squad engine');
    final rep = fullSquad('R', 85);
    check(
        throws(() => rep.replace('R-S0', sp('R-B0', 'ST', 99))) &&
            rep.byId('R-S0') != null,
        'illegal replacement rolls back, squad uncorrupted');
    // autoPick chooses the strongest legal squad.
    final pool = <SquadPlayer>[
      for (var i = 0; i < 4; i++) sp('GK$i', 'GK', 80 + i),
      for (var i = 0; i < 10; i++) sp('DF$i', 'CB', 80 + i),
      for (var i = 0; i < 8; i++) sp('MF$i', 'CM', 80 + i),
      for (var i = 0; i < 8; i++) sp('AT$i', 'ST', 80 + i),
    ];
    final picked = autoPickSquad(pool);
    check(
        picked.isValid &&
            picked.starters.any((p) => p.id == 'AT7') &&
            picked.bench.any((p) => p.id == 'GK2'),
        'autoPickSquad builds valid strongest 11+7');
    check(throws(() => autoPickSquad([sp('ONLY', 'GK', 90)])),
        'autoPickSquad throws when pool cannot fill lines');
  }

  // ---------- AI engine ----------
  {
    AiContext aiCtx(
            {int power = 90,
            int budget = 1000,
            int minNext = 50,
            int round = 5,
            int remaining = 16,
            Map<Line, int>? owned}) =>
        AiContext(
          budgetMillions: budget,
          opponentBudgetMillions: 1000,
          currentBid: minNext - 1,
          minNextBid: minNext,
          visible: sp('V', 'ST', power),
          round: round,
          roundsRemaining: remaining,
          ownedByLine: owned ?? {Line.attack: 1},
        );
    final d1 = AiEngine(AiDifficulty.hard, rng: Random(42)).decide(aiCtx());
    final d2 = AiEngine(AiDifficulty.hard, rng: Random(42)).decide(aiCtx());
    check(
        d1.bid == d2.bid &&
            d1.amountMillions == d2.amountMillions &&
            d1.willingnessMillions == d2.willingnessMillions,
        'AI reproducible with same seed');
    check(d1.bid && d1.amountMillions >= 50 && d1.amountMillions <= 1000,
        'AI bids on elite player within budget');
    final broke = AiEngine(AiDifficulty.legend, rng: Random(1))
        .decide(aiCtx(budget: 40, minNext: 50));
    check(!broke.bid, 'AI passes when minimum bid exceeds budget');
    final elite = AiEngine(AiDifficulty.normal, rng: Random(3))
        .decide(aiCtx(power: 95));
    final weak = AiEngine(AiDifficulty.normal, rng: Random(3))
        .decide(aiCtx(power: 75));
    check(elite.willingnessMillions > weak.willingnessMillions * 2,
        'AI values elite far above weak (quadratic curve)');
    final needed = AiEngine(AiDifficulty.normal, rng: Random(3))
        .decide(aiCtx(owned: {Line.attack: 0}));
    final full = AiEngine(AiDifficulty.normal, rng: Random(3))
        .decide(aiCtx(owned: {Line.attack: 5}));
    check(needed.willingnessMillions > full.willingnessMillions,
        'AI pays more for a needed line than a full line');
    final early = AiEngine(AiDifficulty.hard, rng: Random(5))
        .decide(aiCtx(round: 1, remaining: 20));
    final last = AiEngine(AiDifficulty.hard, rng: Random(5))
        .decide(aiCtx(round: 20, remaining: 1));
    check(early.reserveMillions > 0 && last.reserveMillions == 0,
        'AI keeps reserve early, spends freely in last round');
    // Easy AI sometimes passes a bargain; hard AI never does.
    var easyPasses = 0, hardPasses = 0;
    for (var seed = 0; seed < 60; seed++) {
      if (!AiEngine(AiDifficulty.easy, rng: Random(seed))
          .decide(aiCtx(power: 92, minNext: 10))
          .bid) {
        easyPasses++;
      }
      if (!AiEngine(AiDifficulty.hard, rng: Random(seed))
          .decide(aiCtx(power: 92, minNext: 10))
          .bid) {
        hardPasses++;
      }
    }
    check(easyPasses > 0 && hardPasses == 0,
        'easy AI makes mistakes, hard AI does not ($easyPasses vs $hardPasses)');
    // AI never bids above budget across random contexts.
    var withinBudget = true;
    final rng = Random(99);
    for (var i = 0; i < 200; i++) {
      final budget = 20 + rng.nextInt(980);
      final d = AiEngine(AiDifficulty.values[rng.nextInt(4)], rng: rng)
          .decide(aiCtx(
              power: 65 + rng.nextInt(33),
              budget: budget,
              minNext: 1 + rng.nextInt(300),
              remaining: 1 + rng.nextInt(20)));
      if (d.bid && (d.amountMillions > budget || d.amountMillions < 1)) {
        withinBudget = false;
      }
    }
    check(withinBudget, 'AI bid always within budget (200 random contexts)');
    final ai = AiEngine(AiDifficulty.normal, rng: Random(1));
    check(
        ai.suggestCard(
                phase: CardPhase.duringAuction,
                hand: {'POW-03'},
                budgetMillions: 50) ==
            'POW-03',
        'AI card hint: cash card when broke');
    check(
        ai.suggestCard(
                phase: CardPhase.afterRound,
                hand: {'POW-12'},
                budgetMillions: 500,
                opponentLastPrice: 200) ==
            'POW-12',
        'AI card hint: double an expensive opponent buy');
  }

  // ---------- match simulation ----------
  {
    final home = fullSquad('H', 90);
    final away = fullSquad('A', 88);
    final m1 = MatchSimulation.simulate(home, away, seed: 1234);
    final m2 = MatchSimulation.simulate(home, away, seed: 1234);
    check(
        m1.scoreLine == m2.scoreLine &&
            m1.events.toString() == m2.events.toString() &&
            m1.manOfTheMatchId == m2.manOfTheMatchId &&
            m1.home.shots == m2.home.shots,
        'simulation reproducible with same seed');
    final scores = <String>{
      for (var seed = 0; seed < 30; seed++)
        MatchSimulation.simulate(home, away, seed: seed).scoreLine
    };
    check(scores.length > 3, 'different seeds produce varied matches');
    var sane = true;
    for (var seed = 0; seed < 100; seed++) {
      final m = MatchSimulation.simulate(home, away, seed: seed);
      final goalEvents =
          m.events.where((e) => e.type == MatchEventType.goal).length;
      if (m.home.shots < m.home.shotsOnTarget ||
          m.home.shotsOnTarget < m.home.goals ||
          m.away.shots < m.away.shotsOnTarget ||
          m.home.saves != m.away.shotsOnTarget - m.away.goals ||
          (m.home.possession + m.away.possession - 1).abs() > 1e-9 ||
          goalEvents != m.home.goals + m.away.goals ||
          m.events.any((e) => e.minute < 1 || e.minute > 90)) {
        sane = false;
      }
    }
    check(sane,
        'stats sane over 100 seeds (shots>=onTarget>=goals, saves, possession, events)');
    check(
        home.contains(m1.manOfTheMatchId) || away.contains(m1.manOfTheMatchId),
        'man of the match comes from one of the squads');
    // Stronger team wins more and scores more (fixed seeds, statistical).
    final strong = fullSquad('STR', 94);
    final weak = fullSquad('WEK', 72);
    var strongWins = 0, strongGoals = 0, weakGoals = 0;
    for (var seed = 0; seed < 100; seed++) {
      final m = MatchSimulation.simulate(strong, weak, seed: 5000 + seed);
      if (m.winner == 'home') strongWins++;
      strongGoals += m.home.goals;
      weakGoals += m.away.goals;
    }
    check(strongWins > 55 && strongGoals > weakGoals * 1.5,
        'stronger squad dominates (wins $strongWins/100, goals $strongGoals-$weakGoals)');
    // Even teams: plausible goal volume.
    var totalGoals = 0;
    for (var seed = 0; seed < 100; seed++) {
      final m = MatchSimulation.simulate(home, away, seed: 9000 + seed);
      totalGoals += m.home.goals + m.away.goals;
    }
    final avg = totalGoals / 100;
    check(avg > 1.2 && avg < 5.5,
        'even match goal average plausible (${avg.toStringAsFixed(2)})');
  }

  // ---------- integration: full 20-round game vs AI ----------
  {
    final rng = Random(2026);
    final human = TeamState('HUMAN', 1000);
    final aiTeam = TeamState('AI', 1000);
    final auction = AuctionEngine([human, aiTeam]);
    final ai = AiEngine(AiDifficulty.hard, rng: Random(77));
    // Player catalogue for this game: id -> (position, power).
    final catalogue = <String, SquadPlayer>{};
    SquadPlayer makePlayer(String id, String pos) {
      final p = sp(id, pos, 72 + rng.nextInt(25)); // 72..96
      catalogue[id] = p;
      return p;
    }

    var humanUsedCashCard = false;
    for (var round = 0; round < 20; round++) {
      final spec = roundSpecs[round];
      final String visibleId, hiddenId;
      SquadPlayer? visiblePlayer;
      if (spec.kind == RoundKind.player) {
        visiblePlayer = makePlayer('R${round + 1}-V', spec.position!);
        makePlayer('R${round + 1}-H', spec.position!);
        visibleId = visiblePlayer.id;
        hiddenId = 'R${round + 1}-H';
      } else {
        visibleId = spec.kind == RoundKind.manager ? 'MGR-V' : 'CLB-V';
        hiddenId = spec.kind == RoundKind.manager ? 'MGR-H' : 'CLB-H';
      }
      auction.startRound(
          visibleId: visibleId,
          hiddenId: hiddenId,
          firstTurnTeamId: round.isEven ? 'HUMAN' : 'AI');
      // Human plays POW-03 once, mid-game, through the cards engine.
      if (round == 4 && !humanUsedCashCard) {
        final ct = CardTeam('HUMAN', human.budgetMillions)..giveCard('POW-03');
        engine.activate(
            'POW-03',
            ctx(ct, CardTeam('AI', aiTeam.budgetMillions),
                CardPhase.duringAuction));
        check(ct.budgetMillions == human.budgetMillions + 100,
            'integration: POW-03 applied mid-game');
        human.budgetMillions = ct.budgetMillions;
        humanUsedCashCard = true;
      }
      var guard = 0;
      while (auction.roundOpen) {
        if (++guard > 500) throw StateError('auction round did not end');
        final turn = auction.turnTeamId!;
        if (turn == 'HUMAN') {
          final want = visiblePlayer != null &&
              visiblePlayer.power >= 82 &&
              auction.minNextBid <= 130 &&
              auction.minNextBid <= human.budgetMillions;
          if (want) {
            final amount = min(auction.minNextBid + 9,
                min(130, human.budgetMillions));
            auction.bid('HUMAN', max(amount, auction.minNextBid));
          } else {
            auction.pass('HUMAN');
          }
        } else {
          final ownedByLine = <Line, int>{};
          for (final id in aiTeam.playerIds) {
            final line = catalogue[id]!.line;
            ownedByLine[line] = (ownedByLine[line] ?? 0) + 1;
          }
          final decision = ai.decide(AiContext(
            budgetMillions: aiTeam.budgetMillions,
            opponentBudgetMillions: human.budgetMillions,
            currentBid: auction.currentBid,
            minNextBid: auction.minNextBid,
            visible: visiblePlayer ?? sp(visibleId, 'CM', 85),
            round: round + 1,
            roundsRemaining: 20 - round,
            ownedByLine: ownedByLine,
            isBenchRound: spec.bench,
          ));
          if (decision.bid) {
            auction.bid('AI', decision.amountMillions);
          } else {
            auction.pass('AI');
          }
        }
      }
    }
    check(auction.finished, 'integration: 20 rounds finished');
    check(
        human.playerIds.length == 18 &&
            aiTeam.playerIds.length == 18 &&
            human.managerId != null &&
            aiTeam.managerId != null &&
            human.clubId != null &&
            aiTeam.clubId != null,
        'integration: both teams got 18 players + manager + club');
    Squad squadOf(TeamState t) => Squad.of(
          t.playerIds.take(11).map((id) => catalogue[id]!).toList(),
          t.playerIds.skip(11).map((id) => catalogue[id]!).toList(),
        );
    final humanSquad = squadOf(human);
    final aiSquad = squadOf(aiTeam);
    check(humanSquad.isValid && aiSquad.isValid,
        'integration: both squads legal 11+7 with bench quota');
    final match = MatchSimulation.simulate(humanSquad, aiSquad, seed: 42);
    check(
        match.home.goals >= 0 &&
            match.away.goals >= 0 &&
            match.manOfTheMatchId.isNotEmpty,
        'integration: final match simulated ${match.scoreLine}, MOTM ${match.manOfTheMatchId}');
    print('integration budgets: HUMAN ${human.budgetMillions}M, '
        'AI ${aiTeam.budgetMillions}M; strengths '
        '${humanSquad.totalStrength.toStringAsFixed(1)} vs '
        '${aiSquad.totalStrength.toStringAsFixed(1)}; '
        'match ${match.scoreLine}');
  }

  print('ALL $passed PHASE3 TESTS PASSED');
}
