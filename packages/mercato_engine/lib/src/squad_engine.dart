/// Squad engine (PHASE3) — pure Dart, no UI.
///
/// Rules implemented (from the confirmed game structure):
///  * 11 starters + 7 bench.
///  * No duplicated player inside one squad (starters + bench together).
///  * Starter line limits: exactly 1 GK, 3–5 defenders, 2–5 midfielders,
///    1–3 attackers (the auction's default XI is GK/LB/CB/CB/RB/CM/CM/CAM/
///    LW/RW/ST = 1-4-3-3, which sits inside these bounds and allows the
///    SwapBench card to reshape the formation within limits).
///  * Bench composition is fixed: 2 attackers, 2 midfielders, 2 defenders,
///    1 goalkeeper (mirrors bench rounds 12–18 of the auction).
///  * Strength: a starter counts at full power, a bench player at half.
import 'models.dart';

/// The four pitch lines every position belongs to.
enum Line { goalkeeper, defense, midfield, attack }

/// Maps a position code to its line. Unknown/null positions return null so
/// callers can reject them instead of guessing.
Line? lineOf(String? position) {
  switch (position) {
    case 'GK':
      return Line.goalkeeper;
    case 'LB':
    case 'RB':
    case 'CB':
      return Line.defense;
    case 'CDM':
    case 'CM':
    case 'CAM':
      return Line.midfield;
    case 'LW':
    case 'RW':
    case 'ST':
      return Line.attack;
    default:
      return null;
  }
}

/// Minimal player view the engines work with (decoupled from asset data).
class SquadPlayer {
  final String id;
  final String position;
  final int power;
  final String category;
  const SquadPlayer({
    required this.id,
    required this.position,
    required this.power,
    this.category = '',
  });

  factory SquadPlayer.fromPlayer(Player p) {
    final pos = p.position;
    if (pos == null || lineOf(pos) == null) {
      throw ArgumentError('player ${p.id} has no usable position: $pos');
    }
    return SquadPlayer(
        id: p.id, position: pos, power: p.powerEstimate, category: p.category);
  }

  Line get line => lineOf(position)!;

  SquadPlayer copyWith({String? id, int? power}) => SquadPlayer(
      id: id ?? this.id,
      position: position,
      power: power ?? this.power,
      category: category);

  @override
  String toString() => '$id($position,$power)';
}

class SquadException implements Exception {
  final String message;
  SquadException(this.message);
  @override
  String toString() => 'SquadException: $message';
}

/// Starter line bounds: [min, max] per line.
const starterLineLimits = <Line, List<int>>{
  Line.goalkeeper: [1, 1],
  Line.defense: [3, 5],
  Line.midfield: [2, 5],
  Line.attack: [1, 3],
};

/// Exact bench composition (also the per-line cap while the bench fills up).
const benchLineQuota = <Line, int>{
  Line.attack: 2,
  Line.midfield: 2,
  Line.defense: 2,
  Line.goalkeeper: 1,
};

const starterCount = 11;
const benchCount = 7;

/// A mutable squad under construction. Mutations validate eagerly and throw
/// [SquadException] on any rule breach; [validate] reports every problem of
/// a (possibly incomplete) squad without throwing.
class Squad {
  final List<SquadPlayer> starters = [];
  final List<SquadPlayer> bench = [];

  Squad();

  /// Builds a squad from already-split lists, validating eagerly.
  factory Squad.of(List<SquadPlayer> starters, List<SquadPlayer> bench) {
    final s = Squad();
    for (final p in starters) {
      s.addStarter(p);
    }
    for (final p in bench) {
      s.addBench(p);
    }
    return s;
  }

  List<SquadPlayer> get all => [...starters, ...bench];
  bool get isComplete =>
      starters.length == starterCount && bench.length == benchCount;
  bool contains(String playerId) => all.any((p) => p.id == playerId);
  SquadPlayer? byId(String playerId) {
    for (final p in all) {
      if (p.id == playerId) return p;
    }
    return null;
  }

  bool isStarter(String playerId) => starters.any((p) => p.id == playerId);

  int startersIn(Line line) => starters.where((p) => p.line == line).length;
  int benchIn(Line line) => bench.where((p) => p.line == line).length;

  void _checkNew(SquadPlayer p) {
    if (lineOf(p.position) == null) {
      throw SquadException('unknown position ${p.position} for ${p.id}');
    }
    if (contains(p.id)) throw SquadException('duplicate player ${p.id}');
  }

  void addStarter(SquadPlayer p) {
    _checkNew(p);
    if (starters.length >= starterCount) {
      throw SquadException('starters already full ($starterCount)');
    }
    final max = starterLineLimits[p.line]![1];
    if (startersIn(p.line) >= max) {
      throw SquadException(
          'starter line ${p.line.name} already at max $max');
    }
    starters.add(p);
  }

  void addBench(SquadPlayer p) {
    _checkNew(p);
    if (bench.length >= benchCount) {
      throw SquadException('bench already full ($benchCount)');
    }
    final quota = benchLineQuota[p.line]!;
    if (benchIn(p.line) >= quota) {
      throw SquadException(
          'bench line ${p.line.name} already at quota $quota');
    }
    bench.add(p);
  }

  /// Removes a player from wherever he is; returns him (or null).
  SquadPlayer? remove(String playerId) {
    for (final list in [starters, bench]) {
      final i = list.indexWhere((p) => p.id == playerId);
      if (i >= 0) return list.removeAt(i);
    }
    return null;
  }

  /// Replaces [oldId] in place (same starter/bench slot) with [replacement].
  /// The replacement must keep the squad legal (line limits / bench quota).
  void replace(String oldId, SquadPlayer replacement) {
    final wasStarter = isStarter(oldId);
    final removed = remove(oldId);
    if (removed == null) throw SquadException('player $oldId not in squad');
    try {
      if (wasStarter) {
        addStarter(replacement);
      } else {
        addBench(replacement);
      }
    } on SquadException {
      // Roll back so a failed replacement never corrupts the squad.
      if (wasStarter) {
        starters.add(removed);
      } else {
        bench.add(removed);
      }
      rethrow;
    }
  }

  /// Swaps one starter with one bench player of the SAME line group
  /// (SwapBench card rule). Throws if the swap would break line limits —
  /// same-line swaps cannot, but the check keeps the invariant explicit.
  void swapStarterBench(String starterId, String benchId) {
    final si = starters.indexWhere((p) => p.id == starterId);
    final bi = bench.indexWhere((p) => p.id == benchId);
    if (si < 0) throw SquadException('$starterId is not a starter');
    if (bi < 0) throw SquadException('$benchId is not on the bench');
    if (starters[si].line != bench[bi].line) {
      throw SquadException(
          'swap must stay inside one line group (${starters[si].line.name} vs ${bench[bi].line.name})');
    }
    final tmp = starters[si];
    starters[si] = bench[bi];
    bench[bi] = tmp;
    final errors = validate();
    if (errors.isNotEmpty) {
      final back = starters[si];
      starters[si] = bench[bi];
      bench[bi] = back;
      throw SquadException('swap breaks squad rules: ${errors.join('; ')}');
    }
  }

  /// Every rule breach of the current (possibly partial) squad.
  /// With [requireComplete] a short squad is itself an error.
  List<String> validate({bool requireComplete = false}) {
    final errors = <String>[];
    final ids = all.map((p) => p.id).toList();
    if (ids.toSet().length != ids.length) errors.add('duplicate player ids');
    if (starters.length > starterCount) errors.add('too many starters');
    if (bench.length > benchCount) errors.add('too many bench players');
    for (final line in Line.values) {
      final limits = starterLineLimits[line]!;
      final n = startersIn(line);
      if (n > limits[1]) {
        errors.add('starters ${line.name}=$n above max ${limits[1]}');
      }
      if (isComplete && n < limits[0]) {
        errors.add('starters ${line.name}=$n below min ${limits[0]}');
      }
      final b = benchIn(line);
      if (b > benchLineQuota[line]!) {
        errors.add('bench ${line.name}=$b above quota ${benchLineQuota[line]}');
      }
      if (bench.length == benchCount && b != benchLineQuota[line]) {
        errors.add('bench ${line.name}=$b, quota is ${benchLineQuota[line]}');
      }
    }
    if (requireComplete && !isComplete) {
      errors.add(
          'squad incomplete: ${starters.length}/$starterCount starters, ${bench.length}/$benchCount bench');
    }
    return errors;
  }

  bool get isValid => validate(requireComplete: true).isEmpty;

  /// Sum of starter power (full weight).
  int get starterPower => starters.fold(0, (s, p) => s + p.power);

  /// Sum of bench power at half weight.
  double get benchPowerHalf =>
      bench.fold(0, (s, p) => s + p.power) / 2.0;

  /// Total squad strength: starters full + bench half.
  double get totalStrength => starterPower + benchPowerHalf;

  /// Average power of starters in [line] (0 when the line is empty).
  double lineAverage(Line line) {
    final ps = starters.where((p) => p.line == line).toList();
    if (ps.isEmpty) return 0;
    return ps.fold(0, (s, p) => s + p.power) / ps.length;
  }

  /// Line rating used by match simulation: starters at full weight plus the
  /// bench players of the same line at half weight, normalised by the total
  /// weight — so a strong bench lifts the line a little, never dominates it.
  double lineRating(Line line) {
    final st = starters.where((p) => p.line == line).toList();
    final be = bench.where((p) => p.line == line).toList();
    if (st.isEmpty && be.isEmpty) return 0;
    final weighted =
        st.fold(0, (s, p) => s + p.power) + 0.5 * be.fold(0, (s, p) => s + p.power);
    return weighted / (st.length + 0.5 * be.length);
  }
}

/// Picks the strongest legal squad from [pool] for the default 1-4-3-3
/// starter shape (the auction's XI shape) plus the fixed bench quota.
/// Throws [SquadException] when the pool cannot fill a line.
Squad autoPickSquad(List<SquadPlayer> pool) {
  final byLine = <Line, List<SquadPlayer>>{
    for (final l in Line.values)
      l: pool.where((p) => p.line == l).toList()
        ..sort((a, b) => b.power.compareTo(a.power)),
  };
  const shape = <Line, int>{
    Line.goalkeeper: 1,
    Line.defense: 4,
    Line.midfield: 3,
    Line.attack: 3,
  };
  final squad = Squad();
  for (final line in Line.values) {
    final need = shape[line]! + benchLineQuota[line]!;
    if (byLine[line]!.length < need) {
      throw SquadException(
          'pool has ${byLine[line]!.length} ${line.name} players, needs $need');
    }
    for (var i = 0; i < shape[line]!; i++) {
      squad.addStarter(byLine[line]![i]);
    }
    for (var i = 0; i < benchLineQuota[line]!; i++) {
      squad.addBench(byLine[line]![shape[line]! + i]);
    }
  }
  return squad;
}
