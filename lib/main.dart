import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/l10n/app_localizations.dart';
import 'core/theme/theme.dart';
import 'shared/providers/providers.dart';
import 'shared/providers/locale_provider.dart';
import 'features/home/home_screen.dart';

/// Saaed - Vehicle Towing Service Platform
/// 
/// This is the main entry point of the application.
/// 
/// Architecture Overview:
/// ─────────────────────
/// ├── core/          - App-wide constants, theme, and services
/// ├── data/          - Models, repositories, and mock data
/// ├── features/      - Feature modules (home, requester, provider)
/// └── shared/        - Shared widgets and state providers
/// 
/// Future Integration Points:
/// ─────────────────────────
/// 1. Authentication: Add Firebase Auth or similar in main() initialization
/// 2. Real-time DB: Replace MockXxxRepository with FirebaseXxxRepository
/// 3. Location: Replace MockLocationService with real Geolocator
/// 4. Payments: Add Stripe/PayPal integration in request completion flow
/// 5. Push Notifications: Add FCM in AppState initialization
/// 
/// The app uses Provider for state management, which can be easily
/// upgraded to Riverpod or Bloc if needed for more complex state.
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Set preferred orientations
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Set system UI overlay style
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppColors.surface,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  // TODO: Initialize Firebase here when integrating
  // await Firebase.initializeApp();

  // TODO: Initialize push notifications
  // await FirebaseMessaging.instance.requestPermission();

  runApp(const SaaedApp());
}

/// Root widget of the application.
/// 
/// Sets up:
/// - Material theme
/// - Global state providers
/// - Navigation
class SaaedApp extends StatelessWidget {
  const SaaedApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        // Locale provider for language switching
        ChangeNotifierProvider(
          create: (_) => LocaleProvider(),
        ),
        // Global app state
        // TODO: Add AuthProvider when implementing authentication
        ChangeNotifierProvider(
          create: (_) => AppState()..initialize(),
        ),
      ],
      child: Consumer<LocaleProvider>(
        builder: (context, localeProvider, child) {
          return MaterialApp(
            title: 'Saaed',
            debugShowCheckedModeBanner: false,
            
            // Localization
            locale: localeProvider.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            
            // Theme
            theme: AppTheme.lightTheme,
            
            // Home screen with role selection
            home: const HomeScreen(),

            // TODO: Add named routes for deep linking
            // routes: {
            //   '/home': (context) => const HomeScreen(),
            //   '/requester': (context) => const RequesterHomeScreen(),
            //   '/provider': (context) => const ProviderHomeScreen(),
            // },

            // TODO: Add onGenerateRoute for parameterized routes
            // onGenerateRoute: (settings) => ...
          );
        },
      ),
    );
  }
}
