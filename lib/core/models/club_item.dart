class ClubItem {
  final String uuid;
  final String nameAr;
  final String nameEn;
  final int level;
  final String league;

  const ClubItem({
    required this.uuid,
    required this.nameAr,
    required this.nameEn,
    required this.level,
    required this.league,
  });

  String get assetPath => 'assets/images/clubs/$uuid.webp';

  factory ClubItem.fromJson(Map<String, dynamic> json) {
    return ClubItem(
      uuid: json['uuid'] as String,
      nameAr: json['name_ar'] as String,
      nameEn: json['name_en'] as String,
      level: (json['level'] as num?)?.toInt() ?? 4,
      league: json['league'] as String? ?? 'other',
    );
  }
}
