import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

class Accounts {
  static const project = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const _sender = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const _google = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  static FirebaseAuth? _auth;
  static Future<void>? _googleInit;
  static User? get user => _auth?.currentUser;
  static bool get ready => _auth != null;
  static Stream<User?>? get sessions => _auth?.authStateChanges();

  static Future<void> initialize() async {
    if ([project, _apiKey, _appId, _sender].any((s) => s.isEmpty)) return;
    try {
      await Firebase.initializeApp(
          options: const FirebaseOptions(
        apiKey: _apiKey,
        projectId: project,
        appId: _appId,
        messagingSenderId: _sender,
        authDomain: '$project.firebaseapp.com',
      ));
      _auth = FirebaseAuth.instance;
      await _auth!
          .authStateChanges()
          .first
          .timeout(const Duration(seconds: 10));
    } on Exception {
      _auth = null;
    }
  }

  static Future<void> google() async {
    if (kIsWeb) {
      await _auth!.signInWithPopup(GoogleAuthProvider());
      return;
    }
    if (_google.isEmpty) throw FirebaseAuthException(code: 'google-config');
    final google = GoogleSignIn.instance;
    await (_googleInit ??= google.initialize(serverClientId: _google));
    final account = await google.authenticate();
    final token = account.authentication.idToken;
    if (token == null) throw FirebaseAuthException(code: 'google-config');
    await _auth!
        .signInWithCredential(GoogleAuthProvider.credential(idToken: token));
  }

  static Future<void> email(String address, String password,
      {required bool register}) async {
    if (register) {
      final result = await _auth!.createUserWithEmailAndPassword(
          email: address.trim(), password: password);
      await result.user!.sendEmailVerification();
    } else {
      await _auth!.signInWithEmailAndPassword(
          email: address.trim(), password: password);
    }
  }

  static Future<void> reset(String address) =>
      _auth!.sendPasswordResetEmail(email: address.trim());

  static Future<void> logout() async {
    await _auth!.signOut();
    if (_googleInit != null) {
      try {
        await GoogleSignIn.instance.signOut();
      } on Exception {/* Firebase is signed out. */}
    }
  }
}
