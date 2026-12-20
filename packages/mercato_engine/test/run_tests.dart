import 'dart:convert'; import 'dart:io';
import '../lib/mercato_engine.dart';
int passed = 0;
void check(bool c, String name) { if (!c) throw StateError('FAIL: $name'); passed++; print('ok - $name'); }
List<dynamic> load(String n) {
  final f1 = File('../data/$n');
  if (f1.existsSync()) return jsonDecode(f1.readAsStringSync());
  return jsonDecode(File('../../assets/data/$n').readAsStringSync());
}
void main() {
  final players = load('players.json').map((e) => Player.fromJson(e)).toList();
  final managers = load('managers.json').map((e) => Manager.fromJson(e)).toList();
  final clubs = load('clubs.json').map((e) => Club.fromJson(e)).toList();
  final registry = AssetRegistry(load('asset_registry.json').map((e) => AssetEntry.fromJson(e)));
  check(players.length == 1690, '1690 players');
  check(managers.length == 188, '188 managers');
  check(clubs.length == 200, '200 clubs');
  check(players.map((p) => p.id).toSet().length == players.length, 'player IDs unique');
  check(managers.map((m) => m.id).toSet().length == managers.length, 'manager IDs unique');
  check(clubs.map((c) => c.id).toSet().length == clubs.length, 'club IDs unique');
  check(registry.length == 2238, 'registry 2238 entries, IDs unique');
  check(players.every((p) => registry[p.id]?.image == p.image), 'every player image in registry');
  check(managers.every((m) => registry[m.id]?.image == m.image), 'every manager image in registry');
  check(clubs.every((c) => registry[c.id]?.image == c.image), 'every club image in registry');
  final clubIds = clubs.map((c) => c.id).toSet();
  check(players.where((p) => p.clubId != null).every((p) => clubIds.contains(p.clubId)), 'player-club relations valid where present');
  check(players.where((p) => p.clubId == null).length == 1690, 'missing club relations recorded, not guessed');
  // local asset integrity (cards/frames/auction present in package)
  var localChecked = 0;
  for (final e in registry.entries) {
    if (e.image.startsWith('assets/')) {
      final p1 = File('../../${e.image}');
      final p2 = File('../../${e.image.replaceFirst('assets/', 'assets/images/')}');
      check(p1.existsSync() || p2.existsSync(), 'local asset ${e.id}');
      localChecked++;
    }
  }
  print('local assets verified: $localChecked');
  // auction rules
  final a = TeamState('A', 1000), b = TeamState('B', 1000);
  final eng = AuctionEngine([a, b]);
  check(roundSpecs.length == 20 && roundSpecs[18].kind == RoundKind.manager && roundSpecs[19].kind == RoundKind.club, '20 rounds, 19 manager, 20 club');
  eng.startRound(visibleId: 'LEG-157', hiddenId: 'GLD-001', firstTurnTeamId: 'A');
  check(eng.minNextBid == 1, 'starting bid 1M');
  eng.bid('A', 50); check(eng.turnTeamId == 'B' && eng.minNextBid == 51, 'one bid per turn, min = current+1');
  var threw = false; try { eng.bid('A', 60); } catch (_) { threw = true; } check(threw, 'cannot bid twice in a row');
  eng.bid('B', 51);
  final s = eng.pass('A');
  check(s.winnerId == 'B' && s.winnerPays == 51 && s.loserPays == 25, 'pass: winner pays full, loser floor(price/2)');
  check(b.budgetMillions == 949 && a.budgetMillions == 975, 'budgets updated');
  check(b.playerIds.contains('LEG-157') && a.playerIds.contains('GLD-001'), 'visible to winner, hidden to loser');
  threw = false; try { eng.startRound(visibleId: 'LEG-157', hiddenId: 'GLD-002', firstTurnTeamId: 'A'); } catch (_) { threw = true; }
  check(threw, 'no repeated player across rounds');
  final g = GameEngine([TeamState('A', 100), TeamState('B', 100)], config: AuctionConfig.classic);
  check(g.auction.config.budgetMillions == 100 && g.auction.config.turnSeconds == 20, 'classic budget 100M, timer 20s');
  print('ALL $passed TESTS PASSED');
}
