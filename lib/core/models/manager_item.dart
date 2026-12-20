class ManagerItem {
  final String id; // e.g. MGR-0001
  final String uuid;
  final String nameAr;
  final String nameEn;
  final int level;
  final String league;
  final bool isApproved;

  const ManagerItem({
    this.id = '',
    required this.uuid,
    required this.nameAr,
    required this.nameEn,
    required this.level,
    required this.league,
    this.isApproved = true,
  });

  String get effectiveId => id.isNotEmpty ? id : uuid;
  String get assetPath => 'assets/images/managers/$uuid.webp';

  factory ManagerItem.fromJson(Map<String, dynamic> json) {
    return ManagerItem(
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
