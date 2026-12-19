enum PositionGroup { gk, def, mid, fwd }

class PlayerItem {
  final String uuid;
  final String nameAr;
  final String nameEn;
  final String position;
  final PositionGroup group;
  final int ovr;
  final int pace;
  final bool isLegend;
  final String league;

  const PlayerItem({
    required this.uuid,
    required this.nameAr,
    required this.nameEn,
    required this.position,
    required this.group,
    required this.ovr,
    required this.pace,
    required this.isLegend,
    required this.league,
  });

  String get assetPath => 'assets/images/players/$uuid.webp';

  factory PlayerItem.fromJson(Map<String, dynamic> json) {
    final groupStr = (json['group'] as String? ?? 'MID').toUpperCase();
    final group = switch (groupStr) {
      'GK' => PositionGroup.gk,
      'DEF' => PositionGroup.def,
      'FWD' => PositionGroup.fwd,
      _ => PositionGroup.mid,
    };
    return PlayerItem(
      uuid: json['uuid'] as String,
      nameAr: json['name_ar'] as String,
      nameEn: json['name_en'] as String,
      position: (json['pos'] as String? ?? 'CM').toUpperCase(),
      group: group,
      ovr: (json['ovr'] as num?)?.toInt() ?? 78,
      pace: (json['pace'] as num?)?.toInt() ?? 75,
      isLegend: json['legend'] as bool? ?? false,
      league: json['league'] as String? ?? 'other',
    );
  }
}
