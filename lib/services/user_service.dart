import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class UserService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Creates or updates a user document in Firestore based on the Gmail login.
  /// Handles "active" / "reactivated" status and 20-day inactivity logic.
  Future<void> syncUserProfile(User user, {String language = 'en'}) async {
    final userDoc = _firestore.collection('active_users').doc(user.uid);
    final snapshot = await userDoc.get();

    final now = FieldValue.serverTimestamp();
    
    if (!snapshot.exists) {
      // New User
      await userDoc.set({
        'uid': user.uid,
        'name': user.displayName ?? 'Food Guard User',
        'email': user.email,
        'language': language,
        'status': 'active',
        'createdAt': now,
        'lastActiveAt': now,
        'deactivatedAt': null,
        'install': {
          'platform': 'android/ios', // Simplified for now
          'appVersion': '1.0.0',
          'lastSeen': now,
        },
        'analytics': {
          'totalScans': 0,
          'lastScanAt': null,
        }
      });
    } else {
      // Existing User
      final data = snapshot.data() as Map<String, dynamic>;
      final currentStatus = data['status'];

      Map<String, dynamic> updates = {
        'lastActiveAt': now,
        'install.lastSeen': now,
      };

      // Handle Reactivation if they were deactivated
      if (currentStatus != 'active') {
        updates['status'] = 'reactivated';
        updates['deactivatedAt'] = null;
      }

      await userDoc.update(updates);
    }
  }

  /// Updates the last active timestamp. Should be called on app resume or key actions.
  Future<void> updateActivity(String uid) async {
    await _firestore.collection('active_users').doc(uid).update({
      'lastActiveAt': FieldValue.serverTimestamp(),
      'install.lastSeen': FieldValue.serverTimestamp(),
    });
  }

  /// Increments the total scan count and updates the last scan timestamp.
  Future<void> incrementScanCount(String uid) async {
    await _firestore.collection('active_users').doc(uid).update({
      'analytics.totalScans': FieldValue.increment(1),
      'analytics.lastScanAt': FieldValue.serverTimestamp(),
      'lastActiveAt': FieldValue.serverTimestamp(),
    });
  }
}
