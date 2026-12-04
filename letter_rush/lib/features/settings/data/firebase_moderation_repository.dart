import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/text_normalizer.dart';
import '../domain/moderation_repository.dart';

class FirebaseModerationRepository implements ModerationRepository {
  FirebaseModerationRepository({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  })  : _firestore = firestore ??
            FirebaseFirestore.instanceFor(
              app: Firebase.app(),
              databaseId:
                  'ai-studio-android-letterru-a94035bd-2309-4256-ba9c-5ec9a8b2ea6c',
            ),
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  @override
  Future<void> reportPlayer({
    required String reportedUid,
    required String roomId,
    required int roundNumber,
    required String reason,
    required String contentExcerpt,
  }) async {
    final reporterUid = _auth.currentUser?.uid;
    if (reporterUid == null) {
      throw StateError('Authentication required to submit a report');
    }

    final safeReason = TextNormalizer.sanitize(reason);
    final safeExcerpt = TextNormalizer.sanitize(contentExcerpt);
    final clippedReason =
        safeReason.length > 300 ? safeReason.substring(0, 300) : safeReason;
    final clippedExcerpt =
        safeExcerpt.length > 200 ? safeExcerpt.substring(0, 200) : safeExcerpt;

    await _firestore.collection('reports').add({
      'reporterUid': reporterUid,
      'reportedUid': reportedUid,
      'roomId': roomId,
      'roundNumber': roundNumber,
      'reason': clippedReason,
      'contentExcerpt': clippedExcerpt,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }
}

final moderationRepositoryProvider = Provider<ModerationRepository>((ref) {
  return FirebaseModerationRepository();
});
