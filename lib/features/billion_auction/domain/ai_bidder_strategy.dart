import 'dart:math';
import 'package:mercato_engine/mercato_engine.dart' as eng;

abstract class AiBidderStrategy {
  /// Returns the next bid in millions, or null to fold.
  int? decideNextBid({
    required int currentBidM,
    required int aiBudgetM,
    required int itemRating,
    required int roundsRemaining,
  });

  /// Richer decision backed by `mercato_engine.AiEngine` when full context is available.
  eng.AiDecision? decideWithContext(eng.AiContext ctx) => null;

  /// Suggests a POW card ID for the AI to play in [phase], or null.
  String? suggestCard({
    required eng.CardPhase phase,
    required Set<String> hand,
    required int budgetMillions,
    int currentBid = 0,
    bool aiHasBid = false,
    bool aiIsLeader = false,
    int opponentLastPrice = 0,
    int ownLastPrice = 0,
  }) =>
      null;
}

/// Adapter around `mercato_engine.AiEngine` (4 difficulties: easy, normal, hard, legend).
/// Note: new documented AI logic, does not claim to match any original game's AI.
class SmartAiBidderStrategy implements AiBidderStrategy {
  final eng.AiEngine _engine;
  final eng.AiDifficulty difficulty;

  SmartAiBidderStrategy({
    this.difficulty = eng.AiDifficulty.normal,
    Random? random,
  }) : _engine = eng.AiEngine(difficulty, rng: random);

  @override
  eng.AiDecision decideWithContext(eng.AiContext ctx) => _engine.decide(ctx);

  @override
  String? suggestCard({
    required eng.CardPhase phase,
    required Set<String> hand,
    required int budgetMillions,
    int currentBid = 0,
    bool aiHasBid = false,
    bool aiIsLeader = false,
    int opponentLastPrice = 0,
    int ownLastPrice = 0,
  }) {
    return _engine.suggestCard(
      phase: phase,
      hand: hand,
      budgetMillions: budgetMillions,
      currentBid: currentBid,
      aiHasBid: aiHasBid,
      aiIsLeader: aiIsLeader,
      opponentLastPrice: opponentLastPrice,
      ownLastPrice: ownLastPrice,
    );
  }

  @override
  int? decideNextBid({
    required int currentBidM,
    required int aiBudgetM,
    required int itemRating,
    required int roundsRemaining,
  }) {
    final minNext = currentBidM <= 0 ? 1 : currentBidM + 1;
    if (aiBudgetM < minNext) return null;
    final ctx = eng.AiContext(
      budgetMillions: aiBudgetM,
      opponentBudgetMillions: aiBudgetM,
      currentBid: currentBidM,
      minNextBid: minNext,
      visible: eng.SquadPlayer(id: 'LOT', position: 'CM', power: itemRating),
      round: (21 - roundsRemaining).clamp(1, 20),
      roundsRemaining: roundsRemaining.clamp(1, 20),
      ownedByLine: const {
        eng.Line.goalkeeper: 0,
        eng.Line.defense: 0,
        eng.Line.midfield: 0,
        eng.Line.attack: 0,
      },
    );
    final decision = _engine.decide(ctx);
    return decision.bid ? decision.amountMillions : null;
  }
}
