import 'package:flutter_test/flutter_test.dart';
import 'package:mercato/core/models/club_item.dart';
import 'package:mercato/core/models/manager_item.dart';
import 'package:mercato/core/models/player_item.dart';
import 'package:mercato/core/models/player_pool_filter.dart';
import 'package:mercato/core/repositories/catalog_repository.dart';
import 'package:mercato/features/billion_auction/domain/ai_bidder_strategy.dart';
import 'package:mercato/features/billion_auction/domain/auction_card.dart';
import 'package:mercato/features/billion_auction/domain/auction_engine.dart';
import 'package:mercato/features/billion_auction/domain/auction_state.dart';
import 'package:mercato/features/billion_auction/domain/squad_slot.dart';

MercatoCatalog _buildFakeCatalog() {
  final players = <PlayerItem>[];
  var counter = 0;

  void addGroup(String pos, PositionGroup grp, int count) {
    for (var i = 0; i < count; i++) {
      counter++;
      players.add(PlayerItem(
        id: 'GLD-${counter.toString().padLeft(3, '0')}',
        uuid: 'u_$counter',
        nameAr: 'لاعب $counter',
        nameEn: 'Player_$pos\_$counter',
        tier: 'GLD',
        position: pos,
        group: grp,
        ovr: 84 + (i % 8),
        pace: 80,
        isLegend: false,
        league: 'premier',
      ));
    }
  }

  addGroup('GK', PositionGroup.gk, 10);
  addGroup('LB', PositionGroup.def, 10);
  addGroup('CB', PositionGroup.def, 15);
  addGroup('RB', PositionGroup.def, 10);
  addGroup('CM', PositionGroup.mid, 15);
  addGroup('CAM', PositionGroup.mid, 10);
  addGroup('LW', PositionGroup.fwd, 10);
  addGroup('RW', PositionGroup.fwd, 10);
  addGroup('ST', PositionGroup.fwd, 15);

  final clubs = List.generate(
    10,
    (i) => ClubItem(
      uuid: 'c_$i',
      nameAr: 'نادي $i',
      nameEn: 'Club $i',
      level: 5,
      league: 'premier',
    ),
  );
  final managers = List.generate(
    10,
    (i) => ManagerItem(
      uuid: 'm_$i',
      nameAr: 'مدرب $i',
      nameEn: 'Manager $i',
      level: 5,
      league: 'premier',
    ),
  );
  return MercatoCatalog(players: players, clubs: clubs, managers: managers);
}

void main() {
  test('20-round schedule follows exact required order', () {
    final labels = AuctionEngine.roundSchedule.map((r) => r.label).toList();
    expect(labels.sublist(0, 11), [
      'GK', 'LB', 'CB', 'CB', 'RB', 'CM', 'CM', 'CAM', 'LW', 'RW', 'ST',
    ]);
    expect(labels[11], 'بديل هجوم 1');
    expect(labels[12], 'بديل هجوم 2');
    expect(labels[13], 'بديل وسط 1');
    expect(labels[14], 'بديل وسط 2');
    expect(labels[15], 'بديل دفاع 1');
    expect(labels[16], 'بديل دفاع 2');
    expect(labels[17], 'بديل حراسة');
    expect(labels[18], 'المدرب الفني');
    expect(labels[19], 'شعار النادي');
  });

  test('No duplicate action cards or swap players between player and opponent', () {
    final engine = AuctionEngine(
      catalog: _buildFakeCatalog(),
      poolFilter: PlayerPoolFilter.allPools().first,
      aiStrategy: SmartAiBidderStrategy(),
    );
    final state = engine.startMatch(opponentType: MatchOpponentType.ai);

    expect(state.playerCards.length, 6);
    expect(state.opponentCards.length, 6);

    final pActionIds = state.playerCards
        .where((c) => c.type != ActionCardType.legendPlayer)
        .map((c) => c.id)
        .toSet();
    final oActionIds = state.opponentCards
        .where((c) => c.type != ActionCardType.legendPlayer)
        .map((c) => c.id)
        .toSet();
    expect(pActionIds.intersection(oActionIds), isEmpty);

    final pSwapIds = state.playerCards
        .where((c) => c.legendPlayer != null)
        .map((c) => c.legendPlayer!.id)
        .toSet();
    final oSwapIds = state.opponentCards
        .where((c) => c.legendPlayer != null)
        .map((c) => c.legendPlayer!.id)
        .toSet();
    expect(pSwapIds.intersection(oSwapIds), isEmpty);
  });

  test('Single bid per turn locks player until opponent responds', () {
    final engine = AuctionEngine(
      catalog: _buildFakeCatalog(),
      poolFilter: PlayerPoolFilter.allPools().first,
      aiStrategy: SmartAiBidderStrategy(),
    );
    var state = engine.startMatch(opponentType: MatchOpponentType.ai);
    state = engine.beginBidding(state);
    expect(state.isPlayersTurn, true);

    state = engine.submitPlayerBidLocked(state, 10);
    expect(state.isPlayersTurn, false);
    expect(state.currentBidM, 10);
  });

  test('Strict line locks prevent cross-line placement and enforce bench caps', () {
    var squad = TeamSquad.empty();
    const gk1 = PlayerItem(
      id: 'GLD-001',
      uuid: 'u1',
      nameAr: 'حارس 1',
      nameEn: 'GK One',
      position: 'GK',
      group: PositionGroup.gk,
      ovr: 88,
      pace: 55,
      isLegend: false,
      league: 'premier',
    );
    squad = squad.placeInSlot(
      's_gk',
      const AcquiredPlayer(player: gk1, paidPriceM: 10, acquiredRound: 1),
    );
    expect(squad.isStarterLineFull(PositionGroup.gk), true);
    expect(squad.isBenchLineFull(PositionGroup.gk), false);
    // Only bench GK slot remains for GK (never DEF/MID/FWD)
    final remainingForGk = squad.availableSlotsFor(PositionGroup.gk);
    expect(remainingForGk.length, 1);
    expect(remainingForGk.first.id, 'b_gk');
  });
}
