import 'dart:async';
import 'dart:math';
import 'room_repository.dart';

class LocalRoomRepository implements RoomRepository {
  final Map<String, OnlineRoom> _rooms = {};
  final Map<String, StreamController<OnlineRoom?>> _controllers = {};
  final Random _rng = Random();

  @override
  Future<OnlineRoom> createRoom({
    required String hostName,
    required String modeId,
    required String poolId,
  }) async {
    final code = (100000 + _rng.nextInt(900000)).toString();
    final room = OnlineRoom(
      roomCode: code,
      hostName: hostName,
      modeId: modeId,
      poolId: poolId,
    );
    _rooms[code] = room;
    _controllers.putIfAbsent(code, () => StreamController<OnlineRoom?>.broadcast());
    _controllers[code]!.add(room);
    return room;
  }

  @override
  Future<OnlineRoom?> joinRoom({
    required String roomCode,
    required String guestName,
  }) async {
    final existing = _rooms[roomCode];
    if (existing == null) return null;
    final updated = OnlineRoom(
      roomCode: existing.roomCode,
      hostName: existing.hostName,
      guestName: guestName,
      modeId: existing.modeId,
      poolId: existing.poolId,
      isReady: true,
    );
    _rooms[roomCode] = updated;
    _controllers[roomCode]?.add(updated);
    return updated;
  }

  @override
  Stream<OnlineRoom?> watchRoom(String roomCode) {
    final ctrl = _controllers.putIfAbsent(
      roomCode,
      () => StreamController<OnlineRoom?>.broadcast(),
    );
    return ctrl.stream;
  }

  @override
  Future<void> leaveRoom(String roomCode) async {
    _rooms.remove(roomCode);
    _controllers[roomCode]?.add(null);
  }
}
