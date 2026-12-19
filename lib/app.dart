import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'core/repositories/catalog_repository.dart';
import 'core/repositories/room_repository.dart';
import 'core/theme/mercato_theme.dart';
import 'features/shell/main_shell_screen.dart';

class MercatoApp extends StatelessWidget {
  final CatalogRepository catalogRepository;
  final RoomRepository roomRepository;

  const MercatoApp({
    super.key,
    required this.catalogRepository,
    required this.roomRepository,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ميركاتو',
      debugShowCheckedModeBanner: false,
      theme: MercatoTheme.build(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: MainShellScreen(
        catalogRepository: catalogRepository,
        roomRepository: roomRepository,
      ),
    );
  }
}
