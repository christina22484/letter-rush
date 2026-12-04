import 'package:equatable/equatable.dart';

/// Authenticated anonymous player profile (no email or phone required).
class AuthUser extends Equatable {
  const AuthUser({
    required this.uid,
    required this.nickname,
  });

  final String uid;
  final String? nickname;

  bool get hasNickname => nickname != null && nickname!.trim().length >= 2;

  AuthUser copyWith({String? uid, String? nickname}) {
    return AuthUser(
      uid: uid ?? this.uid,
      nickname: nickname ?? this.nickname,
    );
  }

  @override
  List<Object?> get props => [uid, nickname];
}
