import 'dart:math';

abstract class AiBidderStrategy {
  /// Returns the next bid in millions, or null to fold.
  int? decideNextBid({
    required int currentBidM,
    required int aiBudgetM,
    required int itemRating,
    required int roundsRemaining,
  });
}

class SmartAiBidderStrategy implements AiBidderStrategy {
  final Random _rng;

  SmartAiBidderStrategy({Random? random}) : _rng = random ?? Random();

  @override
  int? decideNextBid({
    required int currentBidM,
    required int aiBudgetM,
    required int itemRating,
    required int roundsRemaining,
  }) {
    if (aiBudgetM <= currentBidM) return null;

    // Reserve minimum budget for remaining rounds so AI doesn't go bankrupt early.
    final safeReserve = (roundsRemaining - 1) * 8;
    final spendable = (aiBudgetM - safeReserve).clamp(0, aiBudgetM);

    // Fair value curve based on OVR (84..96)
    final baseValuation = switch (itemRating) {
      >= 94 => 145,
      >= 91 => 110,
      >= 88 => 78,
      >= 86 => 52,
      _ => 32,
    };

    final variance = _rng.nextInt(21) - 10; // -10..+10M personality variance
    final maxWilling = (baseValuation + variance).clamp(5, spendable);

    if (currentBidM >= maxWilling) return null;

    final step = (maxWilling - currentBidM > 25)
        ? (_rng.nextBool() ? 10 : 5)
        : (_rng.nextBool() ? 5 : 1);
    final nextBid = (currentBidM + step).clamp(currentBidM + 1, aiBudgetM);
    return nextBid <= maxWilling ? nextBid : null;
  }
}
