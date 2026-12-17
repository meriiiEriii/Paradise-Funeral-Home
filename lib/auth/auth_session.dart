import 'package:flutter/foundation.dart';

import 'app_user.dart';

/// Abstraction over the authentication backend so screens and tests can work
/// with a fake implementation.
abstract class AuthSession extends ChangeNotifier {
  /// True until the first authentication state has been resolved.
  bool get isInitializing;

  /// The signed-in account.
  AppUser? get user;

  /// The actual signed-in account (the same as [user]).
  AppUser? get accountUser;

  /// Starts listening to authentication state changes.
  Future<void> initialize();

  Future<void> signIn({required String email, required String password});

  /// Creates a new account.
  ///
  /// Staff accounts are created in a pending state and cannot sign in until an
  /// administrator approves them. Admin accounts require [accessCode].
  Future<void> register({
    String name = '',
    required String email,
    required String password,
    AppRole role = AppRole.staff,
    String? accessCode,
  });

  Future<void> signOut();
}
