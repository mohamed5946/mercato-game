enum RecordStatus { approved, review }
RecordStatus statusFrom(String? s) => s == 'APPROVED' ? RecordStatus.approved : RecordStatus.review;

class Player {
  final String id, nameAr, nameEn, category, folder, image, originalNumber, originalUuid;
  final int powerEstimate; final String? position, flag, clubId; final RecordStatus status;
  const Player({required this.id, required this.nameAr, required this.nameEn, required this.category,
    required this.folder, required this.powerEstimate, required this.position, required this.flag,
    required this.clubId, required this.image, required this.originalNumber, required this.originalUuid, required this.status});
  factory Player.fromJson(Map<String, dynamic> j) => Player(id: j['id'], nameAr: j['nameAr'], nameEn: j['nameEn'],
    category: j['category'], folder: j['folder'], powerEstimate: j['powerEstimate'], position: j['position'],
    flag: j['flag'], clubId: j['clubId'], image: j['image'], originalNumber: j['originalNumber'],
    originalUuid: j['originalUuid'], status: statusFrom(j['status']));
  Map<String, dynamic> toJson() => {'id': id, 'nameAr': nameAr, 'nameEn': nameEn, 'category': category,
    'folder': folder, 'powerEstimate': powerEstimate, 'position': position, 'flag': flag, 'clubId': clubId,
    'image': image, 'originalNumber': originalNumber, 'originalUuid': originalUuid,
    'status': status == RecordStatus.approved ? 'APPROVED' : 'REVIEW'};
}
class Manager {
  final String id, image, originalNumber, originalUuid, confidence; final String? nameAr, nameEn; final RecordStatus status;
  const Manager({required this.id, required this.nameAr, required this.nameEn, required this.confidence,
    required this.image, required this.originalNumber, required this.originalUuid, required this.status});
  factory Manager.fromJson(Map<String, dynamic> j) => Manager(id: j['id'], nameAr: j['nameAr'], nameEn: j['nameEn'],
    confidence: j['confidence'], image: j['image'], originalNumber: j['originalNumber'],
    originalUuid: j['originalUuid'], status: statusFrom(j['status']));
}
class Club {
  final String id, image, originalNumber, originalUuid, confidence; final String? nameAr, nameEn; final RecordStatus status;
  const Club({required this.id, required this.nameAr, required this.nameEn, required this.confidence,
    required this.image, required this.originalNumber, required this.originalUuid, required this.status});
  factory Club.fromJson(Map<String, dynamic> j) => Club(id: j['id'], nameAr: j['nameAr'], nameEn: j['nameEn'],
    confidence: j['confidence'], image: j['image'], originalNumber: j['originalNumber'],
    originalUuid: j['originalUuid'], status: statusFrom(j['status']));
}
class AssetEntry {
  final String id, kind, image; final RecordStatus status;
  const AssetEntry({required this.id, required this.kind, required this.image, required this.status});
  factory AssetEntry.fromJson(Map<String, dynamic> j) =>
      AssetEntry(id: j['id'], kind: j['kind'], image: j['image'], status: statusFrom(j['status']));
}
class AssetRegistry {
  final Map<String, AssetEntry> _byId;
  AssetRegistry(Iterable<AssetEntry> entries) : _byId = {for (final e in entries) e.id: e} {
    if (_byId.length != entries.length) throw ArgumentError('duplicate asset IDs');
  }
  AssetEntry? operator [](String id) => _byId[id];
  int get length => _byId.length;
  Iterable<AssetEntry> get entries => _byId.values;
}
