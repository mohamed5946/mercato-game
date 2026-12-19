import '../models/club_item.dart';
import '../models/manager_item.dart';
import '../models/player_item.dart';

class MercatoCatalog {
  final List<PlayerItem> players;
  final List<ClubItem> clubs;
  final List<ManagerItem> managers;

  const MercatoCatalog({
    required this.players,
    required this.clubs,
    required this.managers,
  });

  PlayerItem? playerByUuid(String uuid) {
    for (final p in players) {
      if (p.uuid == uuid) return p;
    }
    return null;
  }

  ClubItem? clubByUuid(String uuid) {
    for (final c in clubs) {
      if (c.uuid == uuid) return c;
    }
    return null;
  }

  ManagerItem? managerByUuid(String uuid) {
    for (final m in managers) {
      if (m.uuid == uuid) return m;
    }
    return null;
  }
}

/// DIP interface: domain & UI depend only on this contract, never on asset/DB I/O.
abstract class CatalogRepository {
  Future<MercatoCatalog> loadCatalog();
}
