import 'dart:convert';
import 'dart:typed_data';

enum ProfileCharacter {
  minh('Minh'),
  an('An'),
  linh('Linh'),
  robot('Robot');

  const ProfileCharacter(this.label);
  final String label;
}

sealed class ProfilePortrait {
  const ProfilePortrait();

  factory ProfilePortrait.fromJson(Object? json) => switch (json) {
    {'kind': 'default'} => const DefaultPortrait(),
    {'kind': 'character', 'id': final String id} => CharacterPortrait(
      ProfileCharacter.values.byName(id),
    ),
    {'kind': 'photo', 'jpeg': final String jpeg} => PhotoPortrait(
      base64Decode(jpeg),
    ),
    _ => throw const FormatException('Invalid profile avatar'),
  };

  Map<String, String> toJson() => switch (this) {
    DefaultPortrait() => {'kind': 'default'},
    CharacterPortrait(:final character) => {
      'kind': 'character',
      'id': character.name,
    },
    PhotoPortrait(:final jpeg) => {'kind': 'photo', 'jpeg': base64Encode(jpeg)},
  };
}

final class DefaultPortrait extends ProfilePortrait {
  const DefaultPortrait();
}

final class CharacterPortrait extends ProfilePortrait {
  const CharacterPortrait(this.character);
  final ProfileCharacter character;
}

final class PhotoPortrait extends ProfilePortrait {
  const PhotoPortrait(this.jpeg);
  final Uint8List jpeg;
}

final class ProfileDetails {
  const ProfileDetails({
    required this.displayName,
    required this.avatar,
    required this.joinedAt,
    required this.weeklyGoal,
    required this.weekStart,
    required this.nextWeekAt,
    required this.roundsByDay,
    required this.practiceSeconds,
    required this.weeklyPracticeSeconds,
    required this.shareEnabled,
  });

  factory ProfileDetails.fromJson(Map<String, dynamic> json) {
    if (json
        case {
          'displayName': final String displayName,
          'avatar': final Object avatar,
          'joinedAt': final String joinedAt,
          'weeklyGoal': final int? goal,
          'weekStart': final String weekStart,
          'nextWeekAt': final String nextWeekAt,
          'roundsByDay': final List<Object?> days,
          'practiceSeconds': final int practiceSeconds,
          'weeklyPracticeSeconds': final int weeklyPracticeSeconds,
          'shareEnabled': final bool shareEnabled,
        }
        when (goal == null || (goal >= 1 && goal <= 99)) &&
            days.length == 7 &&
            days.every((day) => day is int && day >= 0) &&
            weeklyPracticeSeconds >= 0 &&
            practiceSeconds >= weeklyPracticeSeconds) {
      return ProfileDetails(
        displayName: displayName,
        avatar: ProfilePortrait.fromJson(avatar),
        joinedAt: DateTime.parse(joinedAt).toUtc(),
        weeklyGoal: goal,
        weekStart: DateTime.parse(weekStart).toUtc(),
        nextWeekAt: DateTime.parse(nextWeekAt).toUtc(),
        roundsByDay: List.unmodifiable(days.cast<int>()),
        practiceSeconds: practiceSeconds,
        weeklyPracticeSeconds: weeklyPracticeSeconds,
        shareEnabled: shareEnabled,
      );
    }
    throw const FormatException('Invalid profile details');
  }

  final String displayName;
  final ProfilePortrait avatar;
  final DateTime joinedAt;
  final int? weeklyGoal;
  final DateTime weekStart;
  final DateTime nextWeekAt;
  final List<int> roundsByDay;
  final int practiceSeconds;
  final int weeklyPracticeSeconds;
  final bool shareEnabled;

  int get weeklyRounds => roundsByDay.fold(0, (sum, count) => sum + count);
}

final class ProfileChanges {
  const ProfileChanges({
    this.displayName,
    this.avatar,
    this.weeklyGoal,
    this.shareEnabled,
  });

  final String? displayName;
  final ProfilePortrait? avatar;
  final int? weeklyGoal;
  final bool? shareEnabled;

  Map<String, Object> toJson() => {
    'displayName': ?displayName,
    'avatar': ?avatar?.toJson(),
    'weeklyGoal': ?weeklyGoal,
    'shareEnabled': ?shareEnabled,
  };
}

abstract interface class ProfileApi {
  Future<ProfileDetails> profileDetails(String token);
  Future<ProfileDetails> updateProfile(String token, ProfileChanges update);
}
