/// AI opponent engine (PHASE3) — pure Dart, no UI.
///
/// This is NEW logic designed for this build; it does not claim to match
/// any original game's AI. Decision model, in order:
///
///  1. VALUE: a power→price curve (millions, at the 1000M budget scale,
///     rescaled for other budgets). Weak players are near-linear, elite
///     players grow quadratically — a 97 is worth ~5.6× an 80, not 1.2×.
///  2. NEED: how badly the AI's squad still needs this line (target squad
///     shape GK2/DEF6/MID5/ATT5 across starters+bench). A full line is
///     discounted; a line that must still be filled in few remaining
///     rounds gets an urgency premium.
///  3. HIDDEN DISCOUNT: losing still delivers the hidden player, so the
///     visible player is only worth a premium over that fallback (×0.85).
///  4. RESERVE: the AI keeps money for the rounds still to come
///     (difficulty-dependent); willingness is capped at budget − reserve.
///     Elite players (power ≥ 90) let hard/legend AI dip into the reserve.
///  5. NOISE / MISTAKES: difficulty scales valuation noise; easy AI also
///     sometimes passes on a good deal outright.
///  6. BID SHAPE: easy bids the minimum, harder levels jump-bid toward
///     their willingness to end auctions early and drain the opponent.
///
/// All randomness flows through the injected [Random], so a seeded AI is
/// fully reproducible.
import 'dart:math';

import 'cards_engine.dart';
import 'squad_engine.dart';

enum AiDifficulty { easy, normal, hard, legend }

class _Profile {
  final double noise; // ± fraction on valuation
  final double reserveFactor; // share of per-round budget kept back
  final double jumpFactor; // how far toward willingness a bid jumps
  final double mistakeChance; // pass despite a good price
  const _Profile(
      this.noise, this.reserveFactor, this.jumpFactor, this.mistakeChance);
}

const _profiles = <AiDifficulty, _Profile>{
  AiDifficulty.easy: _Profile(0.35, 0.25, 0.0, 0.18),
  AiDifficulty.normal: _Profile(0.18, 0.55, 0.25, 0.05),
  AiDifficulty.hard: _Profile(0.08, 0.8, 0.55, 0.0),
  AiDifficulty.legend: _Profile(0.03, 1.0, 0.8, 0.0),
};

/// Target owned counts per line for a full 18-man squad (11 + bench quota).
const aiTargetLineCounts = <Line, int>{
  Line.goalkeeper: 2,
  Line.defense: 6,
  Line.midfield: 5,
  Line.attack: 5,
};

class AiContext {
  final int budgetMillions;
  final int opponentBudgetMillions;
  final int currentBid;
  final int minNextBid;
  final SquadPlayer visible;
  final bool isBenchRound;

  /// 1-based current round and rounds left INCLUDING this one.
  final int round;
  final int roundsRemaining;

  /// Owned players per line so far (starters + bench).
  final Map<Line, int> ownedByLine;

  /// Total starting budget of the mode (1000 billion / 100 classic) — the
  /// value curve is defined at 1000 and rescaled by this.
  final int modeBudgetMillions;

  const AiContext({
    required this.budgetMillions,
    required this.opponentBudgetMillions,
    required this.currentBid,
    required this.minNextBid,
    required this.visible,
    required this.round,
    required this.roundsRemaining,
    required this.ownedByLine,
    this.isBenchRound = false,
    this.modeBudgetMillions = 1000,
  });
}

class AiDecision {
  final bool bid;
  final int amountMillions; // 0 when passing
  final int willingnessMillions; // AI's internal ceiling for this player
  final double valueEstimate;
  final double needMultiplier;
  final int reserveMillions;
  final String reasonAr;
  const AiDecision({
    required this.bid,
    required this.amountMillions,
    required this.willingnessMillions,
    required this.valueEstimate,
    required this.needMultiplier,
    required this.reserveMillions,
    required this.reasonAr,
  });
}

class AiEngine {
  final AiDifficulty difficulty;
  final Random rng;
  AiEngine(this.difficulty, {Random? rng}) : rng = rng ?? Random();

  _Profile get _p => _profiles[difficulty]!;

  /// Power→value curve in millions at the 1000M scale.
  static double powerValue(int power) {
    if (power <= 60) return 1;
    if (power <= 70) return (power - 60) * 2.0;
    final d = power - 70;
    return 20 + d * d * 0.55;
  }

  double _needMultiplier(AiContext ctx) {
    final line = ctx.visible.line;
    final owned = ctx.ownedByLine[line] ?? 0;
    final target = aiTargetLineCounts[line]!;
    if (owned >= target) return 0.55; // line already full
    final slotsLeft = target - owned;
    // Urgency grows when many slots of this line must be filled in the
    // rounds that remain (bench rounds included).
    final urgency = slotsLeft / max(1, ctx.roundsRemaining);
    var mult = 0.9 + min(0.45, urgency * 0.9);
    if (ctx.isBenchRound) mult *= 0.8; // bench power counts half
    return mult;
  }

  AiDecision decide(AiContext ctx) {
    final scale = ctx.modeBudgetMillions / 1000.0;
    final value = powerValue(ctx.visible.power) * scale;
    final need = _needMultiplier(ctx);
    // Losing still yields the hidden player: pay only the visible premium.
    var willingness = value * need * 0.85;
    // Valuation noise by difficulty.
    final noise = 1 + (rng.nextDouble() * 2 - 1) * _p.noise;
    willingness *= noise;

    // Reserve for later rounds.
    final laterRounds = max(0, ctx.roundsRemaining - 1);
    var reserve = laterRounds == 0
        ? 0
        : (ctx.budgetMillions / ctx.roundsRemaining * laterRounds *
                _p.reserveFactor)
            .round();
    // Elite players justify dipping into the reserve on hard+.
    if (ctx.visible.power >= 90 &&
        (difficulty == AiDifficulty.hard ||
            difficulty == AiDifficulty.legend)) {
      reserve = (reserve * 0.4).round();
    }
    final cap = max(0, ctx.budgetMillions - reserve);
    var ceiling = min(willingness.round(), cap);
    // Never value a player below the opening bid if we can afford it and
    // the line is still needed — avoids absurd instant passes on cheap lots.
    if (ceiling < ctx.minNextBid &&
        need >= 0.9 &&
        ctx.minNextBid <= cap &&
        ctx.visible.power >= 75) {
      ceiling = ctx.minNextBid;
    }

    AiDecision pass(String reason) => AiDecision(
          bid: false,
          amountMillions: 0,
          willingnessMillions: ceiling,
          valueEstimate: value,
          needMultiplier: need,
          reserveMillions: reserve,
          reasonAr: reason,
        );

    if (ctx.minNextBid > ctx.budgetMillions) {
      return pass('الميزانية متكفيش أقل مزايدة');
    }
    if (ctx.minNextBid > ceiling) {
      return pass(
          'السعر ${ctx.minNextBid} فوق تقديري $ceiling لقوة ${ctx.visible.power}');
    }
    if (rng.nextDouble() < _p.mistakeChance) {
      return pass('تردد وعدّى الجولة (غلطة صعوبة سهلة)');
    }
    // Bid shape: jump part of the way to the ceiling on harder levels.
    final gap = ceiling - ctx.minNextBid;
    var amount = ctx.minNextBid + (gap * _p.jumpFactor * rng.nextDouble()).round();
    if (amount < ctx.minNextBid) amount = ctx.minNextBid;
    if (amount > ceiling) amount = ceiling;
    if (amount > ctx.budgetMillions) amount = ctx.budgetMillions;
    return AiDecision(
      bid: true,
      amountMillions: amount,
      willingnessMillions: ceiling,
      valueEstimate: value,
      needMultiplier: need,
      reserveMillions: reserve,
      reasonAr:
          'قيمة ~${value.round()} × احتياج ${need.toStringAsFixed(2)}، سقف $ceiling، مزايدة $amount',
    );
  }

  /// Simple documented card heuristics: returns a POW id the AI would play
  /// now, or null. Deliberately conservative — cards are one-shot resources.
  String? suggestCard({
    required CardPhase phase,
    required Set<String> hand,
    required int budgetMillions,
    int currentBid = 0,
    bool aiHasBid = false,
    bool aiIsLeader = false,
    int opponentLastPrice = 0,
    int ownLastPrice = 0,
  }) {
    bool has(String id) => hand.contains(id);
    // Cash first when broke: +100M unlocks every later decision.
    if (has('POW-03') && budgetMillions < 80) return 'POW-03';
    switch (phase) {
      case CardPhase.duringAuction:
        // Freeze a bargain before the opponent wakes up.
        if (has('POW-02') &&
            aiHasBid &&
            !aiIsLeader &&
            currentBid > 0 &&
            currentBid <= budgetMillions &&
            currentBid < 60) {
          return 'POW-02';
        }
        if (has('POW-09') && currentBid > 120) return 'POW-09';
        return null;
      case CardPhase.afterRound:
        // Punish an expensive opponent buy; refund an expensive own buy.
        if (has('POW-12') && opponentLastPrice >= 150) return 'POW-12';
        if (has('POW-14') && opponentLastPrice >= 100) return 'POW-14';
        if (has('POW-01') && ownLastPrice >= 150) return 'POW-01';
        if (has('POW-04') && ownLastPrice >= 100) return 'POW-04';
        return null;
      case CardPhase.preSimulation:
        if (has('POW-06') && budgetMillions >= 150) return 'POW-06';
        return null;
    }
  }
}
