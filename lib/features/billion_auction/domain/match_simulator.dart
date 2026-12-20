import 'dart:math';
import 'package:mercato_engine/mercato_engine.dart' as eng;
import '../../../core/models/player_item.dart';
import '../../../core/repositories/mercato_engine_adapter.dart';
import 'power_calculator.dart';
import 'squad_slot.dart';

enum MatchTactic { balanced, defensive, attacking, counter }

enum MatchEventType {
  kickoff,
  goal,
  yellowCard,
  redCard,
  injury,
  substitution,
  save,
  halftime,
  fulltime,
}

class MatchEvent {
  final int minute;
  final MatchEventType type;
  final bool isHomeTeam;
  final String primaryPlayer;
  final String? secondaryPlayer;
  final String descriptionAr;

  const MatchEvent({
    required this.minute,
    required this.type,
    required this.isHomeTeam,
    required this.primaryPlayer,
    this.secondaryPlayer,
    required this.descriptionAr,
  });
}

class MatchStats {
  final int homePossession;
  final int awayPossession;
  final int homeShots;
  final int awayShots;
  final int homeOnTarget;
  final int awayOnTarget;
  final int homeSaves;
  final int awaySaves;
  final double homeXg;
  final double awayXg;
  final int homeCorners;
  final int awayCorners;
  final int homeFouls;
  final int awayFouls;

  const MatchStats({
    required this.homePossession,
    required this.awayPossession,
    required this.homeShots,
    required this.awayShots,
    required this.homeOnTarget,
    required this.awayOnTarget,
    this.homeSaves = 0,
    this.awaySaves = 0,
    required this.homeXg,
    required this.awayXg,
    required this.homeCorners,
    required this.awayCorners,
    required this.homeFouls,
    required this.awayFouls,
  });
}

class MatchSimulationResult {
  final int seed;
  final int homeGoals;
  final int awayGoals;
  final TeamPowerReport homePower;
  final TeamPowerReport awayPower;
  final MatchTactic homeTactic;
  final MatchTactic awayTactic;
  final List<MatchEvent> events;
  final MatchStats stats;
  final PlayerItem? motm;

  const MatchSimulationResult({
    this.seed = 0,
    required this.homeGoals,
    required this.awayGoals,
    required this.homePower,
    required this.awayPower,
    required this.homeTactic,
    required this.awayTactic,
    required this.events,
    required this.stats,
    required this.motm,
  });
}

/// Facade over `mercato_engine.MatchSimulation` (reproducible seeded Poisson model).
/// Note: new documented strength model; does not claim to match any original game's simulation.
class MatchSimulator {
  static String tacticNameAr(MatchTactic t) => switch (t) {
        MatchTactic.balanced => 'متوازن',
        MatchTactic.defensive => 'دفاعي',
        MatchTactic.attacking => 'هجومي',
        MatchTactic.counter => 'مرتدات',
      };

  static MatchTactic suggestTactic(TeamSquad home, TeamSquad away) {
    final homePace =
        _avgPace(home.starters.where((s) => s.group == PositionGroup.fwd));
    final awayDefPace =
        _avgPace(away.starters.where((s) => s.group == PositionGroup.def));
    if (homePace > awayDefPace + 4) return MatchTactic.counter;
    final hPwr = PowerCalculator.evaluate(home).finalPwr;
    final aPwr = PowerCalculator.evaluate(away).finalPwr;
    if (hPwr > aPwr + 3) return MatchTactic.attacking;
    if (hPwr < aPwr - 3) return MatchTactic.defensive;
    return MatchTactic.balanced;
  }

  static double _avgPace(Iterable<SquadSlot> slots) {
    var total = 0;
    var count = 0;
    for (final s in slots) {
      if (s.occupant != null) {
        total += s.occupant!.player.pace;
        count++;
      }
    }
    return count == 0 ? 75 : total / count;
  }

  static MatchSimulationResult simulate({
    required TeamSquad home,
    required TeamSquad away,
    required MatchTactic homeTactic,
    required MatchTactic awayTactic,
    int? seed,
  }) {
    final effectiveSeed = seed ?? Random().nextInt(1 << 30);
    final homePwr = PowerCalculator.evaluate(home);
    final awayPwr = PowerCalculator.evaluate(away);

    final homeEngSquad = MercatoEngineAdapter.toEngineSquad(home);
    final awayEngSquad = MercatoEngineAdapter.toEngineSquad(away);

    // Lookup map from SquadPlayer id -> PlayerItem so timeline & MOTM show real names.
    final byId = <String, PlayerItem>{};
    for (final s in [...home.allSlots, ...away.allSlots]) {
      final occ = s.occupant;
      if (occ != null) {
        final key = occ.player.id.isNotEmpty ? occ.player.id : occ.player.uuid;
        byId[key] = occ.player;
      }
    }

    // Ensure at least one starter per side so MatchSimulation.simulate never fails on empty squads.
    if (homeEngSquad.starters.isEmpty) {
      homeEngSquad.addStarter(
        const eng.SquadPlayer(id: 'HOME-FALLBACK', position: 'ST', power: 75),
      );
    }
    if (awayEngSquad.starters.isEmpty) {
      awayEngSquad.addStarter(
        const eng.SquadPlayer(id: 'AWAY-FALLBACK', position: 'ST', power: 75),
      );
    }

    final engResult = eng.MatchSimulation.simulate(
      homeEngSquad,
      awayEngSquad,
      seed: effectiveSeed,
    );

    final events = <MatchEvent>[
      const MatchEvent(
        minute: 0,
        type: MatchEventType.kickoff,
        isHomeTeam: true,
        primaryPlayer: '',
        descriptionAr: 'صافرة البداية، والفريقان يدخلان أجواء المباراة.',
      ),
    ];

    var halftimeAdded = false;
    var runningHome = 0;
    var runningAway = 0;

    for (final e in engResult.events) {
      if (!halftimeAdded && e.minute > 45) {
        halftimeAdded = true;
        events.add(MatchEvent(
          minute: 45,
          type: MatchEventType.halftime,
          isHomeTeam: true,
          primaryPlayer: '',
          descriptionAr: 'انتهى الشوط الأول $runningHome - $runningAway.',
        ));
      }
      final isHome = e.team == 'home';
      final primary = byId[e.playerId]?.nameEn ?? e.playerId;
      final secondary =
          e.assistId != null ? (byId[e.assistId!]?.nameEn ?? e.assistId) : null;

      switch (e.type) {
        case eng.MatchEventType.goal:
          if (isHome) {
            runningHome++;
          } else {
            runningAway++;
          }
          final assistText =
              secondary != null ? ' بصناعة $secondary' : '';
          events.add(MatchEvent(
            minute: e.minute,
            type: MatchEventType.goal,
            isHomeTeam: isHome,
            primaryPlayer: primary,
            secondaryPlayer: secondary,
            descriptionAr:
                'هدف ${isHome ? 'لفريقك' : 'للخصم'} عن طريق $primary ($runningHome - $runningAway)$assistText.',
          ));
          break;
        case eng.MatchEventType.yellowCard:
          events.add(MatchEvent(
            minute: e.minute,
            type: MatchEventType.yellowCard,
            isHomeTeam: isHome,
            primaryPlayer: primary,
            descriptionAr: 'بطاقة صفراء لـ $primary في الدقيقة ${e.minute}.',
          ));
          break;
        case eng.MatchEventType.redCard:
          events.add(MatchEvent(
            minute: e.minute,
            type: MatchEventType.redCard,
            isHomeTeam: isHome,
            primaryPlayer: primary,
            descriptionAr: 'بطاقة حمراء لـ $primary في الدقيقة ${e.minute}!',
          ));
          break;
        case eng.MatchEventType.injury:
          events.add(MatchEvent(
            minute: e.minute,
            type: MatchEventType.injury,
            isHomeTeam: isHome,
            primaryPlayer: primary,
            descriptionAr: 'إصابة لـ $primary في الدقيقة ${e.minute}.',
          ));
          break;
      }
    }

    if (!halftimeAdded) {
      events.add(MatchEvent(
        minute: 45,
        type: MatchEventType.halftime,
        isHomeTeam: true,
        primaryPlayer: '',
        descriptionAr: 'انتهى الشوط الأول $runningHome - $runningAway.',
      ));
    }

    events.add(MatchEvent(
      minute: 90,
      type: MatchEventType.fulltime,
      isHomeTeam: engResult.home.goals >= engResult.away.goals,
      primaryPlayer: '',
      descriptionAr:
          'نهاية المباراة: ${engResult.home.goals} - ${engResult.away.goals}.',
    ));

    final homePoss = (engResult.home.possession * 100).round().clamp(1, 99);
    final awayPoss = 100 - homePoss;
    final rng = Random(effectiveSeed ^ 0x5A5A);

    final stats = MatchStats(
      homePossession: homePoss,
      awayPossession: awayPoss,
      homeShots: engResult.home.shots,
      awayShots: engResult.away.shots,
      homeOnTarget: engResult.home.shotsOnTarget,
      awayOnTarget: engResult.away.shotsOnTarget,
      homeSaves: engResult.home.saves,
      awaySaves: engResult.away.saves,
      homeXg: double.parse(engResult.home.expectedGoals.toStringAsFixed(2)),
      awayXg: double.parse(engResult.away.expectedGoals.toStringAsFixed(2)),
      homeCorners: 1 + rng.nextInt(6),
      awayCorners: 1 + rng.nextInt(6),
      homeFouls: engResult.home.yellowCards * 3 + rng.nextInt(5),
      awayFouls: engResult.away.yellowCards * 3 + rng.nextInt(5),
    );

    final motmSlots = home.starters.where((s) => s.occupant != null).toList();
    final motm = byId[engResult.manOfTheMatchId] ??
        (motmSlots.isNotEmpty ? motmSlots.first.occupant!.player : null);

    return MatchSimulationResult(
      seed: effectiveSeed,
      homeGoals: engResult.home.goals,
      awayGoals: engResult.away.goals,
      homePower: homePwr,
      awayPower: awayPwr,
      homeTactic: homeTactic,
      awayTactic: awayTactic,
      events: events,
      stats: stats,
      motm: motm,
    );
  }
}
