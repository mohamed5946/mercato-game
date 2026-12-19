import 'package:flutter_test/flutter_test.dart';
import 'package:mercato/core/models/club_item.dart';
import 'package:mercato/core/models/manager_item.dart';
import 'package:mercato/core/models/player_item.dart';
import 'package:mercato/features/billion_auction/domain/power_calculator.dart';
import 'package:mercato/features/billion_auction/domain/squad_slot.dart';

void main() {
  test('PowerCalculator weights starters at 100% and bench at 50%', () {
    var squad = TeamSquad.empty();
    const gk = PlayerItem(
      uuid: 'gk1',
      nameAr: 'حارس',
      nameEn: 'GK',
      position: 'GK',
      group: PositionGroup.gk,
      ovr: 90,
      pace: 55,
      isLegend: false,
      league: 'premier',
    );
    const benchGk = PlayerItem(
      uuid: 'gk2',
      nameAr: 'حارس 2',
      nameEn: 'GK2',
      position: 'GK',
      group: PositionGroup.gk,
      ovr: 80,
      pace: 52,
      isLegend: false,
      league: 'premier',
    );
    squad = squad
        .placeInSlot('s_gk', const AcquiredPlayer(player: gk, paidPriceM: 20, acquiredRound: 1))
        .placeInSlot('b_gk', const AcquiredPlayer(player: benchGk, paidPriceM: 10, acquiredRound: 2))
        .withManager(const ManagerItem(uuid: 'm1', nameAr: 'مدرب', nameEn: 'Mgr', level: 5, league: 'premier'))
        .withClub(const ClubItem(uuid: 'c1', nameAr: 'نادي', nameEn: 'Club', level: 5, league: 'premier'));

    final report = PowerCalculator.evaluate(squad);
    expect(report.starterLines.goalkeeper, 90);
    expect(report.benchLines.goalkeeper, 80);
    expect(report.managerClubBonus, 2.2);
    expect(report.finalPwr, greaterThan(0));
  });
}
