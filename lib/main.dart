import 'package:flutter/material.dart';
import 'app.dart';
import 'core/repositories/asset_catalog_repository.dart';
import 'core/repositories/local_room_repository.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // DIP composition root: swap LocalRoomRepository with FirestoreRoomRepository once Firebase is configured.
  final catalogRepository = AssetCatalogRepository();
  final roomRepository = LocalRoomRepository();

  runApp(
    MercatoApp(
      catalogRepository: catalogRepository,
      roomRepository: roomRepository,
    ),
  );
}
