import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:mercato_engine/mercato_engine.dart' as eng;
import '../models/club_item.dart';
import '../models/manager_item.dart';
import '../models/player_item.dart';
import 'catalog_repository.dart';
import 'mercato_engine_adapter.dart';

class AssetCatalogRepository implements CatalogRepository {
  final AssetBundle _bundle;
  final String _playersPath;
  final String _managersPath;
  final String _clubsPath;
  final String _registryPath;
  MercatoCatalog? _cached;

  AssetCatalogRepository({
    AssetBundle? bundle,
    String playersPath = 'assets/data/players.json',
    String managersPath = 'assets/data/managers.json',
    String clubsPath = 'assets/data/clubs.json',
    String registryPath = 'assets/data/asset_registry.json',
  })  : _bundle = bundle ?? rootBundle,
        _playersPath = playersPath,
        _managersPath = managersPath,
        _clubsPath = clubsPath,
        _registryPath = registryPath;

  @override
  Future<MercatoCatalog> loadCatalog() async {
    if (_cached != null) return _cached!;

    final results = await Future.wait<String>([
      _bundle.loadString(_playersPath),
      _bundle.loadString(_managersPath),
      _bundle.loadString(_clubsPath),
      _bundle.loadString(_registryPath),
    ]);

    final playersRaw = json.decode(results[0]) as List<dynamic>;
    final managersRaw = json.decode(results[1]) as List<dynamic>;
    final clubsRaw = json.decode(results[2]) as List<dynamic>;
    final registryRaw = json.decode(results[3]) as List<dynamic>;

    final List<PlayerItem> players = playersRaw
        .map((e) => eng.Player.fromJson(e as Map<String, dynamic>))
        .map(MercatoEngineAdapter.toPlayerItem)
        .toList(growable: false);

    final List<ManagerItem> managers = managersRaw
        .map((e) => eng.Manager.fromJson(e as Map<String, dynamic>))
        .map(MercatoEngineAdapter.toManagerItem)
        .toList(growable: false);

    final List<ClubItem> clubs = clubsRaw
        .map((e) => eng.Club.fromJson(e as Map<String, dynamic>))
        .map(MercatoEngineAdapter.toClubItem)
        .toList(growable: false);

    final registryEntries = registryRaw
        .map((e) => eng.AssetEntry.fromJson(e as Map<String, dynamic>));
    final registry = eng.AssetRegistry(registryEntries);

    _cached = MercatoCatalog(
      players: players,
      clubs: clubs,
      managers: managers,
      assetRegistry: registry,
    );
    return _cached!;
  }
}
