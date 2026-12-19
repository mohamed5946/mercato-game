import 'package:flutter_test/flutter_test.dart';
import 'package:mercato/features/billion_auction/domain/auction_rules_calculator.dart';

void main() {
  group('AuctionRulesCalculator', () {
    test('loser pays half winning bid rounded down', () {
      expect(AuctionRulesCalculator.loserCostM(17), 8);
      expect(AuctionRulesCalculator.loserCostM(16), 8);
      expect(AuctionRulesCalculator.loserCostM(1), 0);
      expect(AuctionRulesCalculator.loserCostM(0), 0);
    });

    test('bench sell refunds half paid price rounded down', () {
      expect(AuctionRulesCalculator.benchSellRefundM(55), 27);
      expect(AuctionRulesCalculator.benchSellRefundM(40), 20);
    });

    test('applyCharge triggers bankruptcy only when charge exceeds budget', () {
      final ok = AuctionRulesCalculator.applyCharge(currentBudgetM: 100, chargeM: 60);
      expect(ok.newBudgetM, 40);
      expect(ok.wentBankrupt, false);

      final bankrupt = AuctionRulesCalculator.applyCharge(currentBudgetM: 30, chargeM: 50);
      expect(bankrupt.newBudgetM, 0);
      expect(bankrupt.wentBankrupt, true);
    });
  });
}
