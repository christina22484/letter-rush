import 'auth_user.dart';

/// Repository abstraction for anonymous authentication and account deletion.
abstract class AuthRepository {
  Stream<AuthUser?> watchAuthUser();
  AuthUser? get currentUser;

  Future<AuthUser> signInWithNickname(String nickname);
  Future<void> updateNickname(String nickname);
  Future<void> deleteAccountAndData();
}
