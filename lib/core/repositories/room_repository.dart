class OnlineRoom {
  final String roomCode;
  final String hostName;
  final String? guestName;
  final String modeId;
  final String poolId;
  final bool isReady;

  const OnlineRoom({
    required this.roomCode,
    required this.hostName,
    this.guestName,
    required this.modeId,
    required this.poolId,
    this.isReady = false,
  });
}

/// DIP interface for online multiplayer rooms.
/// Swap LocalRoomRepository with FirestoreRoomRepository at startup when Firebase is linked.
abstract class RoomRepository {
  Future<OnlineRoom> createRoom({
    required String hostName,
    required String modeId,
    required String poolId,
  });

  Future<OnlineRoom?> joinRoom({
    required String roomCode,
    required String guestName,
  });

  Stream<OnlineRoom?> watchRoom(String roomCode);
  Future<void> leaveRoom(String roomCode);
}
