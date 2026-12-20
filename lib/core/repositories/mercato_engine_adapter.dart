import 'package:mercato_engine/mercato_engine.dart' as eng;
import '../models/club_item.dart';
import '../models/manager_item.dart';
import '../models/player_item.dart';
import '../../features/billion_auction/domain/squad_slot.dart';

/// Single adapter boundary between pure-Dart `mercato_engine` models and Flutter UI models.
/// UI widgets never parse JSON directly and never duplicate engine mappings.
class MercatoEngineAdapter {
  const MercatoEngineAdapter._();

  static String tierFromId(String id) {
    final dash = id.indexOf('-');
    if (dash > 0) return id.substring(0, dash).toUpperCase();
    return 'GLD';
  }

  static PositionGroup positionGroupFromLine(eng.Line? line) {
    switch (line) {
      case eng.Line.goalkeeper:
        return PositionGroup.gk;
      case eng.Line.defense:
        return PositionGroup.def;
      case eng.Line.attack:
        return PositionGroup.fwd;
      case eng.Line.midfield:
      case null:
        return PositionGroup.mid;
    }
  }

  static eng.Line lineFromPositionGroup(PositionGroup group) {
    switch (group) {
      case PositionGroup.gk:
        return eng.Line.goalkeeper;
      case PositionGroup.def:
        return eng.Line.defense;
      case PositionGroup.mid:
        return eng.Line.midfield;
      case PositionGroup.fwd:
        return eng.Line.attack;
    }
  }

  static PlayerItem toPlayerItem(eng.Player p) {
    final tier = tierFromId(p.id);
    final pos = (p.position ?? 'CM').toUpperCase();
    final line = eng.lineOf(pos);
    final flag = p.flag;
    final flagAsset = (flag != null && flag.isNotEmpty)
        ? (flag.startsWith('FLAG-')
            ? 'assets/images/flags/$flag'
            : 'assets/images/flags/FLAG-$flag')
        : '';
    return PlayerItem(
      id: p.id,
      uuid: p.originalUuid,
      nameAr: p.nameAr,
      nameEn: p.nameEn,
      tier: tier,
      categoryAr: p.category,
      position: pos,
      group: positionGroupFromLine(line),
      ovr: p.powerEstimate,
      pace: (p.powerEstimate - 3).clamp(50, 99),
      isLegend: tier == 'LEG' || tier == 'CLE' || tier == 'RET' || tier == 'R86',
      league: p.clubId ?? 'other',
      flagAsset: flagAsset,
      isApproved: p.status == eng.RecordStatus.approved &&
          p.position != null &&
          eng.lineOf(p.position) != null,
    );
  }

  static ManagerItem toManagerItem(eng.Manager m) {
    return ManagerItem(
      id: m.id,
      uuid: m.originalUuid,
      nameAr: m.nameAr ?? 'غير معروف',
      nameEn: m.nameEn ?? 'UNKNOWN',
      level: m.confidence == 'high' ? 4 : 3,
      league: 'other',
      isApproved: m.status == eng.RecordStatus.approved &&
          (m.nameEn != null && m.nameEn!.trim().isNotEmpty),
    );
  }

  static ClubItem toClubItem(eng.Club c) {
    return ClubItem(
      id: c.id,
      uuid: c.originalUuid,
      nameAr: c.nameAr ?? 'غير معروف',
      nameEn: c.nameEn ?? 'UNKNOWN',
      level: c.confidence == 'high' ? 4 : 3,
      league: 'other',
      isApproved: c.status == eng.RecordStatus.approved &&
          (c.nameEn != null && c.nameEn!.trim().isNotEmpty),
    );
  }

  static eng.SquadPlayer toSquadPlayer(
    PlayerItem item, {
    int? overridePower,
  }) {
    final pos = eng.lineOf(item.position) != null
        ? item.position
        : switch (item.group) {
            PositionGroup.gk => 'GK',
            PositionGroup.def => 'CB',
            PositionGroup.mid => 'CM',
            PositionGroup.fwd => 'ST',
          };
    return eng.SquadPlayer(
      id: item.id.isNotEmpty ? item.id : item.uuid,
      position: pos,
      power: overridePower ?? item.ovr,
      category: item.categoryAr,
    );
  }

  static eng.Squad toEngineSquad(TeamSquad squad) {
    final s = eng.Squad();
    for (final slot in squad.starters) {
      final occ = slot.occupant;
      if (occ != null) {
        final sp = toSquadPlayer(occ.player, overridePower: occ.effectiveOvr);
        if (!s.contains(sp.id)) {
          try {
            s.addStarter(sp);
          } on eng.SquadException {
            // Preserve valid partial state if caller is mid-construction.
          }
        }
      }
    }
    for (final slot in squad.bench) {
      final occ = slot.occupant;
      if (occ != null) {
        final sp = toSquadPlayer(occ.player, overridePower: occ.effectiveOvr);
        if (!s.contains(sp.id)) {
          try {
            s.addBench(sp);
          } on eng.SquadException {
            // Preserve valid partial state if caller is mid-construction.
          }
        }
      }
    }
    return s;
  }

  static String? flutterAssetPathForEntry(eng.AssetEntry entry) {
    final id = entry.id;
    if (id.startsWith('POW-')) return 'assets/images/cards/$id.webp';
    if (id.startsWith('AUC-')) return 'assets/images/auction/$id.webp';
    if (id.startsWith('FRM-') ||
        id.startsWith('RIB-') ||
        id.startsWith('FLGFRM-')) {
      return 'assets/images/frames/$id.png';
    }
    if (id.startsWith('FLAG-')) return 'assets/images/flags/$id.png';
    if (entry.kind == 'player') return 'assets/images/players/$id.webp';
    return null;
  }
}
