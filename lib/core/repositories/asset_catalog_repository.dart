import 'dart:convert';
import 'package:flutter/services.dart';
import '../models/club_item.dart';
import '../models/manager_item.dart';
import '../models/player_item.dart';
import 'catalog_repository.dart';

class AssetCatalogRepository implements CatalogRepository {
  final AssetBundle _bundle;
  final String _assetPath;
  MercatoCatalog? _cached;

  AssetCatalogRepository({
    AssetBundle? bundle,
    String assetPath = 'assets/data/mercato_catalog.json',
  })  : _bundle = bundle ?? rootBundle,
        _assetPath = assetPath;

  @override
  Future<MercatoCatalog> loadCatalog() async {
    if (_cached != null) return _cached!;
    final raw = await _bundle.loadString(_assetPath);
    final decoded = json.decode(raw) as Map<String, dynamic>;

    final players = (decoded['players'] as List<dynamic>)
        .map((e) => PlayerItem.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
    final clubs = (decoded['clubs'] as List<dynamic>)
        .map((e) => ClubItem.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
    final managers = (decoded['managers'] as List<dynamic>)
        .map((e) => ManagerItem.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);

    _cached = MercatoCatalog(
      players: players,
      clubs: clubs,
      managers: managers,
    );
    return _cached!;
  }
}
