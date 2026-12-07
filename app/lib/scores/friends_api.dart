enum FriendStatus { incoming, outgoing, accepted }

final class FriendConnection {
  const FriendConnection({
    required this.userId,
    required this.username,
    required this.displayName,
    required this.status,
  });

  factory FriendConnection.fromJson(Map<String, dynamic> json) {
    final status = switch (json['status']) {
      'incoming' => FriendStatus.incoming,
      'outgoing' => FriendStatus.outgoing,
      'accepted' => FriendStatus.accepted,
      _ => throw const FormatException('Invalid friendship status'),
    };
    return switch (json) {
      {
        'userId': final String userId,
        'username': final String username,
        'displayName': final String displayName,
      } =>
        FriendConnection(
          userId: userId,
          username: username,
          displayName: displayName,
          status: status,
        ),
      _ => throw const FormatException('Invalid friend'),
    };
  }

  final String userId;
  final String username;
  final String displayName;
  final FriendStatus status;
}

abstract interface class FriendsApi {
  Future<List<FriendConnection>> friends(String token);
  Future<void> inviteFriend(String token, String username);
  Future<void> acceptFriend(String token, String userId);
  Future<void> removeFriend(String token, String userId, FriendStatus status);
}
