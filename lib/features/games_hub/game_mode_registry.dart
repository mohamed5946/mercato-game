import '../../core/models/game_mode_descriptor.dart';
import '../../core/repositories/catalog_repository.dart';
import '../../core/repositories/room_repository.dart';
import '../billion_auction/presentation/billion_setup_screen.dart';

/// OCP: Register all 10 Mercato game modes in one place.
/// Adding each upcoming mode only registers its builder here without editing existing modes.
class GameModeRegistry {
  final CatalogRepository catalogRepository;
  final RoomRepository roomRepository;

  const GameModeRegistry({
    required this.catalogRepository,
    required this.roomRepository,
  });

  List<GameModeDescriptor> buildAllModes() => [
        GameModeDescriptor(
          id: 'billion_auction',
          titleAr: 'مزاد المليار',
          subtitleAr: '20 جولة • ميزانية 1,000M • 16 كارت أكشن',
          imageAsset: 'assets/images/games/billion.webp',
          isPlayableNow: true,
          activePlayersHint: 12,
          screenBuilder: (_) => BillionSetupScreen(
            catalogRepository: catalogRepository,
            roomRepository: roomRepository,
          ),
        ),
        const GameModeDescriptor(
          id: 'bakat',
          titleAr: 'باكات فيها اللي مكفيها',
          subtitleAr: 'فتح باكات وبناء تشكيلة — المرحلة 2',
          imageAsset: 'assets/images/games/bakat.webp',
          isPlayableNow: false,
          activePlayersHint: 3,
        ),
        const GameModeDescriptor(
          id: 'yadoubak',
          titleAr: 'يا دوبك',
          subtitleAr: 'تحدي التقييم الدقيق — المرحلة 2',
          imageAsset: 'assets/images/games/yadoubak.webp',
          isPlayableNow: false,
          activePlayersHint: 2,
        ),
        const GameModeDescriptor(
          id: 'habda',
          titleAr: 'هبدة مرتدة',
          subtitleAr: 'معلومات كروية سريعة — المرحلة 3',
          imageAsset: 'assets/images/games/habda.webp',
          isPlayableNow: false,
        ),
        const GameModeDescriptor(
          id: 'morgeeha',
          titleAr: 'المرجيحة',
          subtitleAr: 'صراع النقاط المتقلب — المرحلة 3',
          imageAsset: 'assets/images/games/morgeeha.webp',
          isPlayableNow: false,
        ),
        const GameModeDescriptor(
          id: 'maseeda',
          titleAr: 'المصيدة',
          subtitleAr: 'تحدي الألغام الكروية — المرحلة 3',
          imageAsset: 'assets/images/games/maseeda.webp',
          isPlayableNow: false,
        ),
        const GameModeDescriptor(
          id: 'auction',
          titleAr: 'المزاد الكلاسيكي',
          subtitleAr: 'مزاد سريع بدون كروت — المرحلة 4',
          imageAsset: 'assets/images/games/auction.webp',
          isPlayableNow: false,
        ),
        const GameModeDescriptor(
          id: 'hawaratgy',
          titleAr: 'حواراتجي',
          subtitleAr: 'كشف الكذب الكروي — المرحلة 4',
          imageAsset: 'assets/images/games/hawaratgy.webp',
          isPlayableNow: false,
        ),
        const GameModeDescriptor(
          id: 'safi',
          titleAr: 'صافي',
          subtitleAr: 'تحدي الاختيار الصافي — المرحلة 4',
          imageAsset: 'assets/images/games/safi.webp',
          isPlayableNow: false,
        ),
        const GameModeDescriptor(
          id: 'invisible',
          titleAr: 'المختفي',
          subtitleAr: 'خمن اللاعب المخفي — المرحلة 4',
          imageAsset: 'assets/images/games/invisible.webp',
          isPlayableNow: false,
        ),
      ];
}
