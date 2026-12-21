import 'package:firebase_auth/firebase_auth.dart';

/// This service handles all Firebase Authentication operations
/// Think of it as your authentication "helper" that talks to Firebase
class AuthService {
  // Get the Firebase Auth instance (singleton pattern - only one instance exists)
  final FirebaseAuth _auth = FirebaseAuth.instance;

  // Get the current user
  // Returns null if no one is logged in
  User? get currentUser => _auth.currentUser;

  // Stream of authentication state changes
  // This is like a "live feed" that notifies you whenever the user logs in or out
  // Your app can "listen" to this stream and react automatically
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  /// Sign up with email and password
  /// Returns the User if successful, or throws an exception if something goes wrong
  Future<User?> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    try {
      // Create the user account in Firebase
      final UserCredential userCredential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      // If a display name was provided, update the user's profile
      if (displayName != null && userCredential.user != null) {
        await userCredential.user!.updateDisplayName(displayName);
        await userCredential.user!.reload(); // Refresh to get updated info
        return _auth.currentUser; // Return the updated user
      }

      return userCredential.user;
    } on FirebaseAuthException catch (e) {
      // Handle specific Firebase errors with user-friendly messages
      throw _handleAuthException(e);
    } catch (e) {
      // Handle any other unexpected errors
      throw 'A apărut o eroare neașteptată. Încearcă din nou.';
    }
  }

  /// Sign in with email and password
  /// Returns the User if successful, or throws an exception if credentials are wrong
  Future<User?> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final UserCredential userCredential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      return userCredential.user;
    } on FirebaseAuthException catch (e) {
      throw _handleAuthException(e);
    } catch (e) {
      throw 'A apărut o eroare neașteptată. Încearcă din nou.';
    }
  }

  /// Sign out the current user
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } catch (e) {
      throw 'Deconectarea nu a reușit. Încearcă din nou.';
    }
  }

  /// Send password reset email
  /// The user will receive an email with a link to reset their password
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      throw _handleAuthException(e);
    } catch (e) {
      throw 'E-mailul de resetare nu a putut fi trimis. Încearcă din nou.';
    }
  }

  /// Send email verification to the current user
  /// Users should verify their email after signing up
  Future<void> sendEmailVerification() async {
    try {
      final user = _auth.currentUser;
      if (user != null && !user.emailVerified) {
        await user.sendEmailVerification();
      }
    } catch (e) {
      throw 'E-mailul de verificare nu a putut fi trimis. Încearcă din nou.';
    }
  }

  /// Reload current user data
  /// Useful after updating profile information
  Future<void> reloadUser() async {
    try {
      await _auth.currentUser?.reload();
    } catch (e) {
      // Silently fail - not critical
    }
  }

  /// Check if the current user's email is verified
  bool get isEmailVerified => _auth.currentUser?.emailVerified ?? false;

  /// Delete the current user account
  /// WARNING: This is permanent and cannot be undone!
  Future<void> deleteAccount() async {
    try {
      await _auth.currentUser?.delete();
    } on FirebaseAuthException catch (e) {
      throw _handleAuthException(e);
    } catch (e) {
      throw 'Contul nu a putut fi șters. Încearcă din nou.';
    }
  }

  /// Update user password
  /// The user must have signed in recently for this to work
  Future<void> updatePassword(String newPassword) async {
    try {
      await _auth.currentUser?.updatePassword(newPassword);
    } on FirebaseAuthException catch (e) {
      throw _handleAuthException(e);
    } catch (e) {
      throw 'Parola nu a putut fi schimbată. Încearcă din nou.';
    }
  }

  /// Re-authenticate user (needed for sensitive operations like deleting account)
  /// This is like asking the user to confirm their password before doing something important
  Future<void> reauthenticateWithPassword(String password) async {
    try {
      final user = _auth.currentUser;
      if (user == null || user.email == null) {
        throw 'Niciun utilizator nu este autentificat.';
      }

      // Create credential with current email and provided password
      final credential = EmailAuthProvider.credential(
        email: user.email!,
        password: password,
      );

      // Re-authenticate
      await user.reauthenticateWithCredential(credential);
    } on FirebaseAuthException catch (e) {
      throw _handleAuthException(e);
    } catch (e) {
      throw 'Reautentificarea nu a reușit. Încearcă din nou.';
    }
  }

  /// Convert Firebase Auth exceptions to user-friendly error messages
  /// This makes error messages easier to understand for users
  String _handleAuthException(FirebaseAuthException e) {
    switch (e.code) {
      case 'weak-password':
        return 'Parola este prea slabă. Folosește cel puțin 6 caractere.';
      case 'email-already-in-use':
        return 'Există deja un cont cu acest e-mail.';
      case 'invalid-email':
        return 'Adresa de e-mail nu este validă.';
      case 'user-not-found':
        return 'Nu există niciun cont cu acest e-mail.';
      case 'wrong-password':
        return 'Parolă greșită. Încearcă din nou.';
      case 'invalid-credential':
        return 'E-mail sau parolă greșită.';
      case 'network-request-failed':
        return 'Nu există conexiune la internet.';
      case 'user-disabled':
        return 'Acest cont a fost dezactivat.';
      case 'too-many-requests':
        return 'Prea multe încercări nereușite. Încearcă mai târziu.';
      case 'operation-not-allowed':
        return 'Conturile cu e-mail și parolă nu sunt activate.';
      case 'requires-recent-login':
        return 'Deconectează-te și autentifică-te din nou pentru această acțiune.';
      default:
        return 'A apărut o eroare (${e.code}). Încearcă din nou.';
    }
  }
}