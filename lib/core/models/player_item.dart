enum PositionGroup { gk, def, mid, fwd }

class PlayerItem {
  final String id; // e.g. LEG-157, CLE-001, GLD-042
  final String uuid;
  final String nameAr;
  final String nameEn;
  final String tier; // LEG, CLE, CPR, GLD, SLV, RET, R86
  final String categoryAr;
  final String position;
  final PositionGroup group;
  final int ovr;
  final int pace;
  final bool isLegend;
  final String league;
  final String flagAsset;
  final bool isApproved;

  const PlayerItem({
    this.id = '',
    required this.uuid,
    required this.nameAr,
    required this.nameEn,
    this.tier = 'GLD',
    this.categoryAr = 'جولد',
    required this.position,
    required this.group,
    required this.ovr,
    required this.pace,
    required this.isLegend,
    required this.league,
    this.flagAsset = '',
    this.isApproved = true,
  });

  String get assetPath => id.isNotEmpty
      ? 'assets/images/players/$id.webp'
      : 'assets/images/players/$uuid.webp';

  String get frameAsset => 'assets/images/frames/FRM-$tier.png';
  String get ribbonAsset => 'assets/images/frames/RIB-$tier.png';
  String get flagFrameAsset => 'assets/images/frames/FLGFRM-$tier.png';

  /// Normalized name key used to prevent duplicate players with different photos
  /// or player/manager overlap (e.g. Zinedine Zidane).
  String get normalizedIdentityKey =>
      nameEn.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  factory PlayerItem.fromJson(Map<String, dynamic> json) {
    final groupStr = (json['group'] as String? ?? 'MID').toUpperCase();
    final group = switch (groupStr) {
      'GK' => PositionGroup.gk,
      'DEF' => PositionGroup.def,
      'FWD' => PositionGroup.fwd,
      _ => PositionGroup.mid,
    };
    return PlayerItem(
      id: json['id'] as String? ?? '',
      uuid: json['uuid'] as String,
      nameAr: json['name_ar'] as String,
      nameEn: json['name_en'] as String,
      tier: (json['tier'] as String? ?? 'GLD').toUpperCase(),
      categoryAr: json['category_ar'] as String? ?? 'جولد',
      position: (json['pos'] as String? ?? 'CM').toUpperCase(),
      group: group,
      ovr: (json['ovr'] as num?)?.toInt() ?? 78,
      pace: (json['pace'] as num?)?.toInt() ?? 75,
      isLegend: json['legend'] as bool? ?? false,
      league: json['league'] as String? ?? 'other',
      flagAsset: json['flag_asset'] as String? ?? '',
    );
  }
}
