class ClubItem {
  final String id; // e.g. CLB-0001
  final String uuid;
  final String nameAr;
  final String nameEn;
  final int level;
  final String league;
  final bool isApproved;

  const ClubItem({
    this.id = '',
    required this.uuid,
    required this.nameAr,
    required this.nameEn,
    required this.level,
    required this.league,
    this.isApproved = true,
  });

  String get effectiveId => id.isNotEmpty ? id : uuid;
  String get assetPath => 'assets/images/clubs/$uuid.webp';

  factory ClubItem.fromJson(Map<String, dynamic> json) {
    return ClubItem(
      id: json['id'] as String? ?? '',
      uuid: json['uuid'] as String,
      nameAr: json['name_ar'] as String,
      nameEn: json['name_en'] as String,
      level: (json['level'] as num?)?.toInt() ?? 4,
      league: json['league'] as String? ?? 'other',
      isApproved: (json['status'] as String? ?? 'APPROVED') == 'APPROVED',
    );
  }
}
