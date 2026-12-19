class ManagerItem {
  final String uuid;
  final String nameAr;
  final String nameEn;
  final int level;
  final String league;

  const ManagerItem({
    required this.uuid,
    required this.nameAr,
    required this.nameEn,
    required this.level,
    required this.league,
  });

  String get assetPath => 'assets/images/managers/$uuid.webp';

  factory ManagerItem.fromJson(Map<String, dynamic> json) {
    return ManagerItem(
      uuid: json['uuid'] as String,
      nameAr: json['name_ar'] as String,
      nameEn: json['name_en'] as String,
      level: (json['level'] as num?)?.toInt() ?? 4,
      league: json['league'] as String? ?? 'other',
    );
  }
}
