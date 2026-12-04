import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/security/secure_preferences.dart';
import '../../../core/utils/text_normalizer.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_user.dart';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    FirebaseAuth? auth,
    FirebaseFunctions? functions,
    required PreferencesRepository preferences,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _functions = functions ?? FirebaseFunctions.instanceFor(region: 'europe-west1'),
        _preferences = preferences;

  final FirebaseAuth _auth;
  final FirebaseFunctions _functions;
  final PreferencesRepository _preferences;
  String? _cachedNickname;

  @override
  AuthUser? get currentUser {
    final user = _auth.currentUser;
    if (user == null) {
      return null;
    }
    return AuthUser(
      uid: user.uid,
      nickname: _cachedNickname ?? user.displayName,
    );
  }

  @override
  Stream<AuthUser?> watchAuthUser() async* {
    _cachedNickname ??= await _preferences.loadCachedNickname();
    await for (final user in _auth.authStateChanges()) {
      if (user == null) {
        yield null;
      } else {
        yield AuthUser(
          uid: user.uid,
          nickname: _cachedNickname ?? user.displayName,
        );
      }
    }
  }

  @override
  Future<AuthUser> signInWithNickname(String nickname) async {
    final cleanNickname = TextNormalizer.sanitize(nickname);
    User? user = _auth.currentUser;
    if (user == null) {
      final cred = await _auth.signInAnonymously();
      user = cred.user;
    }
    if (user == null) {
      throw StateError('Anonymous sign-in returned null user');
    }

    await user.updateDisplayName(cleanNickname);
    await _preferences.saveCachedNickname(cleanNickname);
    _cachedNickname = cleanNickname;

    return AuthUser(uid: user.uid, nickname: cleanNickname);
  }

  @override
  Future<void> updateNickname(String nickname) async {
    final cleanNickname = TextNormalizer.sanitize(nickname);
    final user = _auth.currentUser;
    if (user != null) {
      await user.updateDisplayName(cleanNickname);
    }
    await _preferences.saveCachedNickname(cleanNickname);
    _cachedNickname = cleanNickname;
  }

  @override
  Future<void> deleteAccountAndData() async {
    if (_auth.currentUser != null) {
      final callable = _functions.httpsCallable('deleteAccount');
      await callable.call<Map<String, dynamic>>(<String, dynamic>{});
      await _auth.signOut();
    }
    _cachedNickname = null;
    await _preferences.clearAll();
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return FirebaseAuthRepository(
    preferences: ref.watch(preferencesRepositoryProvider),
  );
});
