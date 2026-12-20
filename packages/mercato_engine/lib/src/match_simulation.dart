/// Match simulation (PHASE3) — pure Dart, no UI.
///
/// This is a NEW strength model designed for this build; it does not claim
/// to match any original game's simulation. Model summary:
///
///  * Line ratings come from [Squad.lineRating]: starters full weight,
///    bench of the same line half weight (attack / midfield / defense /
///    goalkeeping).
///  * Midfield difference → possession share via a logistic curve.
///  * Expected goals λ per team grows exponentially with
///    (own attack − opponent's blended defense/goalkeeping), is nudged by
///    possession, and the home team gets a small edge. Actual goals are
///    Poisson(λ), capped at 8.
///  * Shots / shots on target are derived around λ and possession; saves
///    are on-target shots that did not become goals.
///  * Scorers/assists are weighted by line (attack > midfield > defense)
///    and power; cards lean to defenders/midfielders; injuries are rare.
///  * Man of the match scores goals, assists, saves (GK) and raw power.
///
/// Everything draws from one seeded [Random] in a fixed order, so the same
/// squads + same seed always reproduce the identical match.
import 'dart:math';

import 'squad_engine.dart';

class TeamRatings {
  final double attack, midfield, defense, goalkeeping;
  const TeamRatings(this.attack, this.midfield, this.defense, this.goalkeeping);

  factory TeamRatings.fromSquad(Squad s) => TeamRatings(
        s.lineRating(Line.attack),
        s.lineRating(Line.midfield),
        s.lineRating(Line.defense),
        s.lineRating(Line.goalkeeper),
      );

  double get overall =>
      attack * 0.3 + midfield * 0.3 + defense * 0.25 + goalkeeping * 0.15;
}

enum MatchEventType { goal, yellowCard, redCard, injury }

class MatchEvent {
  final int minute;
  final MatchEventType type;
  final String team; // 'home' | 'away'
  final String playerId;
  final String? assistId;
  const MatchEvent(this.minute, this.type, this.team, this.playerId,
      {this.assistId});
  @override
  String toString() =>
      "$minute' ${type.name} $team $playerId${assistId == null ? '' : ' (assist $assistId)'}";
}

class TeamMatchStats {
  int goals = 0;
  int shots = 0;
  int shotsOnTarget = 0;
  int saves = 0;
  int yellowCards = 0;
  int redCards = 0;
  int injuries = 0;
  double possession = 0; // 0..1
  double expectedGoals = 0;
}

class MatchResult {
  final int seed;
  final TeamRatings homeRatings, awayRatings;
  final TeamMatchStats home, away;
  final List<MatchEvent> events;
  final String manOfTheMatchId;
  final String manOfTheMatchTeam;
  const MatchResult({
    required this.seed,
    required this.homeRatings,
    required this.awayRatings,
    required this.home,
    required this.away,
    required this.events,
    required this.manOfTheMatchId,
    required this.manOfTheMatchTeam,
  });

  String get scoreLine => '${home.goals} - ${away.goals}';
  String get winner =>
      home.goals > away.goals ? 'home' : (away.goals > home.goals ? 'away' : 'draw');
}

class MatchSimulation {
  /// Simulates one match. Squads should be complete (11+7); a short squad
  /// still simulates on whatever line ratings it has.
  static MatchResult simulate(Squad homeSquad, Squad awaySquad,
      {required int seed}) {
    final rng = Random(seed);
    final hr = TeamRatings.fromSquad(homeSquad);
    final ar = TeamRatings.fromSquad(awaySquad);

    // Possession from midfield difference (logistic, ±~20% swing).
    final control = 1 / (1 + exp(-(hr.midfield - ar.midfield) / 6.0));
    final homePossession = 0.5 + (control - 0.5) * 0.7;

    double lambda(double attack, double def, double gk, double poss,
        {bool homeEdge = false}) {
      final resistance = def * 0.65 + gk * 0.35;
      var l = 1.35 * exp((attack - resistance) / 9.0) * (0.82 + 0.36 * poss);
      if (homeEdge) l *= 1.08;
      return l.clamp(0.15, 4.2);
    }

    final home = TeamMatchStats()
      ..possession = homePossession
      ..expectedGoals =
          lambda(hr.attack, ar.defense, ar.goalkeeping, homePossession,
              homeEdge: true);
    final away = TeamMatchStats()
      ..possession = 1 - homePossession
      ..expectedGoals =
          lambda(ar.attack, hr.defense, hr.goalkeeping, 1 - homePossession);

    home.goals = min(8, _poisson(rng, home.expectedGoals));
    away.goals = min(8, _poisson(rng, away.expectedGoals));

    void fillShots(TeamMatchStats t) {
      final extra = _poisson(rng, 5 + 9 * t.possession);
      t.shots = t.goals + extra + _poisson(rng, 2);
      final onTargetExtra = _poisson(rng, extra * 0.45);
      t.shotsOnTarget = min(t.shots, t.goals + onTargetExtra);
      if (t.shotsOnTarget < t.goals) t.shotsOnTarget = t.goals;
    }

    fillShots(home);
    fillShots(away);
    home.saves = max(0, away.shotsOnTarget - away.goals);
    away.saves = max(0, home.shotsOnTarget - home.goals);

    final events = <MatchEvent>[];
    final motmScore = <String, double>{};
    final motmTeam = <String, String>{};
    void bump(SquadPlayer p, String team, double pts) {
      motmScore[p.id] = (motmScore[p.id] ?? p.power / 50.0) + pts;
      motmTeam[p.id] = team;
    }

    void goalsFor(Squad squad, TeamMatchStats stats, String team) {
      for (var i = 0; i < stats.goals; i++) {
        final scorer = _weightedPick(rng, squad.starters, _scorerWeight);
        String? assistId;
        if (rng.nextDouble() < 0.72) {
          final assist =
              _weightedPick(rng, squad.starters, _assistWeight, exclude: scorer.id);
          assistId = assist.id;
          bump(assist, team, 2);
        }
        events.add(MatchEvent(1 + rng.nextInt(90), MatchEventType.goal, team,
            scorer.id,
            assistId: assistId));
        bump(scorer, team, 3);
      }
    }

    goalsFor(homeSquad, home, 'home');
    goalsFor(awaySquad, away, 'away');

    void discipline(Squad squad, TeamMatchStats stats, String team) {
      stats.yellowCards = min(6, _poisson(rng, 1.6));
      for (var i = 0; i < stats.yellowCards; i++) {
        final p = _weightedPick(rng, squad.starters, _cardWeight);
        events.add(MatchEvent(
            1 + rng.nextInt(90), MatchEventType.yellowCard, team, p.id));
        bump(p, team, -0.5);
      }
      if (rng.nextDouble() < 0.07) {
        stats.redCards = 1;
        final p = _weightedPick(rng, squad.starters, _cardWeight);
        events.add(MatchEvent(
            1 + rng.nextInt(90), MatchEventType.redCard, team, p.id));
        bump(p, team, -2);
      }
      if (rng.nextDouble() < 0.18) {
        stats.injuries = 1;
        final p = squad.starters[rng.nextInt(squad.starters.length)];
        events.add(MatchEvent(
            1 + rng.nextInt(90), MatchEventType.injury, team, p.id));
      }
    }

    discipline(homeSquad, home, 'home');
    discipline(awaySquad, away, 'away');

    // Goalkeepers earn MOTM credit for saves (keeps 0-0 heroes plausible).
    for (final (squad, stats, team) in [
      (homeSquad, home, 'home'),
      (awaySquad, away, 'away'),
    ]) {
      for (final p in squad.starters) {
        bump(p, team, 0); // register everyone
        if (p.line == Line.goalkeeper) bump(p, team, stats.saves * 0.6);
      }
    }

    events.sort((a, b) => a.minute.compareTo(b.minute));
    var motmId = motmScore.keys.first;
    for (final e in motmScore.entries) {
      if (e.value > motmScore[motmId]!) motmId = e.key;
    }

    return MatchResult(
      seed: seed,
      homeRatings: hr,
      awayRatings: ar,
      home: home,
      away: away,
      events: events,
      manOfTheMatchId: motmId,
      manOfTheMatchTeam: motmTeam[motmId]!,
    );
  }

  static int _poisson(Random rng, double lambda) {
    if (lambda <= 0) return 0;
    final limit = exp(-lambda);
    var k = 0;
    var p = 1.0;
    do {
      k++;
      p *= rng.nextDouble();
    } while (p > limit && k < 30);
    return k - 1;
  }

  static double _scorerWeight(SquadPlayer p) => switch (p.line) {
        Line.attack => 10.0 + p.power / 10,
        Line.midfield => 4.0 + p.power / 12,
        Line.defense => 1.2 + p.power / 25,
        Line.goalkeeper => 0.01,
      };

  static double _assistWeight(SquadPlayer p) => switch (p.line) {
        Line.attack => 6.0 + p.power / 12,
        Line.midfield => 7.0 + p.power / 12,
        Line.defense => 2.0 + p.power / 25,
        Line.goalkeeper => 0.2,
      };

  static double _cardWeight(SquadPlayer p) => switch (p.line) {
        Line.defense => 6.0,
        Line.midfield => 4.0,
        Line.attack => 2.0,
        Line.goalkeeper => 0.5,
      };

  static SquadPlayer _weightedPick(
      Random rng, List<SquadPlayer> players, double Function(SquadPlayer) w,
      {String? exclude}) {
    final pool = players.where((p) => p.id != exclude).toList();
    final total = pool.fold(0.0, (s, p) => s + w(p));
    var roll = rng.nextDouble() * total;
    for (final p in pool) {
      roll -= w(p);
      if (roll <= 0) return p;
    }
    return pool.last;
  }
}
