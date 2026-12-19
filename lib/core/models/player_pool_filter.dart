import 'player_item.dart';

class PlayerPoolFilter {
  final String id;
  final String titleAr;
  final String bannerAsset;
  final bool Function(PlayerItem player) predicate;

  const PlayerPoolFilter({
    required this.id,
    required this.titleAr,
    required this.bannerAsset,
    required this.predicate,
  });

  static List<PlayerPoolFilter> allPools() => [
        PlayerPoolFilter(
          id: 'all',
          titleAr: 'كل اللاعبين',
          bannerAsset: 'assets/images/banners/all-players-mazad.jpg',
          predicate: (_) => true,
        ),
        PlayerPoolFilter(
          id: 'legends',
          titleAr: 'الأساطير',
          bannerAsset: 'assets/images/banners/legends-mazad.jpg',
          predicate: (p) => p.isLegend,
        ),
        PlayerPoolFilter(
          id: 'egypt',
          titleAr: 'الدوري المصري',
          bannerAsset: 'assets/images/banners/egyptian-league-mazad.jpg',
          predicate: (p) => p.league == 'egypt',
        ),
        PlayerPoolFilter(
          id: 'premier',
          titleAr: 'الدوري الإنجليزي',
          bannerAsset: 'assets/images/banners/premier-league-mazad.jpg',
          predicate: (p) => p.league == 'premier',
        ),
        PlayerPoolFilter(
          id: 'spain',
          titleAr: 'الدوري الإسباني',
          bannerAsset: 'assets/images/banners/spain-mazad.jpg',
          predicate: (p) => p.league == 'spain',
        ),
        PlayerPoolFilter(
          id: 'italy',
          titleAr: 'الدوري الإيطالي',
          bannerAsset: 'assets/images/banners/italy-league-mazad.jpg',
          predicate: (p) => p.league == 'italy',
        ),
        PlayerPoolFilter(
          id: 'germany',
          titleAr: 'الدوري الألماني',
          bannerAsset: 'assets/images/banners/germany-league-mazad.jpg',
          predicate: (p) => p.league == 'germany',
        ),
        PlayerPoolFilter(
          id: 'france',
          titleAr: 'الدوري الفرنسي',
          bannerAsset: 'assets/images/banners/france-league-mazad.jpg',
          predicate: (p) => p.league == 'france',
        ),
      ];
}
