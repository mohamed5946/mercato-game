import 'package:flutter_test/flutter_test.dart';
import 'package:mercato/core/models/player_item.dart';
import 'package:mercato/features/billion_auction/domain/match_simulator.dart';
import 'package:mercato/features/billion_auction/domain/squad_slot.dart';

void main() {
  test('MatchSimulator runs 90 minutes with max 3 subs per team', () {
    TeamSquad fillSquad(String prefix) {
      var s = TeamSquad.empty();
      var i = 0;
      for (final slot in s.allSlots) {
        i++;
        final p = PlayerItem(
          uuid: '${prefix}_$i',
          nameAr: 'لاعب $i',
          nameEn: 'Player $i',
          position: slot.label,
          group: slot.group,
          ovr: 86,
          pace: 84,
          isLegend: false,
          league: 'spain',
        );
        s = s.placeInSlot(slot.id, AcquiredPlayer(player: p, paidPriceM: 10, acquiredRound: i));
      }
      return s;
    }

    final res = MatchSimulator.simulate(
      home: fillSquad('h'),
      away: fillSquad('a'),
      homeTactic: MatchTactic.balanced,
      awayTactic: MatchTactic.attacking,
      seed: 42,
    );

    expect(res.events.first.type, MatchEventType.kickoff);
    expect(res.events.last.type, MatchEventType.fulltime);
    final homeSubs = res.events.where((e) => e.type == MatchEventType.substitution && e.isHomeTeam).length;
    final awaySubs = res.events.where((e) => e.type == MatchEventType.substitution && !e.isHomeTeam).length;
    expect(homeSubs, lessThanOrEqualTo(3));
    expect(awaySubs, lessThanOrEqualTo(3));
    expect(res.stats.homePossession + res.stats.awayPossession, 100);
  });
}
