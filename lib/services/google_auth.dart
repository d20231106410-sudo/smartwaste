import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

class GoogleAuthService {
  GoogleAuthService._();
  static final GoogleAuthService instance = GoogleAuthService._();

  static const String serverClientId =
      '333521048899-atko5gidtuksa4naqhod7pcthjctug9k.apps.googleusercontent.com';

  bool _initialized = false;
  GoogleSignInAccount? account;
  String? lastError;

  Future<void> init() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize(serverClientId: serverClientId);
    _initialized = true;
  }

  Future<GoogleSignInAccount> currentAccount() async {
    await init();
    account ??= await GoogleSignIn.instance.attemptLightweightAuthentication();
    account ??= await GoogleSignIn.instance.authenticate();
    return account!;
  }

  Future<User?> signIn() async {
    lastError = null;
    await init();

    final GoogleSignInAccount googleUser;
    try {
      googleUser = await GoogleSignIn.instance.authenticate();
    } on GoogleSignInException catch (e) {
      // Android juga pulangkan "canceled" bila setup (SHA-1) salah,
      // jadi simpan sebab sebenar untuk dipaparkan.
      lastError = '${e.code.name}: ${e.description ?? 'no details'}';
      debugPrint('Google sign-in: $lastError');
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
    account = googleUser;

    final idToken = googleUser.authentication.idToken;
    if (idToken == null) {
      throw Exception('Unable to get Google ID token.');
    }

    final credential = GoogleAuthProvider.credential(idToken: idToken);
    final result = await FirebaseAuth.instance.signInWithCredential(credential);
    final user = result.user;
    if (user == null) throw Exception('Unable to sign in.');

    await _ensureUserDoc(user);
    return user;
  }

  Future<void> _ensureUserDoc(User user) async {
    final ref = FirebaseFirestore.instance.collection('users').doc(user.uid);
    try {
      final snap = await ref.get();
      if (snap.exists) return;
      await ref.set({
        'uid': user.uid,
        'name': user.displayName ?? user.email?.split('@').first ?? 'User',
        'email': user.email,
        'photoUrl': user.photoURL,
        'provider': 'google',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Create user doc failed: $e');
    }
  }

  Future<void> signOut() async {
    try {
      await init();
      await GoogleSignIn.instance.signOut();
    } catch (e) {
      debugPrint('Google sign out failed: $e');
    }
    account = null;
    await FirebaseAuth.instance.signOut();
  }
}