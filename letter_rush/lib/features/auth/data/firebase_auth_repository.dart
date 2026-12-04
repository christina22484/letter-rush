import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/security/secure_preferences.dart';
import '../../../core/utils/text_normalizer.dart';
import '../domain/auth_repository.dart';
import '../domain/auth_user.dart';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    required PreferencesRepository preferences,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ??
            FirebaseFirestore.instanceFor(
              app: Firebase.app(),
              databaseId:
                  'ai-studio-android-letterru-a94035bd-2309-4256-ba9c-5ec9a8b2ea6c',
            ),
        _preferences = preferences;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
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
    final user = _auth.currentUser;
    if (user != null) {
      final uid = user.uid;
      try {
        final activeRooms = await _firestore
            .collection('rooms')
            .where('memberUids', arrayContains: uid)
            .get();
        for (final roomDoc in activeRooms.docs) {
          await _removeMemberFromRoom(roomDoc.reference, uid);
        }
      } catch (_) {
        // Best-effort cleanup of active rooms before deleting user data.
      }

      try {
        await _firestore.collection('users').doc(uid).delete();
      } catch (_) {
        // Ignore if user profile document does not exist.
      }

      try {
        await user.delete();
      } on FirebaseAuthException catch (e) {
        if (e.code == 'requires-recent-login') {
          await _auth.signOut();
        } else {
          rethrow;
        }
      }
    }
    _cachedNickname = null;
    await _preferences.clearAll();
  }

  Future<void> _removeMemberFromRoom(
    DocumentReference<Map<String, dynamic>> roomRef,
    String uid,
  ) async {
    await _firestore.runTransaction((tx) async {
      final roomSnap = await tx.get(roomRef);
      if (!roomSnap.exists || roomSnap.data() == null) {
        return;
      }
      final room = roomSnap.data()!;
      final memberUids =
          (room['memberUids'] as List<dynamic>? ?? const <dynamic>[])
              .cast<String>();
      if (!memberUids.contains(uid)) {
        return;
      }

      final playerSnaps = await Future.wait(
        memberUids.map((m) => tx.get(roomRef.collection('players').doc(m))),
      );

      final remaining = playerSnaps
          .where(
            (snap) =>
                snap.exists &&
                snap.id != uid &&
                snap.data()?['connectionState'] != 'removed',
          )
          .toList(growable: false)
        ..sort((a, b) {
          final aMs =
              (a.data()?['joinedAt'] as Timestamp?)?.millisecondsSinceEpoch ??
                  0;
          final bMs =
              (b.data()?['joinedAt'] as Timestamp?)?.millisecondsSinceEpoch ??
                  0;
          return aMs.compareTo(bMs);
        });

      DocumentSnapshot<Map<String, dynamic>>? selfDoc;
      for (final snap in playerSnaps) {
        if (snap.id == uid) {
          selfDoc = snap;
          break;
        }
      }
      if (selfDoc != null &&
          selfDoc.exists &&
          selfDoc.data()?['connectionState'] != 'removed') {
        tx.update(selfDoc.reference, {
          'connectionState': 'removed',
          'isHost': false,
          'disconnectedAt': FieldValue.serverTimestamp(),
        });
      }

      final nextMembers = remaining.map((d) => d.id).toList(growable: false);
      final expiresTs = Timestamp.fromDate(
        DateTime.now().add(const Duration(hours: 2)),
      );
      final roomUpdates = <String, dynamic>{
        'memberUids': nextMembers,
        'playerCount': nextMembers.length,
        'lastActivityAt': FieldValue.serverTimestamp(),
        'expiresAt': expiresTs,
      };

      if (nextMembers.isEmpty) {
        roomUpdates['status'] = 'finished';
        roomUpdates['endReason'] = 'expired';
      } else {
        if (room['hostUid'] == uid) {
          final nextHost = remaining.first;
          roomUpdates['hostUid'] = nextHost.id;
          tx.update(nextHost.reference, {'isHost': true});
        }
        final status = room['status'] as String?;
        if (nextMembers.length < 2 &&
            const {'countdown', 'playing', 'locked', 'voting', 'results'}
                .contains(status)) {
          roomUpdates['status'] = 'finished';
          roomUpdates['endReason'] = 'insufficient_players';
        }
      }

      tx.update(roomRef, roomUpdates);
    });
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return FirebaseAuthRepository(
    preferences: ref.watch(preferencesRepositoryProvider),
  );
});
