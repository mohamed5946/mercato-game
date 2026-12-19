/// SRP: Pure deterministic money & auction rules math.
/// All financial calculations live in code (never estimated).
class AuctionRulesCalculator {
  static const int initialBudgetM = 1000;
  static const int minStartingBidM = 1;
  static const int wildCardCostM = 50;
  static const int budgetBoostM = 100;

  /// Loser of an auction pays half the winning bid, rounded down.
  static int loserCostM(int winningBidM) {
    if (winningBidM <= 0) return 0;
    return winningBidM ~/ 2;
  }

  /// Selling a bench player during bankruptcy refunds half their paid price.
  static int benchSellRefundM(int paidPriceM) {
    if (paidPriceM <= 0) return 0;
    return paidPriceM ~/ 2;
  }

  /// Discount wheel (10%..100% step 10%) refund amount.
  static int percentageAmountM(int basePriceM, int percent) {
    if (basePriceM <= 0 || percent <= 0) return 0;
    return (basePriceM * percent) ~/ 100;
  }

  /// Release clause instant buy price based on player OVR or manager level.
  static int playerReleaseClauseM(int ovr) {
    if (ovr >= 92) return 180;
    if (ovr >= 89) return 130;
    if (ovr >= 86) return 90;
    return 60;
  }

  static int managerReleaseClauseM(int level) {
    return level >= 5 ? 150 : 100;
  }

  /// Returns new budget and whether bankruptcy was triggered.
  static ({int newBudgetM, bool wentBankrupt}) applyCharge({
    required int currentBudgetM,
    required int chargeM,
  }) {
    if (chargeM <= currentBudgetM) {
      return (newBudgetM: currentBudgetM - chargeM, wentBankrupt: false);
    }
    return (newBudgetM: 0, wentBankrupt: true);
  }
}
