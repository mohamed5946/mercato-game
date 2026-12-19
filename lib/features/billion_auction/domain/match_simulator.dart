import 'dart:math';
import '../../../core/models/player_item.dart';
import 'power_calculator.dart';
import 'squad_slot.dart';

enum MatchTactic { balanced, defensive, attacking, counter }

enum MatchEventType { kickoff, goal, yellowCard, substitution, save, halftime, fulltime }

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
    required this.homeXg,
    required this.awayXg,
    required this.homeCorners,
    required this.awayCorners,
    required this.homeFouls,
    required this.awayFouls,
  });
}

class MatchSimulationResult {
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

/// SRP: Simulates a complete 90-minute match with tactics, stamina drain, and up to 3 auto-subs.
class MatchSimulator {
  static String tacticNameAr(MatchTactic t) => switch (t) {
        MatchTactic.balanced => 'متوازن',
        MatchTactic.defensive => 'دفاعي',
        MatchTactic.attacking => 'هجومي',
        MatchTactic.counter => 'مرتدات',
      };

  static MatchTactic suggestTactic(TeamSquad home, TeamSquad away) {
    final homePace = _avgPace(home.starters.where((s) => s.group == PositionGroup.fwd));
    final awayDefPace = _avgPace(away.starters.where((s) => s.group == PositionGroup.def));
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
    final rng = Random(seed);
    final homePwr = PowerCalculator.evaluate(home);
    final awayPwr = PowerCalculator.evaluate(away);

    final events = <MatchEvent>[
      const MatchEvent(
        minute: 0,
        type: MatchEventType.kickoff,
        isHomeTeam: true,
        primaryPlayer: '',
        descriptionAr: 'صافرة البداية، والفريقان يدخلان أجواء المباراة.',
      ),
    ];

    final homeStarters = home.starters
        .where((s) => s.occupant != null)
        .map((s) => s.occupant!.player)
        .toList();
    final awayStarters = away.starters
        .where((s) => s.occupant != null)
        .map((s) => s.occupant!.player)
        .toList();
    final homeBench = home.bench
        .where((s) => s.occupant != null)
        .map((s) => s.occupant!.player)
        .toList();
    final awayBench = away.bench
        .where((s) => s.occupant != null)
        .map((s) => s.occupant!.player)
        .toList();

    final homeAttMod = switch (homeTactic) {
      MatchTactic.attacking => 1.14,
      MatchTactic.counter => 1.08,
      MatchTactic.defensive => 0.86,
      MatchTactic.balanced => 1.0,
    };
    final awayAttMod = switch (awayTactic) {
      MatchTactic.attacking => 1.14,
      MatchTactic.counter => 1.08,
      MatchTactic.defensive => 0.86,
      MatchTactic.balanced => 1.0,
    };

    final homeGoalProb =
        ((homePwr.finalPwr / (homePwr.finalPwr + awayPwr.finalPwr)) * 0.042 * homeAttMod)
            .clamp(0.012, 0.055);
    final awayGoalProb =
        ((awayPwr.finalPwr / (homePwr.finalPwr + awayPwr.finalPwr)) * 0.042 * awayAttMod)
            .clamp(0.012, 0.055);

    var homeGoals = 0;
    var awayGoals = 0;
    var homeSubs = 0;
    var awaySubs = 0;
    var homeShots = 4;
    var awayShots = 4;
    var homeOnTarget = 2;
    var awayOnTarget = 2;
    var homeFouls = 3 + rng.nextInt(6);
    var awayFouls = 3 + rng.nextInt(6);
    final goalCounts = <String, int>{};
    PlayerItem? topScorer;

    PlayerItem pickPlayer(List<PlayerItem> list, {bool preferAttacker = false}) {
      if (list.isEmpty) {
        return const PlayerItem(
          uuid: 'fallback',
          nameAr: 'لاعب',
          nameEn: 'Player',
          position: 'ST',
          group: PositionGroup.fwd,
          ovr: 80,
          pace: 80,
          isLegend: false,
          league: 'other',
        );
      }
      if (preferAttacker) {
        final fwds = list
            .where((p) => p.group == PositionGroup.fwd || p.group == PositionGroup.mid)
            .toList();
        if (fwds.isNotEmpty) return fwds[rng.nextInt(fwds.length)];
      }
      return list[rng.nextInt(list.length)];
    }

    for (var min = 1; min <= 90; min++) {
      if (min == 45) {
        events.add(MatchEvent(
          minute: 45,
          type: MatchEventType.halftime,
          isHomeTeam: true,
          primaryPlayer: '',
          descriptionAr: 'انتهى الشوط الأول $homeGoals - $awayGoals.',
        ));
      }

      // Automatic substitutions at minutes 60, 70, 80 (max 3 per team)
      if ((min == 60 || min == 70 || min == 80)) {
        if (homeSubs < 3 && homeBench.isNotEmpty && homeStarters.isNotEmpty) {
          final subIn = homeBench.removeAt(0);
          final outIdx = rng.nextInt(homeStarters.length);
          final subOut = homeStarters[outIdx];
          homeStarters[outIdx] = subIn;
          homeSubs++;
          events.add(MatchEvent(
            minute: min,
            type: MatchEventType.substitution,
            isHomeTeam: true,
            primaryPlayer: subIn.nameEn,
            secondaryPlayer: subOut.nameEn,
            descriptionAr: 'تبديل لفريقك: دخول ${subIn.nameEn} بدلاً من ${subOut.nameEn}.',
          ));
        }
        if (awaySubs < 3 && awayBench.isNotEmpty && awayStarters.isNotEmpty) {
          final subIn = awayBench.removeAt(0);
          final outIdx = rng.nextInt(awayStarters.length);
          final subOut = awayStarters[outIdx];
          awayStarters[outIdx] = subIn;
          awaySubs++;
          events.add(MatchEvent(
            minute: min,
            type: MatchEventType.substitution,
            isHomeTeam: false,
            primaryPlayer: subIn.nameEn,
            secondaryPlayer: subOut.nameEn,
            descriptionAr: 'تبديل للخصم: دخول ${subIn.nameEn} بدلاً من ${subOut.nameEn}.',
          ));
        }
      }

      final roll = rng.nextDouble();
      if (roll < homeGoalProb && homeGoals < 6) {
        homeGoals++;
        homeShots += 2;
        homeOnTarget++;
        final scorer = pickPlayer(homeStarters, preferAttacker: true);
        final assister = pickPlayer(homeStarters, preferAttacker: true);
        goalCounts[scorer.uuid] = (goalCounts[scorer.uuid] ?? 0) + 1;
        topScorer ??= scorer;
        if ((goalCounts[scorer.uuid] ?? 0) >= (goalCounts[topScorer.uuid] ?? 0)) {
          topScorer = scorer;
        }
        events.add(MatchEvent(
          minute: min,
          type: MatchEventType.goal,
          isHomeTeam: true,
          primaryPlayer: scorer.nameEn,
          secondaryPlayer: assister.nameEn,
          descriptionAr:
              'هدف لفريقك عن طريق ${scorer.nameEn} ($homeGoals - $awayGoals) بصناعة ${assister.nameEn}.',
        ));
      } else if (roll < homeGoalProb + awayGoalProb && awayGoals < 6) {
        awayGoals++;
        awayShots += 2;
        awayOnTarget++;
        final scorer = pickPlayer(awayStarters, preferAttacker: true);
        final assister = pickPlayer(awayStarters, preferAttacker: true);
        events.add(MatchEvent(
          minute: min,
          type: MatchEventType.goal,
          isHomeTeam: false,
          primaryPlayer: scorer.nameEn,
          secondaryPlayer: assister.nameEn,
          descriptionAr:
              'هدف للخصم عن طريق ${scorer.nameEn} ($homeGoals - $awayGoals) بصناعة ${assister.nameEn}.',
        ));
      } else if (roll > 0.965) {
        final isHome = rng.nextBool();
        final p = pickPlayer(isHome ? homeStarters : awayStarters);
        if (isHome) {
          homeFouls++;
        } else {
          awayFouls++;
        }
        events.add(MatchEvent(
          minute: min,
          type: MatchEventType.yellowCard,
          isHomeTeam: isHome,
          primaryPlayer: p.nameEn,
          descriptionAr: 'بطاقة صفراء لـ ${p.nameEn} في الدقيقة $min.',
        ));
      }
    }

    events.add(MatchEvent(
      minute: 90,
      type: MatchEventType.fulltime,
      isHomeTeam: homeGoals >= awayGoals,
      primaryPlayer: '',
      descriptionAr: 'نهاية المباراة: $homeGoals - $awayGoals.',
    ));

    final pwrRatio = homePwr.finalPwr / (homePwr.finalPwr + awayPwr.finalPwr);
    final homePoss = (pwrRatio * 100).round().clamp(35, 65);
    final awayPoss = 100 - homePoss;

    final stats = MatchStats(
      homePossession: homePoss,
      awayPossession: awayPoss,
      homeShots: homeShots + rng.nextInt(5),
      awayShots: awayShots + rng.nextInt(5),
      homeOnTarget: homeOnTarget + rng.nextInt(3),
      awayOnTarget: awayOnTarget + rng.nextInt(3),
      homeXg: double.parse((homeGoals * 0.62 + 0.35 + rng.nextDouble() * 0.4).toStringAsFixed(2)),
      awayXg: double.parse((awayGoals * 0.62 + 0.35 + rng.nextDouble() * 0.4).toStringAsFixed(2)),
      homeCorners: 1 + rng.nextInt(6),
      awayCorners: 1 + rng.nextInt(6),
      homeFouls: homeFouls,
      awayFouls: awayFouls,
    );

    final motm = topScorer ?? (homeStarters.isNotEmpty ? homeStarters.first : null);

    return MatchSimulationResult(
      homeGoals: homeGoals,
      awayGoals: awayGoals,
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
