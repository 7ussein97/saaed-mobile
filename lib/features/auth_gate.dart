import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/services/services.dart';
import '../core/theme/app_colors.dart';
import 'auth/login_screen.dart';
import 'home/home_screen.dart';
import 'provider/screens/provider_home_screen.dart';
import 'requester/screens/requester_home_screen.dart';

/// First screen after launch. Identity is the phone number:
/// - validating the stored token → splash
/// - no/expired token → login (phone + OTP)
/// - logged in without a provider profile → straight into the customer flow
/// - logged in with one → last-used role's home, else the role chooser
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  /// Home subtree for the current login session. Computed once when the user
  /// is logged in and only invalidated on logout/restore, so mid-session role
  /// changes (setRole) don't swap the root under explicit Navigator pushes.
  Widget? _home;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AuthService>().restore();
    });
  }

  Widget _buildHome(AuthService auth) {
    // No provider profile → a customer. Never ask them to pick a role; the
    // provider side stays reachable from the quiet menu inside the flow.
    if (!auth.hasProviderProfile) {
      return const RequesterHomeScreen();
    }
    // Has a provider profile → go straight to the last-used role.
    if (auth.lastRole == AppRole.provider) {
      return ProviderHomeScreen(providerId: auth.providerId);
    }
    if (auth.lastRole == AppRole.requester) {
      return const RequesterHomeScreen();
    }
    // Both roles available and none remembered → choose.
    return const HomeScreen();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthService>(
      builder: (context, auth, _) {
        if (auth.isRestoring) {
          _home = null;
          return const _SplashScreen();
        }
        if (!auth.isLoggedIn) {
          _home = null;
          return const LoginScreen();
        }
        _home ??= _buildHome(auth);
        return _home!;
      },
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.primary,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.local_shipping, size: 72, color: Colors.white),
            SizedBox(height: 24),
            CircularProgressIndicator(color: Colors.white),
          ],
        ),
      ),
    );
  }
}
