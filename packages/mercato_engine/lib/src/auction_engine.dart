import 'dart:math';

enum RoundKind { player, manager, club }

int halfMillions(int amount) {
  if (amount < 0) throw ArgumentError('INVALID_MONEY');
  return amount ~/ 2;
}

class AuctionConfig {
  final int budgetMillions;
  final int turnSeconds;
  final int secretBidSeconds;
  final int stealProtectSecondsPerPlayer;
  final int? maxBidMillions;
  final int startingBidMillions;

  const AuctionConfig({
    this.budgetMillions = 1000,
    this.turnSeconds = 20,
    this.secretBidSeconds = 15,
    this.stealProtectSecondsPerPlayer = 15,
    this.maxBidMillions,
    this.startingBidMillions = 1,
  });

  static const billion = AuctionConfig();
  static const classic = AuctionConfig(budgetMillions: 100);
}

class RoundSpec {
  final int round;
  final RoundKind kind;
  final String? position;
  final bool bench;

  const RoundSpec(this.round, this.kind, this.position, {this.bench = false});
}

const roundSpecs = <RoundSpec>[
  RoundSpec(1, RoundKind.player, 'GK'),
  RoundSpec(2, RoundKind.player, 'LB'),
  RoundSpec(3, RoundKind.player, 'CB'),
  RoundSpec(4, RoundKind.player, 'CB'),
  RoundSpec(5, RoundKind.player, 'RB'),
  RoundSpec(6, RoundKind.player, 'CM'),
  RoundSpec(7, RoundKind.player, 'CM'),
  RoundSpec(8, RoundKind.player, 'CAM'),
  RoundSpec(9, RoundKind.player, 'LW'),
  RoundSpec(10, RoundKind.player, 'RW'),
  RoundSpec(11, RoundKind.player, 'ST'),
  RoundSpec(12, RoundKind.player, 'ST', bench: true),
  RoundSpec(13, RoundKind.player, 'ST', bench: true),
  RoundSpec(14, RoundKind.player, 'CM', bench: true),
  RoundSpec(15, RoundKind.player, 'CM', bench: true),
  RoundSpec(16, RoundKind.player, 'CB', bench: true),
  RoundSpec(17, RoundKind.player, 'CB', bench: true),
  RoundSpec(18, RoundKind.player, 'GK', bench: true),
  RoundSpec(19, RoundKind.manager, null),
  RoundSpec(20, RoundKind.club, null),
];

class TeamState {
  final String id;
  int budgetMillions;
  final List<String> playerIds = [];
  final Map<String, int> paidByPlayerId = {};
  final Set<int> soldInRounds = {};
  bool bankrupt = false;
  String? managerId;
  String? clubId;

  TeamState(this.id, this.budgetMillions);
}

class DowngradeBand {
  final int minDrop;
  final int maxDrop;

  const DowngradeBand(this.minDrop, this.maxDrop);

  static DowngradeBand forShortfall(int shortfall) {
    if (shortfall <= 30) return const DowngradeBand(3, 4);
    if (shortfall <= 60) return const DowngradeBand(4, 6);
    return const DowngradeBand(6, 8);
  }
}

class Settlement {
  final String winnerId;
  final String loserId;
  final String visibleId;
  final String hiddenId;
  final int winnerPays;
  final int loserPays;
  final int loserOwed;
  final int loserShortfall;
  final bool loserBankrupt;
  final bool instantResolved;
  final int? hiddenDowngradeDrop;
  final DowngradeBand? existingDowngradeBand;

  const Settlement(
    this.winnerId,
    this.loserId,
    this.visibleId,
    this.hiddenId,
    this.winnerPays,
    this.loserPays, {
    int? loserOwed,
    this.loserShortfall = 0,
    this.loserBankrupt = false,
    this.instantResolved = false,
    this.hiddenDowngradeDrop,
    this.existingDowngradeBand,
  }) : loserOwed = loserOwed ?? loserPays;
}

class ReserveSaleResult {
  final String teamId;
  final String soldPlayerId;
  final String replacementPlayerId;
  final int refundMillions;
  final int roundIndex;

  const ReserveSaleResult({
    required this.teamId,
    required this.soldPlayerId,
    required this.replacementPlayerId,
    required this.refundMillions,
    required this.roundIndex,
  });
}

class AuctionEngine {
  final AuctionConfig config;
  final List<TeamState> teams;
  final Random _rng;
  final Set<String> _used = {};
  int roundIndex = 0;
  String? visibleId;
  String? hiddenId;
  String? turnTeamId;
  String? leaderId;
  int currentBid = 0;
  bool roundOpen = false;

  AuctionEngine(
    this.teams, {
    this.config = AuctionConfig.billion,
    Random? rng,
  }) : _rng = rng ?? Random();

  RoundSpec get spec => roundSpecs[roundIndex];
  bool get finished => roundIndex >= roundSpecs.length;
  Set<String> get usedIds => Set.unmodifiable(_used);

  void markUsed(String id) => _used.add(id);

  void startRound({
    required String visibleId,
    required String hiddenId,
    required String firstTurnTeamId,
  }) {
    if (finished) throw StateError('auction finished');
    if (visibleId == hiddenId) {
      throw ArgumentError('visible and hidden must differ');
    }
    for (final id in [visibleId, hiddenId]) {
      if (_used.contains(id)) throw ArgumentError('repeated entity: $id');
    }
    this.visibleId = visibleId;
    this.hiddenId = hiddenId;
    turnTeamId = firstTurnTeamId;
    leaderId = null;
    currentBid = 0;
    roundOpen = true;
  }

  /// Confirmed rule: if both teams have 0M at round open, pick random 50% winner
  /// and resolve immediately at price 0 with no bankruptcy.
  bool get bothBudgetsZero =>
      teams.length >= 2 && teams.every((t) => t.budgetMillions == 0);

  Settlement resolveBothZeroRound() {
    if (!roundOpen) throw StateError('round not open');
    if (!bothBudgetsZero) throw StateError('budgets are not both zero');
    final winnerIdx = _rng.nextBool() ? 0 : 1;
    final winner = teams[winnerIdx];
    final loser = teams[1 - winnerIdx];
    return _settle(
      winner: winner,
      loser: loser,
      price: 0,
      instantResolved: true,
    );
  }

  int get minNextBid =>
      leaderId == null ? config.startingBidMillions : currentBid + 1;

  int maxBidFor(String teamId) {
    final budget = teams.firstWhere((t) => t.id == teamId).budgetMillions;
    final cap = config.maxBidMillions;
    return cap == null ? budget : (cap < budget ? cap : budget);
  }

  /// Confirmed rule: instant resolution if bid hits MAX_BID_MILLIONS or
  /// opponent budget is <= currentBid (opponent needs strictly > currentBid).
  bool get shouldAutoResolve {
    if (!roundOpen || leaderId == null) return false;
    final cap = config.maxBidMillions;
    if (cap != null && currentBid >= cap) return true;
    final opponent = teams.firstWhere((t) => t.id != leaderId);
    return opponent.budgetMillions <= currentBid;
  }

  void bid(String teamId, int amountMillions) {
    if (!roundOpen) throw StateError('round not open');
    if (teamId != turnTeamId) throw StateError('not your turn');
    if (amountMillions < minNextBid) {
      throw ArgumentError('bid below minimum $minNextBid');
    }
    if (amountMillions > maxBidFor(teamId)) {
      throw ArgumentError('bid above maximum');
    }
    currentBid = amountMillions;
    leaderId = teamId;
    turnTeamId = teams.firstWhere((t) => t.id != teamId).id;
  }

  Settlement resolveInstant() {
    if (!roundOpen || leaderId == null) {
      throw StateError('no active bid to auto-resolve');
    }
    final winner = teams.firstWhere((t) => t.id == leaderId);
    final loser = teams.firstWhere((t) => t.id != leaderId);
    return _settle(
      winner: winner,
      loser: loser,
      price: currentBid,
      instantResolved: true,
    );
  }

  /// Settle a round externally (e.g. from Freeze / Release Clause / Secret Bid).
  Settlement settleDirect({
    required String winnerId,
    required int price,
    int? customLoserOwed,
  }) {
    if (!roundOpen) throw StateError('round not open');
    final winner = teams.firstWhere((t) => t.id == winnerId);
    final loser = teams.firstWhere((t) => t.id != winnerId);
    return _settle(
      winner: winner,
      loser: loser,
      price: price,
      customLoserOwed: customLoserOwed,
      instantResolved: true,
    );
  }

  Settlement pass(String teamId) {
    if (!roundOpen) throw StateError('round not open');
    if (teamId != turnTeamId) throw StateError('not your turn');
    final winnerId = leaderId ?? teams.firstWhere((t) => t.id != teamId).id;
    final price = leaderId == null ? 0 : currentBid;
    final winner = teams.firstWhere((t) => t.id == winnerId);
    final loser = teams.firstWhere((t) => t.id == teamId);
    return _settle(winner: winner, loser: loser, price: price);
  }

  Settlement _settle({
    required TeamState winner,
    required TeamState loser,
    required int price,
    int? customLoserOwed,
    bool instantResolved = false,
  }) {
    if (price > winner.budgetMillions) {
      throw StateError('INSUFFICIENT_BUDGET');
    }

    // 1. Winner pays full price, never marked bankrupt even if budget hits 0.
    winner.budgetMillions -= price;

    // 2. Loser pays min(owed, budget); bankruptcy triggers when owed > 0 && owed >= budget.
    final owed = customLoserOwed ?? halfMillions(price);
    final loserBudgetBefore = loser.budgetMillions;
    final paid = owed <= loserBudgetBefore ? owed : loserBudgetBefore;
    final shortfall = owed > loserBudgetBefore ? owed - loserBudgetBefore : 0;
    final isBankrupt = owed > 0 && owed >= loserBudgetBefore;

    loser.budgetMillions -= paid;
    int? hiddenDrop;
    DowngradeBand? existingBand;
    if (isBankrupt) {
      loser.bankrupt = true;
      hiddenDrop = 3 + _rng.nextInt(3); // 3..5
      existingBand = DowngradeBand.forShortfall(shortfall);
    }

    final vis = visibleId!;
    final hid = hiddenId!;
    _assign(winner, vis, price);
    _assign(loser, hid, paid);
    _used.addAll([vis, hid]);

    final s = Settlement(
      winner.id,
      loser.id,
      vis,
      hid,
      price,
      paid,
      loserOwed: owed,
      loserShortfall: shortfall,
      loserBankrupt: isBankrupt,
      instantResolved: instantResolved,
      hiddenDowngradeDrop: hiddenDrop,
      existingDowngradeBand: existingBand,
    );

    roundOpen = false;
    roundIndex++;
    visibleId = hiddenId = leaderId = turnTeamId = null;
    currentBid = 0;
    return s;
  }

  /// Confirmed rule: reserve sale only when budget == 0 and no sale in this round.
  /// Refund is floor(paid / 2); replacement gets paidMillions = 0 so it cannot be resold.
  bool canSellReserve(String teamId) {
    final team = teams.firstWhere((t) => t.id == teamId);
    if (team.budgetMillions != 0) return false;
    if (team.soldInRounds.contains(roundIndex)) return false;
    return team.paidByPlayerId.values.any((paid) => paid > 0);
  }

  ReserveSaleResult sellReservePlayer({
    required String teamId,
    required String soldPlayerId,
    required String replacementPlayerId,
  }) {
    final team = teams.firstWhere((t) => t.id == teamId);
    if (team.budgetMillions != 0) {
      throw StateError('RESERVE_SALE_REQUIRES_ZERO_BUDGET');
    }
    if (team.soldInRounds.contains(roundIndex)) {
      throw StateError('ALREADY_SOLD_THIS_ROUND');
    }
    final paid = team.paidByPlayerId[soldPlayerId] ?? 0;
    if (paid <= 0) {
      throw StateError('PLAYER_HAS_NO_PAID_VALUE');
    }
    final idx = team.playerIds.indexOf(soldPlayerId);
    if (idx < 0) {
      throw StateError('PLAYER_NOT_OWNED');
    }
    final refund = halfMillions(paid);
    team.playerIds[idx] = replacementPlayerId;
    team.paidByPlayerId.remove(soldPlayerId);
    team.paidByPlayerId[replacementPlayerId] = 0;
    team.budgetMillions = refund;
    team.soldInRounds.add(roundIndex);
    _used.add(replacementPlayerId);
    return ReserveSaleResult(
      teamId: teamId,
      soldPlayerId: soldPlayerId,
      replacementPlayerId: replacementPlayerId,
      refundMillions: refund,
      roundIndex: roundIndex,
    );
  }

  void _assign(TeamState t, String id, int paidMillions) {
    switch (spec.kind) {
      case RoundKind.player:
        t.playerIds.add(id);
        t.paidByPlayerId[id] = paidMillions;
        break;
      case RoundKind.manager:
        t.managerId = id;
        break;
      case RoundKind.club:
        t.clubId = id;
        break;
    }
  }
}

class GameEngine {
  final AuctionEngine auction;
  String phase = 'INTRO';

  GameEngine(
    List<TeamState> teams, {
    AuctionConfig config = AuctionConfig.billion,
  }) : auction = AuctionEngine(teams, config: config);

  void advance() {
    const flow = [
      'INTRO',
      'BIDDING',
      'REVEAL',
      'POST_ROUND',
      'PRE_SIMULATION',
      'FINAL_PREPARATION',
      'MATCH_SIMULATION',
      'MATCH_RESULTS',
      'TERMINAL',
    ];
    final i = flow.indexOf(phase);
    if (phase == 'BIDDING' && !auction.finished) {
      phase = 'REVEAL';
      return;
    }
    if (phase == 'POST_ROUND' && !auction.finished) {
      phase = 'BIDDING';
      return;
    }
    if (i >= 0 && i < flow.length - 1) phase = flow[i + 1];
  }
}
