import '../../../core/models/player_item.dart';
import 'squad_slot.dart';

class LineStrength {
  final int attack;
  final int midfield;
  final int defense;
  final int goalkeeper;

  const LineStrength({
    required this.attack,
    required this.midfield,
    required this.defense,
    required this.goalkeeper,
  });

  int get total => attack + midfield + defense + goalkeeper;
}

class TeamPowerReport {
  final LineStrength starterLines;
  final LineStrength benchLines;
  final double gkPwr;
  final double defPwr;
  final double midPwr;
  final double fwdPwr;
  final double chemistryBonus;
  final double managerClubBonus;
  final double finalPwr;

  const TeamPowerReport({
    required this.starterLines,
    required this.benchLines,
    required this.gkPwr,
    required this.defPwr,
    required this.midPwr,
    required this.fwdPwr,
    required this.chemistryBonus,
    required this.managerClubBonus,
    required this.finalPwr,
  });
}

/// SRP: Computes exact squad power (Starters 100%, Bench 50%, Chemistry + Manager/Club).
class PowerCalculator {
  static TeamPowerReport evaluate(TeamSquad squad) {
    int sumGroup(List<SquadSlot> slots, PositionGroup group) {
      var sum = 0;
      for (final s in slots) {
        if (s.group == group && s.occupant != null) {
          sum += s.occupant!.effectiveOvr;
        }
      }
      return sum;
    }

    final starterLines = LineStrength(
      attack: sumGroup(squad.starters, PositionGroup.fwd),
      midfield: sumGroup(squad.starters, PositionGroup.mid),
      defense: sumGroup(squad.starters, PositionGroup.def),
      goalkeeper: sumGroup(squad.starters, PositionGroup.gk),
    );

    final benchLines = LineStrength(
      attack: sumGroup(squad.bench, PositionGroup.fwd),
      midfield: sumGroup(squad.bench, PositionGroup.mid),
      defense: sumGroup(squad.bench, PositionGroup.def),
      goalkeeper: sumGroup(squad.bench, PositionGroup.gk),
    );

    // Weighted averages (starters 100%, bench 50%) scaled to ~0..100 PWR
    final gkWeighted = starterLines.goalkeeper + (benchLines.goalkeeper * 0.5);
    final defWeighted = starterLines.defense + (benchLines.defense * 0.5);
    final midWeighted = starterLines.midfield + (benchLines.midfield * 0.5);
    final fwdWeighted = starterLines.attack + (benchLines.attack * 0.5);

    // Normalized line contributions matching the reference breakdown (~8.9 GK, ~34.9 DEF, ~27.0 MID, ~27.6 FWD)
    final gkPwr = (gkWeighted / 1.5) * 0.10;
    final defPwr = (defWeighted / 5.0) * 0.38;
    final midPwr = (midWeighted / 4.0) * 0.28;
    final fwdPwr = (fwdWeighted / 4.0) * 0.28;

    // Chemistry bonus: same-league pairs in starters
    final leagueCounts = <String, int>{};
    for (final s in squad.starters) {
      final occ = s.occupant;
      if (occ != null && occ.player.league != 'other') {
        leagueCounts[occ.player.league] =
            (leagueCounts[occ.player.league] ?? 0) + 1;
      }
    }
    var chem = 0.0;
    for (final count in leagueCounts.values) {
      if (count >= 2) chem += (count - 1) * 0.12;
    }
    chem = chem.clamp(0.0, 2.5);

    // Manager & Club bonus
    final mgrBonus = (squad.manager?.level == 5) ? 1.2 : 0.6;
    final clubBonus = (squad.club?.level == 5) ? 1.0 : 0.5;
    final mcBonus = mgrBonus + clubBonus;

    final finalPwr = gkPwr + defPwr + midPwr + fwdPwr + chem + mcBonus;

    return TeamPowerReport(
      starterLines: starterLines,
      benchLines: benchLines,
      gkPwr: gkPwr,
      defPwr: defPwr,
      midPwr: midPwr,
      fwdPwr: fwdPwr,
      chemistryBonus: chem,
      managerClubBonus: mcBonus,
      finalPwr: finalPwr,
    );
  }
}
