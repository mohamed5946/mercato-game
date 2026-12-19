import '../../../core/models/club_item.dart';
import '../../../core/models/manager_item.dart';
import '../../../core/models/player_item.dart';

class AcquiredPlayer {
  final PlayerItem player;
  final int paidPriceM;
  final int acquiredRound;
  final bool weakenedByBankruptcy;

  const AcquiredPlayer({
    required this.player,
    required this.paidPriceM,
    required this.acquiredRound,
    this.weakenedByBankruptcy = false,
  });

  int get effectiveOvr =>
      weakenedByBankruptcy ? (player.ovr - 4).clamp(65, 99) : player.ovr;

  AcquiredPlayer copyWith({
    PlayerItem? player,
    int? paidPriceM,
    bool? weakenedByBankruptcy,
  }) {
    return AcquiredPlayer(
      player: player ?? this.player,
      paidPriceM: paidPriceM ?? this.paidPriceM,
      acquiredRound: acquiredRound,
      weakenedByBankruptcy: weakenedByBankruptcy ?? this.weakenedByBankruptcy,
    );
  }
}

class SquadSlot {
  final String id;
  final String label;
  final PositionGroup group;
  final bool isStarter;
  final AcquiredPlayer? occupant;

  const SquadSlot({
    required this.id,
    required this.label,
    required this.group,
    required this.isStarter,
    this.occupant,
  });

  bool get isEmpty => occupant == null;

  SquadSlot withOccupant(AcquiredPlayer? newOccupant) => SquadSlot(
        id: id,
        label: label,
        group: group,
        isStarter: isStarter,
        occupant: newOccupant,
      );
}

class TeamSquad {
  final List<SquadSlot> starters;
  final List<SquadSlot> bench;
  final ManagerItem? manager;
  final ClubItem? club;

  const TeamSquad({
    required this.starters,
    required this.bench,
    this.manager,
    this.club,
  });

  /// 11 Starters (4-3-3) + 7 Bench (2 FWD, 2 MID, 2 DEF, 1 GK) = 18 slots
  factory TeamSquad.empty() {
    return const TeamSquad(
      starters: [
        SquadSlot(id: 's_gk', label: 'GK', group: PositionGroup.gk, isStarter: true),
        SquadSlot(id: 's_lb', label: 'LB', group: PositionGroup.def, isStarter: true),
        SquadSlot(id: 's_cb1', label: 'CB', group: PositionGroup.def, isStarter: true),
        SquadSlot(id: 's_cb2', label: 'CB', group: PositionGroup.def, isStarter: true),
        SquadSlot(id: 's_rb', label: 'RB', group: PositionGroup.def, isStarter: true),
        SquadSlot(id: 's_cm1', label: 'CM', group: PositionGroup.mid, isStarter: true),
        SquadSlot(id: 's_cam', label: 'CAM', group: PositionGroup.mid, isStarter: true),
        SquadSlot(id: 's_cm2', label: 'CM', group: PositionGroup.mid, isStarter: true),
        SquadSlot(id: 's_lw', label: 'LW', group: PositionGroup.fwd, isStarter: true),
        SquadSlot(id: 's_st', label: 'ST', group: PositionGroup.fwd, isStarter: true),
        SquadSlot(id: 's_rw', label: 'RW', group: PositionGroup.fwd, isStarter: true),
      ],
      bench: [
        SquadSlot(id: 'b_gk', label: 'حراسة', group: PositionGroup.gk, isStarter: false),
        SquadSlot(id: 'b_def1', label: 'دفاع', group: PositionGroup.def, isStarter: false),
        SquadSlot(id: 'b_def2', label: 'دفاع', group: PositionGroup.def, isStarter: false),
        SquadSlot(id: 'b_mid1', label: 'وسط', group: PositionGroup.mid, isStarter: false),
        SquadSlot(id: 'b_mid2', label: 'وسط', group: PositionGroup.mid, isStarter: false),
        SquadSlot(id: 'b_fwd1', label: 'هجوم', group: PositionGroup.fwd, isStarter: false),
        SquadSlot(id: 'b_fwd2', label: 'هجوم', group: PositionGroup.fwd, isStarter: false),
      ],
    );
  }

  List<SquadSlot> get allSlots => [...starters, ...bench];

  int get filledCount => allSlots.where((s) => !s.isEmpty).length;

  List<SquadSlot> availableSlotsFor(PositionGroup group) {
    final matching = allSlots.where((s) => s.isEmpty && s.group == group).toList();
    if (matching.isNotEmpty) return matching;
    return allSlots.where((s) => s.isEmpty).toList();
  }

  TeamSquad placeInSlot(String slotId, AcquiredPlayer player) {
    return TeamSquad(
      starters: starters
          .map((s) => s.id == slotId ? s.withOccupant(player) : s)
          .toList(growable: false),
      bench: bench
          .map((s) => s.id == slotId ? s.withOccupant(player) : s)
          .toList(growable: false),
      manager: manager,
      club: club,
    );
  }

  TeamSquad replaceOccupant(String slotId, AcquiredPlayer? newOccupant) =>
      placeInSlotNullable(slotId, newOccupant);

  TeamSquad placeInSlotNullable(String slotId, AcquiredPlayer? player) {
    return TeamSquad(
      starters: starters
          .map((s) => s.id == slotId ? s.withOccupant(player) : s)
          .toList(growable: false),
      bench: bench
          .map((s) => s.id == slotId ? s.withOccupant(player) : s)
          .toList(growable: false),
      manager: manager,
      club: club,
    );
  }

  TeamSquad withManager(ManagerItem m) => TeamSquad(
        starters: starters,
        bench: bench,
        manager: m,
        club: club,
      );

  TeamSquad withClub(ClubItem c) => TeamSquad(
        starters: starters,
        bench: bench,
        manager: manager,
        club: c,
      );
}
