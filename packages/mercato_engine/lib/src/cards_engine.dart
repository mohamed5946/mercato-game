/// POW cards engine (PHASE3) — pure Dart, no Widgets/UI.
///
/// The 16 card effects below are the ones confirmed from Drive. Where the
/// confirmed text leaves a mechanical detail open, the choice made here is
/// marked "ASSUMPTION" so it can be flipped in one place:
///  * POW-02 Freeze: "بشرط مزايدة واحدة" = the activator has placed at
///    least one bid this round; settlement then mirrors a normal pass
///    (winner pays the last price, opponent takes the hidden player and
///    pays floor(price/2)).
///  * POW-03 Budget100M: usable in any phase before the match simulation.
///  * POW-05 Joker / POW-11 SwapBench: final-preparation (pre-simulation).
///  * POW-08 StealProtect: a same-position SWAP (squad sizes stay 11/7);
///    the stolen player becomes protected against Steal/Sabotage.
///  * POW-10 ReleaseClause: clause prices per category are NEW tuning
///    (table below); the opponent takes the hidden player for free.
///  * POW-12/14: charges are capped at the opponent's remaining budget
///    (the shortfall is reported, budget never goes negative from a card).
///  * POW-13 Reroll: turn resets to the activator after bids are cancelled.
///  * POW-15 SecretBid: tie goes to the activator; settlement mirrors a
///    normal pass (loser takes hidden, pays floor(winningBid/2)).
///  * Replacement picks (06/13 strongest in the +4..+8 band, 16 weakest in
///    the -8..-4 band, 07 strongest available) come from the shared pool;
///    replaced players return to the pool. A Joker copy gets a suffixed id
///    so squad duplicate checks stay meaningful; the opponent keeps his.
import 'dart:math';

import 'squad_engine.dart';

/// When a card may be activated.
enum CardPhase { duringAuction, afterRound, preSimulation }

class CardException implements Exception {
  final String message;
  CardException(this.message);
  @override
  String toString() => 'CardException: $message';
}

class CardDefinition {
  final String id; // POW-01 .. POW-16
  final String nameEn;
  final String nameAr;
  final Set<CardPhase> phases;
  final String effectAr;
  const CardDefinition(
      this.id, this.nameEn, this.nameAr, this.phases, this.effectAr);
}

const powCards = <CardDefinition>[
  CardDefinition('POW-01', 'Budget Refund', 'استرداد الميزانية',
      {CardPhase.afterRound}, 'استرد 50% من سعر لاعبك بعد الجولة'),
  CardDefinition('POW-02', 'Freeze', 'التجميد', {CardPhase.duringAuction},
      'انهِ المزايدة واكسب بآخر سعر بشرط مزايدة واحدة منك والميزانية تكفي'),
  CardDefinition(
      'POW-03',
      'Budget 100M',
      'مية مليون',
      {CardPhase.duringAuction, CardPhase.afterRound, CardPhase.preSimulation},
      '+100M لميزانيتك حتى لو عدّت المليار'),
  CardDefinition('POW-04', 'Discount', 'الخصم', {CardPhase.afterRound},
      'عجلة استرداد 10–100% من سعر لاعبك بعد الجولة'),
  CardDefinition(
      'POW-05',
      'Joker',
      'الجوكر',
      {CardPhase.afterRound, CardPhase.preSimulation},
      'انسخ لاعب خصم في نفس المركز بدل لاعبك والخصم يحتفظ بلاعبه'),
  CardDefinition('POW-06', 'Wild Card', 'البطاقة البرية',
      {CardPhase.preSimulation},
      'ادفع 50M وبدّل لاعبك بلاعب أقوى نفس المركز بفرق 4–8 قبل المحاكاة'),
  CardDefinition('POW-07', 'Golden Hidden', 'الخفي الذهبي',
      {CardPhase.afterRound},
      'بعد ظهور لاعبك الخفي بدّله بأقوى لاعب في نفس المركز'),
  CardDefinition('POW-08', 'Steal & Protect', 'سرقة وحماية',
      {CardPhase.preSimulation},
      'اسرق لاعب خصم (تبديل نفس المركز) واحمِه، قبل المحاكاة في نافذة 15 ثانية لكل لاعب'),
  CardDefinition('POW-09', 'Hidden Reveal', 'كشف الخفي',
      {CardPhase.duringAuction}, 'شوف اللاعب الخفي لوحدك أثناء المزايدة'),
  CardDefinition('POW-10', 'Release Clause', 'الشرط الجزائي',
      {CardPhase.duringAuction},
      'عرض حسب فئة اللاعب، اقبله في دورك واشترِ فورًا أثناء المزايدة'),
  CardDefinition(
      'POW-11',
      'Swap Bench',
      'تبديل الدكة',
      {CardPhase.afterRound, CardPhase.preSimulation},
      'بدّل أساسي أو اتنين باحتياطي من نفس مجموعة الخط'),
  CardDefinition('POW-12', 'Double Bid', 'مضاعفة السعر',
      {CardPhase.afterRound}, 'ضاعف سعر لاعب الخصم بعد الجولة'),
  CardDefinition('POW-13', 'Reroll', 'إعادة السحب',
      {CardPhase.duringAuction},
      'غيّر لاعب المزاد بأقوى نفس المركز بفرق 4–8، المزايدات تتلغي والخفي ثابت'),
  CardDefinition('POW-14', 'Tax', 'الضريبة', {CardPhase.afterRound},
      'عجلة إضافة 10–100% على سعر لاعب الخصم بعد الجولة'),
  CardDefinition('POW-15', 'Secret Bid', 'المزايدة السرية',
      {CardPhase.duringAuction},
      'عرض سري نهائي في 15 ثانية، الأعلى يكسب'),
  CardDefinition('POW-16', 'Sabotage', 'التخريب', {CardPhase.afterRound},
      'غيّر أحدث لاعب عند الخصم بأضعف لاعب نفس المركز بفرق 4–8'),
];

CardDefinition powCardById(String id) => powCards.firstWhere((c) => c.id == id,
    orElse: () => throw CardException('unknown card $id'));

/// Release-clause price (millions) by player category. NEW tuning values —
/// the confirmed text only says the offer depends on the category.
const releaseClausePrices = <String, int>{
  'اسطوري': 250,
  'حالي اسطوري': 250,
  'معتزل': 180,
  'حالي بريميم': 150,
  'جولد': 100,
  'معتزل تحت 86': 80,
  'سيلفر': 60,
};
const releaseClauseDefaultPrice = 100;
int releaseClausePrice(String category) =>
    releaseClausePrices[category] ?? releaseClauseDefaultPrice;

/// A player owned by a team, with what was paid for him and his slot.
class OwnedPlayer {
  SquadPlayer player;
  int pricePaid;
  bool starter;
  bool hidden;
  OwnedPlayer(this.player,
      {this.pricePaid = 0, this.starter = true, this.hidden = false});
  String get id => player.id;
}

class CardTeam {
  final String id;
  int budgetMillions;
  final List<OwnedPlayer> owned = [];
  final Set<String> protectedIds = {};
  final Map<String, int> hand = {};
  CardTeam(this.id, this.budgetMillions);

  OwnedPlayer? byId(String playerId) {
    for (final o in owned) {
      if (o.id == playerId) return o;
    }
    return null;
  }

  OwnedPlayer? get mostRecent => owned.isEmpty ? null : owned.last;
  void giveCard(String cardId) => hand[cardId] = (hand[cardId] ?? 0) + 1;
  bool hasCard(String cardId) => (hand[cardId] ?? 0) > 0;

  Squad toSquad() => Squad.of(
        owned.where((o) => o.starter).map((o) => o.player).toList(),
        owned.where((o) => !o.starter).map((o) => o.player).toList(),
      );
}

/// Live auction snapshot the during-auction cards act on. The caller keeps
/// this in sync with AuctionEngine (or builds it from it each activation).
class AuctionView {
  SquadPlayer visible;
  SquadPlayer hidden;
  int currentBid;
  String? leaderId;
  String turnTeamId;
  bool open;
  bool isBenchRound;
  final Map<String, int> bidsByTeam = {};
  AuctionView({
    required this.visible,
    required this.hidden,
    required this.turnTeamId,
    this.currentBid = 0,
    this.leaderId,
    this.open = true,
    this.isBenchRound = false,
  });
}

/// Everything an activation needs. [pool] is the shared replacement pool
/// (players not owned by either team); effects mutate it.
class CardContext {
  final CardTeam self;
  final CardTeam opponent;
  final CardPhase phase;
  final AuctionView? auction;
  final List<SquadPlayer> pool;
  final Random rng;

  /// Seconds already spent inside the 15s-per-player pre-simulation window (POW-08).
  int secondsIntoPreSimWindow = 0;

  /// Seconds already spent inside the 15s secret-bid window (POW-15).
  int secretBidElapsedSeconds = 0;

  /// Teams allowed to see the hidden player (POW-09 adds only the activator).
  final Set<String> revealedHiddenTo = {};

  /// Set when a card ended the round (POW-02/10/15).
  String? roundWinnerId;

  CardContext({
    required this.self,
    required this.opponent,
    required this.phase,
    required this.pool,
    this.auction,
    Random? rng,
  }) : rng = rng ?? Random();
}

class CardParams {
  final String? ownPlayerId;
  final String? opponentPlayerId;
  final String? secondOwnPlayerId; // POW-11 second swap pair
  final String? secondBenchPlayerId;
  final int? secretBidSelf; // POW-15
  final int? secretBidOpponent;
  final String? opponentProtectedPlayerId; // POW-08 hidden protect choice

  /// Deterministic wheel result for tests/replays (10..100 step 10).
  final int? forcedWheelPercent;
  const CardParams({
    this.ownPlayerId,
    this.opponentPlayerId,
    this.secondOwnPlayerId,
    this.secondBenchPlayerId,
    this.secretBidSelf,
    this.secretBidOpponent,
    this.opponentProtectedPlayerId,
    this.forcedWheelPercent,
  });
}

class CardResult {
  final String cardId;
  final String messageAr;
  final Map<String, Object?> data;
  const CardResult(this.cardId, this.messageAr, [this.data = const {}]);
}

class CardsEngine {
  /// Validates phase + hand, applies the effect, and only then consumes the
  /// card — a rejected activation never eats the card or half-applies.
  CardResult activate(String cardId, CardContext ctx,
      [CardParams params = const CardParams()]) {
    final def = powCardById(cardId);
    if (!def.phases.contains(ctx.phase)) {
      throw CardException(
          '$cardId (${def.nameEn}) cannot be played in phase ${ctx.phase.name}');
    }
    if (!ctx.self.hasCard(cardId)) {
      throw CardException('${ctx.self.id} does not hold $cardId');
    }
    final result = switch (cardId) {
      'POW-01' => _budgetRefund(ctx, params),
      'POW-02' => _freeze(ctx),
      'POW-03' => _budget100(ctx),
      'POW-04' => _discount(ctx, params),
      'POW-05' => _joker(ctx, params),
      'POW-06' => _wildCard(ctx, params),
      'POW-07' => _goldenHidden(ctx, params),
      'POW-08' => _stealProtect(ctx, params),
      'POW-09' => _hiddenReveal(ctx),
      'POW-10' => _releaseClause(ctx),
      'POW-11' => _swapBench(ctx, params),
      'POW-12' => _doubleBid(ctx, params),
      'POW-13' => _reroll(ctx),
      'POW-14' => _tax(ctx, params),
      'POW-15' => _secretBid(ctx, params),
      'POW-16' => _sabotage(ctx),
      _ => throw CardException('unimplemented card $cardId'),
    };
    if (result.data['tie'] != true) {
      ctx.self.hand[cardId] = ctx.self.hand[cardId]! - 1;
    }
    return result;
  }

  // ---- helpers -----------------------------------------------------------

  AuctionView _openAuction(CardContext ctx) {
    final a = ctx.auction;
    if (a == null || !a.open) throw CardException('no open auction round');
    return a;
  }

  OwnedPlayer _ownTarget(CardContext ctx, CardParams p) {
    final t = p.ownPlayerId == null
        ? ctx.self.mostRecent
        : ctx.self.byId(p.ownPlayerId!);
    if (t == null) throw CardException('no own player to target');
    return t;
  }

  OwnedPlayer _oppTarget(CardContext ctx, CardParams p) {
    final t = p.opponentPlayerId == null
        ? ctx.opponent.mostRecent
        : ctx.opponent.byId(p.opponentPlayerId!);
    if (t == null) throw CardException('no opponent player to target');
    return t;
  }

  int _wheel(CardContext ctx, CardParams p) {
    final forced = p.forcedWheelPercent;
    if (forced != null) {
      if (forced < 10 || forced > 100 || forced % 10 != 0) {
        throw CardException('wheel percent must be 10..100 step 10');
      }
      return forced;
    }
    return (ctx.rng.nextInt(10) + 1) * 10; // 10,20,...,100
  }

  /// Pool candidates for [position] with power in [minPower, maxPower],
  /// excluding anyone already owned or on the auction table.
  List<SquadPlayer> _candidates(
      CardContext ctx, String position, int minPower, int maxPower) {
    final taken = <String>{
      ...ctx.self.owned.map((o) => o.id),
      ...ctx.opponent.owned.map((o) => o.id),
      if (ctx.auction != null) ctx.auction!.visible.id,
      if (ctx.auction != null) ctx.auction!.hidden.id,
    };
    return ctx.pool
        .where((p) =>
            p.position == position &&
            p.power >= minPower &&
            p.power <= maxPower &&
            !taken.contains(p.id))
        .toList();
  }

  /// Strongest pool player of [position] whose power is [minDiff]..[maxDiff]
  /// above [basePower]. Null when the band is empty.
  SquadPlayer? _strongerInBand(
      CardContext ctx, String position, int basePower, int minDiff, int maxDiff) {
    final c = _candidates(ctx, position, basePower + minDiff, basePower + maxDiff)
      ..sort((a, b) => b.power.compareTo(a.power));
    return c.isEmpty ? null : c.first;
  }

  /// Ends the round: [winner] takes the visible player paying [price],
  /// the other team takes the hidden player paying [loserPays].
  void _settle(CardContext ctx, CardTeam winner, int price, int loserPays) {
    final a = _openAuction(ctx);
    final loser = winner.id == ctx.self.id ? ctx.opponent : ctx.self;
    winner.budgetMillions -= price;
    loser.budgetMillions -= loserPays;
    winner.owned.add(OwnedPlayer(a.visible,
        pricePaid: price, starter: !a.isBenchRound));
    loser.owned.add(OwnedPlayer(a.hidden,
        pricePaid: loserPays, starter: !a.isBenchRound, hidden: true));
    a.open = false;
    ctx.roundWinnerId = winner.id;
  }

  int _chargeCapped(CardTeam team, int amount) {
    final charged = amount <= 0
        ? 0
        : (team.budgetMillions <= 0
            ? 0
            : (amount < team.budgetMillions ? amount : team.budgetMillions));
    team.budgetMillions -= charged;
    return charged;
  }

  // ---- the 16 effects ----------------------------------------------------

  CardResult _budgetRefund(CardContext ctx, CardParams p) {
    final t = _ownTarget(ctx, p);
    final refund = t.pricePaid ~/ 2; // 50%, floored like loserPays
    ctx.self.budgetMillions += refund;
    return CardResult('POW-01', 'استرددت $refund مليون (50% من سعر ${t.id})',
        {'playerId': t.id, 'refund': refund});
  }

  CardResult _freeze(CardContext ctx) {
    final a = _openAuction(ctx);
    if ((a.bidsByTeam[ctx.self.id] ?? 0) < 1) {
      throw CardException('Freeze needs at least one bid from you first');
    }
    if (a.currentBid <= 0) throw CardException('no bid to freeze at');
    if (ctx.self.budgetMillions < a.currentBid) {
      throw CardException(
          'budget ${ctx.self.budgetMillions} below last price ${a.currentBid}');
    }
    final price = a.currentBid;
    _settle(ctx, ctx.self, price, price ~/ 2);
    return CardResult('POW-02', 'جمّدت المزايدة وكسبت بـ$price مليون',
        {'price': price, 'winnerId': ctx.self.id});
  }

  CardResult _budget100(CardContext ctx) {
    ctx.self.budgetMillions += 100; // no cap: may pass one billion
    return CardResult('POW-03', '+100 مليون لميزانيتك',
        {'budget': ctx.self.budgetMillions});
  }

  CardResult _discount(CardContext ctx, CardParams p) {
    final t = _ownTarget(ctx, p);
    final pct = _wheel(ctx, p);
    final refund = t.pricePaid * pct ~/ 100;
    ctx.self.budgetMillions += refund;
    return CardResult('POW-04', 'عجلة الخصم $pct%: استرددت $refund مليون',
        {'playerId': t.id, 'percent': pct, 'refund': refund});
  }

  CardResult _joker(CardContext ctx, CardParams p) {
    if (p.ownPlayerId == null || p.opponentPlayerId == null) {
      throw CardException('Joker needs ownPlayerId and opponentPlayerId');
    }
    final own = ctx.self.byId(p.ownPlayerId!);
    final opp = ctx.opponent.byId(p.opponentPlayerId!);
    if (own == null) throw CardException('${p.ownPlayerId} is not yours');
    if (opp == null) {
      throw CardException('${p.opponentPlayerId} is not the opponent\'s');
    }
    if (own.player.position != opp.player.position) {
      throw CardException('Joker copy must be the same position');
    }
    final copyId = '${opp.id}#copy-${ctx.self.id}';
    if (ctx.self.byId(copyId) != null) {
      throw CardException('you already hold a copy of ${opp.id}');
    }
    final replaced = own.player;
    own.player = opp.player.copyWith(id: copyId);
    ctx.pool.add(replaced);
    return CardResult(
        'POW-05', 'نسخت ${opp.id} بدل ${replaced.id} والخصم احتفظ بلاعبه',
        {'copiedId': opp.id, 'replacedId': replaced.id});
  }

  CardResult _wildCard(CardContext ctx, CardParams p) {
    final t = _ownTarget(ctx, p);
    if (ctx.self.budgetMillions < 50) {
      throw CardException('Wild Card costs 50M, budget is lower');
    }
    final cand =
        _strongerInBand(ctx, t.player.position, t.player.power, 4, 8);
    if (cand == null) {
      throw CardException(
          'no ${t.player.position} player 4–8 stronger than ${t.id} in pool');
    }
    ctx.self.budgetMillions -= 50;
    ctx.pool.remove(cand);
    final replaced = t.player;
    t.player = cand;
    ctx.pool.add(replaced);
    return CardResult(
        'POW-06', 'دفعت 50 مليون وبدّلت ${replaced.id} بـ${cand.id}',
        {'replacedId': replaced.id, 'newId': cand.id, 'cost': 50});
  }

  CardResult _goldenHidden(CardContext ctx, CardParams p) {
    final t = p.ownPlayerId == null
        ? ctx.self.owned.where((o) => o.hidden).lastOrNull
        : ctx.self.byId(p.ownPlayerId!);
    if (t == null || !t.hidden) {
      throw CardException('Golden Hidden needs your revealed hidden player');
    }
    final cand = _strongerInBand(ctx, t.player.position, t.player.power, 1, 99);
    if (cand == null) {
      throw CardException(
          'no stronger ${t.player.position} than ${t.id} in pool');
    }
    ctx.pool.remove(cand);
    final replaced = t.player;
    t.player = cand;
    t.hidden = false;
    ctx.pool.add(replaced);
    return CardResult(
        'POW-07', 'خفيّك ${replaced.id} بقى ${cand.id} (أقوى ${cand.position})',
        {'replacedId': replaced.id, 'newId': cand.id});
  }

  CardResult _stealProtect(CardContext ctx, CardParams p) {
    if (ctx.secondsIntoPreSimWindow > 15) {
      throw CardException('the 15-second steal window has closed');
    }
    if (p.ownPlayerId == null || p.opponentPlayerId == null) {
      throw CardException('Steal needs ownPlayerId and opponentPlayerId');
    }
    final own = ctx.self.byId(p.ownPlayerId!);
    final opp = ctx.opponent.byId(p.opponentPlayerId!);
    if (own == null) throw CardException('${p.ownPlayerId} is not yours');
    if (opp == null) {
      throw CardException('${p.opponentPlayerId} is not the opponent\'s');
    }
    if (own.player.position != opp.player.position &&
        own.player.line != opp.player.line) {
      throw CardException('steal swap must be the same position or line group');
    }
    if (p.opponentProtectedPlayerId != null &&
        p.opponentProtectedPlayerId == opp.id) {
      ctx.opponent.protectedIds.add(opp.id);
      return CardResult(
          'POW-08', 'الخصم حمى ${opp.id} — مفيش تبديل حصل',
          {'blocked': true, 'protectedId': opp.id});
    }
    if (ctx.opponent.protectedIds.contains(opp.id)) {
      throw CardException('${opp.id} is protected and cannot be stolen');
    }
    final ownPlayer = own.player, oppPlayer = opp.player;
    own.player = oppPlayer;
    opp.player = ownPlayer;
    ctx.opponent.protectedIds.remove(ownPlayer.id);
    ctx.self.protectedIds.add(oppPlayer.id);
    return CardResult(
        'POW-08', 'سرقت ${oppPlayer.id} وحميته، وراح للخصم ${ownPlayer.id}',
        {'stolenId': oppPlayer.id, 'givenId': ownPlayer.id});
  }

  CardResult _hiddenReveal(CardContext ctx) {
    final a = _openAuction(ctx);
    ctx.revealedHiddenTo.add(ctx.self.id); // only the activator sees him
    return CardResult('POW-09', 'الخفي هو ${a.hidden.id} — ليك لوحدك',
        {'hiddenId': a.hidden.id, 'revealedTo': ctx.self.id});
  }

  CardResult _releaseClause(CardContext ctx) {
    final a = _openAuction(ctx);
    if (a.turnTeamId != ctx.self.id) {
      throw CardException('Release Clause can only be accepted on your turn');
    }
    final price = releaseClausePrice(a.visible.category);
    if (ctx.self.budgetMillions < price) {
      throw CardException(
          'clause price $price above budget ${ctx.self.budgetMillions}');
    }
    _settle(ctx, ctx.self, price, 0);
    return CardResult(
        'POW-10', 'فعّلت الشرط الجزائي واشتريت ${a.visible.id} بـ$price مليون',
        {'price': price, 'category': a.visible.category});
  }

  CardResult _swapBench(CardContext ctx, CardParams p) {
    if (p.ownPlayerId == null || p.opponentPlayerId == null) {
      throw CardException(
          'SwapBench needs ownPlayerId (starter) and opponentPlayerId (bench)');
    }
    final pairs = <List<String>>[
      [p.ownPlayerId!, p.opponentPlayerId!],
      if (p.secondOwnPlayerId != null && p.secondBenchPlayerId != null)
        [p.secondOwnPlayerId!, p.secondBenchPlayerId!],
    ];
    if (pairs.length == 2 &&
        pairs[0].toSet().intersection(pairs[1].toSet()).isNotEmpty) {
      throw CardException('the two swaps must involve four distinct players');
    }
    // Validate everything before flipping any slot (atomic).
    final squad = ctx.self.toSquad();
    try {
      for (final pair in pairs) {
        squad.swapStarterBench(pair[0], pair[1]);
      }
    } on SquadException catch (e) {
      throw CardException(e.message);
    }
    for (final pair in pairs) {
      ctx.self.byId(pair[0])!.starter = false;
      ctx.self.byId(pair[1])!.starter = true;
    }
    return CardResult('POW-11', 'بدّلت ${pairs.length} أساسي بالدكة',
        {'swaps': pairs.length});
  }

  CardResult _doubleBid(CardContext ctx, CardParams p) {
    final t = _oppTarget(ctx, p);
    final extra = t.pricePaid;
    final charged = _chargeCapped(ctx.opponent, extra);
    t.pricePaid += extra; // price doubled even if budget capped the charge
    return CardResult(
        'POW-12', 'سعر ${t.id} اتضاعف: الخصم دفع $charged مليون زيادة',
        {'playerId': t.id, 'extra': extra, 'charged': charged});
  }

  CardResult _reroll(CardContext ctx) {
    final a = _openAuction(ctx);
    final cand =
        _strongerInBand(ctx, a.visible.position, a.visible.power, 4, 8);
    if (cand == null) {
      throw CardException(
          'no ${a.visible.position} player 4–8 stronger than ${a.visible.id} in pool');
    }
    final replaced = a.visible;
    ctx.pool.remove(cand);
    ctx.pool.add(replaced);
    a.visible = cand; // hidden stays exactly as it was
    a.currentBid = 0;
    a.leaderId = null;
    a.bidsByTeam.clear();
    a.turnTeamId = ctx.self.id;
    return CardResult(
        'POW-13', 'لاعب المزاد بقى ${cand.id} والمزايدات اتلغت والخفي ثابت',
        {'replacedId': replaced.id, 'newId': cand.id});
  }

  CardResult _tax(CardContext ctx, CardParams p) {
    final t = _oppTarget(ctx, p);
    final pct = _wheel(ctx, p);
    final tax = t.pricePaid * pct ~/ 100;
    final charged = _chargeCapped(ctx.opponent, tax);
    t.pricePaid += tax;
    return CardResult(
        'POW-14', 'عجلة الضريبة $pct%: الخصم دفع $charged مليون على ${t.id}',
        {'playerId': t.id, 'percent': pct, 'tax': tax, 'charged': charged});
  }

  CardResult _secretBid(CardContext ctx, CardParams p) {
    final a = _openAuction(ctx);
    if (ctx.secretBidElapsedSeconds > 15) {
      throw CardException('the 15-second secret-bid window has closed');
    }
    final mine = p.secretBidSelf, theirs = p.secretBidOpponent;
    if (mine == null && theirs == null) {
      throw CardException('Secret Bid needs at least one secret offer');
    }
    if (mine != null && mine < 0) {
      throw CardException('secret offer cannot be negative');
    }
    if (theirs != null && theirs < 0) {
      throw CardException('opponent secret offer cannot be negative');
    }
    if (mine != null && mine > ctx.self.budgetMillions) {
      throw CardException('your secret offer exceeds your budget');
    }
    if (theirs != null && theirs > ctx.opponent.budgetMillions) {
      throw CardException('opponent secret offer exceeds their budget');
    }
    // Confirmed rule: whoever doesn't submit loses; tie re-opens selection.
    if (mine != null && theirs != null && mine == theirs) {
      return CardResult(
        'POW-15',
        'تعادل في المزايدة السرية ($mine مليون) — أعيدوا الاختيار',
        {'tie': true, 'amount': mine},
      );
    }
    final selfWins = theirs == null || (mine != null && mine > theirs);
    final winner = selfWins ? ctx.self : ctx.opponent;
    final price = selfWins ? (mine ?? 0) : (theirs ?? 0);
    _settle(ctx, winner, price, price ~/ 2);
    return CardResult(
        'POW-15',
        'المزايدة السرية: ${winner.id} كسب بـ$price مليون (انت ${mine ?? '-'} / الخصم ${theirs ?? '-'})',
        {'winnerId': winner.id, 'price': price, 'visibleId': a.visible.id});
  }

  CardResult _sabotage(CardContext ctx) {
    final t = ctx.opponent.mostRecent;
    if (t == null) throw CardException('opponent has no player to sabotage');
    if (ctx.opponent.protectedIds.contains(t.id)) {
      throw CardException('${t.id} is protected and cannot be sabotaged');
    }
    final c = _candidates(
        ctx, t.player.position, t.player.power - 8, t.player.power - 4)
      ..sort((a, b) => a.power.compareTo(b.power)); // weakest in the band
    if (c.isEmpty) {
      throw CardException(
          'no ${t.player.position} player 4–8 weaker than ${t.id} in pool');
    }
    final cand = c.first;
    ctx.pool.remove(cand);
    final replaced = t.player;
    t.player = cand;
    ctx.pool.add(replaced);
    return CardResult(
        'POW-16', 'أحدث لاعب عند الخصم ${replaced.id} بقى ${cand.id}',
        {'replacedId': replaced.id, 'newId': cand.id});
  }
}

extension<T> on Iterable<T> {
  T? get lastOrNull => isEmpty ? null : last;
}
