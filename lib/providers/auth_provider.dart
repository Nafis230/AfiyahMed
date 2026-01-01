import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../services/supabase_service.dart';
import '../models/user_profile.dart';

/// Supabase Service Provider
final supabaseServiceProvider = Provider((ref) => SupabaseService());

/// Listen to authentication changes
final authStateProvider = StreamProvider<User?>((ref) {
  return SupabaseConfig.client.auth.onAuthStateChange
      .map((event) => event.session?.user);
});

/// Load user's profile (used for diagnosis, settings, etc.)
final userProfileProvider = FutureProvider<UserProfile?>((ref) async {
  final user = await ref.watch(authStateProvider.future);
  if (user == null) return null;

  final service = ref.watch(supabaseServiceProvider);
  return await service.getUserProfile(user.id);
});

/// Authentication Controller
class AuthController extends StateNotifier<AsyncValue<void>> {
  final SupabaseClient _supabase = SupabaseConfig.client;
  final SupabaseService _supabaseService;

  AuthController(this._supabaseService) : super(const AsyncValue.data(null));

  /// ✅ SIGN UP + create user profile row
  Future<String?> signUp({
    required String email,
    required String password,
    required String fullName,
    required String gender,
    required DateTime dateOfBirth,
  }) async {
    state = const AsyncValue.loading();

    try {
      final res = await _supabase.auth.signUp(
        email: email,
        password: password,
      );

      if (res.user == null) {
        state = const AsyncValue.data(null);
        return "Signup failed";
      }

      // ✅ Create profile in user_profiles table
      await _supabase.from('user_profiles').insert({
        'id': res.user!.id,
        'full_name': fullName,
        'gender': gender,
        'date_of_birth': dateOfBirth.toIso8601String(),
        'share_health_data': false,
      });

      state = const AsyncValue.data(null);
      return null; // success
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
      return e.toString();
    }
  }

  /// ✅ SIGN IN
  Future<String?> signIn({
    required String email,
    required String password,
  }) async {
    state = const AsyncValue.loading();

    try {
      final res = await _supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );

      if (res.user == null) {
        state = const AsyncValue.data(null);
        return "Invalid email or password";
      }

      state = const AsyncValue.data(null);
      return null; // success
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
      return e.toString();
    }
  }

  /// ✅ SIGN OUT
  Future<void> signOut() async {
    try {
      await _supabase.auth.signOut();
      state = const AsyncValue.data(null);
    } catch (e, stack) {
      state = AsyncValue.error(e, stack);
    }
  }

  /// ✅ RESET PASSWORD
  Future<String?> resetPassword(String email) async {
    try {
      await _supabase.auth.resetPasswordForEmail(email);
      return null;
    } catch (e) {
      return e.toString();
    }
  }
}

/// Provider for AuthController
final authControllerProvider =
    StateNotifierProvider<AuthController, AsyncValue<void>>((ref) {
  final service = ref.watch(supabaseServiceProvider);
  return AuthController(service);
});
