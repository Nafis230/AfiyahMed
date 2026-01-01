import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../home/home_screen.dart';
import 'login_screen.dart';
import 'reset_password_screen.dart';

// Using the provided logo asset (placed in `assets/images/logo.png`) so the
// splash uses the exact artwork you supplied. Keep this as the single source
// of truth for the logo on the splash screen.

class AuthSplashScreen extends StatefulWidget {
  const AuthSplashScreen({super.key});

  @override
  State<AuthSplashScreen> createState() => _AuthSplashScreenState();
}

class _AuthSplashScreenState extends State<AuthSplashScreen> {
  late final StreamSubscription<AuthState> _authSubscription;
  
  @override
  void initState() {
    super.initState();
    _setupAuthListener();
    _checkInitialAuth();
  }

  void _setupAuthListener() {
    _authSubscription = Supabase.instance.client.auth.onAuthStateChange.listen(
      (data) {
        final event = data.event;
        final session = data.session;
        
        print('[AUTH] Auth state changed: event=$event, hasSession=${session != null}');
        
        if (event == AuthChangeEvent.signedIn && session != null) {
          _navigateToHome();
        }
        
        // When user clicks password reset link in email, Supabase sends passwordRecovery event
        if (event == AuthChangeEvent.passwordRecovery) {
          print('[AUTH] Password recovery event detected');
          _navigateToResetPassword();
        }
      },
    );
  }

  Future<void> _checkInitialAuth() async {
    await Future.delayed(const Duration(seconds: 2));
    
    final session = Supabase.instance.client.auth.currentSession;
    
    if (mounted) {
      if (session != null) {
        _navigateToHome();
      } else {
        _navigateToLogin();
      }
    }
  }

  void _navigateToHome() {
    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const SimpleHomeScreen()),
      );
    }
  }

  void _navigateToLogin() {
    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const SimpleLoginScreen()),
      );
    }
  }

  void _navigateToResetPassword() {
    if (mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const ResetPasswordScreen()),
      );
    }
  }

  @override
  void dispose() {
    _authSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // Match the pale-cyan background sampled from the logo attachment
      backgroundColor: const Color(0xFFE9FBFB),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Image.asset(
              'assets/images/logo.png',
              width: 120,
              height: 120,
              fit: BoxFit.contain,
            ),
            const SizedBox(height: 8),
            const Text(
              'AfiyahMed',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Color(0xFF2C98A5),
              ),
            ),
            const SizedBox(height: 40),
            const CircularProgressIndicator(color: Color(0xFF2C98A5)),
          ],
        ),
      ),
    );
  }
}
