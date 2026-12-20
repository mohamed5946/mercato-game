import 'package:mercato_engine/mercato_engine.dart' as eng;
import '../models/club_item.dart';
import '../models/manager_item.dart';
import '../models/player_item.dart';

class MercatoCatalog {
  final List<PlayerItem> players;
  final List<ClubItem> clubs;
  final List<ManagerItem> managers;
  final eng.AssetRegistry? assetRegistry;

  const MercatoCatalog({
    required this.players,
    required this.clubs,
    required this.managers,
    this.assetRegistry,
  });

  /// Approved records only — REVIEW records stay in catalog/registry but are
  /// excluded from playable match draws per Mohamed's rule.
  List<PlayerItem> get playablePlayers =>
      players.where((p) => p.isApproved).toList(growable: false);

  List<ManagerItem> get playableManagers =>
      managers.where((m) => m.isApproved).toList(growable: false);

  List<ClubItem> get playableClubs =>
      clubs.where((c) => c.isApproved).toList(growable: false);

  PlayerItem? playerById(String id) {
    for (final p in players) {
      if (p.id == id || p.uuid == id) return p;
    }
    return null;
  }

  PlayerItem? playerByUuid(String uuid) {
    for (final p in players) {
      if (p.uuid == uuid) return p;
    }
    return null;
  }

  ClubItem? clubById(String id) {
    for (final c in clubs) {
      if (c.id == id || c.uuid == id) return c;
    }
    return null;
  }

  ClubItem? clubByUuid(String uuid) {
    for (final c in clubs) {
      if (c.uuid == uuid) return c;
    }
    return null;
  }

  ManagerItem? managerById(String id) {
    for (final m in managers) {
      if (m.id == id || m.uuid == id) return m;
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
