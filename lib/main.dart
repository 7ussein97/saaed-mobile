import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/l10n/app_localizations.dart';
import 'core/services/services.dart';
import 'core/theme/theme.dart';
import 'shared/providers/providers.dart';
import 'features/auth_gate.dart';

/// Saaed - Vehicle Towing Service Platform (Oman)
///
/// This is the main entry point of the application.
///
/// Architecture Overview:
/// ─────────────────────
/// ├── core/          - Constants, theme, l10n and services (REST + SignalR)
/// ├── data/          - Domain models mapped from the ASP.NET backend
/// ├── features/      - Feature modules (auth, home, requester, provider, chat)
/// └── shared/        - Shared widgets and state providers
///
/// Backend integration:
/// ────────────────────
/// - REST API (ApiService) with phone-OTP auth; the JWT is persisted in
///   flutter_secure_storage for auto-login (AuthService).
/// - SignalR hub (RealtimeService) pushes request lifecycle events and chat;
///   slow polling remains only as a fallback.
/// - Real GPS via geolocator: idle pushes and a live 5s stream on active jobs.
/// - Trip notifications are driven by the app itself (TripNotificationService),
///   not FCM: one pinned row in the shade, backed on Android by a `dataSync`
///   foreground service so it survives backgrounding.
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

  // Shared API client — used by AppState, AuthService and all feature states so
  // the JWT set after login is attached to every request from one place.
  final apiService = ApiService();
  final authService = AuthService(api: apiService);

  // Restore persisted preferences before the first frame (no theme/locale flash).
  final localeProvider = LocaleProvider();
  final themeProvider = ThemeProvider();
  await Future.wait([localeProvider.load(), themeProvider.load()]);

  // Live trip notification (app-driven, no FCM). The channel is labelled in
  // the restored locale; RequesterState / ProviderState drive it from there.
  final strings = AppLocalizations.forLanguage(
    localeProvider.locale.languageCode,
  );
  final tripNotifications = TripNotificationService();
  await tripNotifications.init(
    channelName: strings.notifChannelName,
    channelDescription: strings.notifChannelDesc,
  );

  runApp(SaaedApp(
    apiService: apiService,
    authService: authService,
    localeProvider: localeProvider,
    themeProvider: themeProvider,
    tripNotifications: tripNotifications,
  ));
}

/// Root widget of the application.
///
/// Sets up:
/// - Material light/dark themes (persisted ThemeMode)
/// - Localization (persisted locale)
/// - Global state providers
/// - Navigation
class SaaedApp extends StatelessWidget {
  final ApiService apiService;
  final AuthService authService;
  final LocaleProvider localeProvider;
  final ThemeProvider themeProvider;
  /// Falls back to [TripNotificationService.instance] so tests and tooling can
  /// build the app without wiring one up.
  final TripNotificationService? tripNotifications;

  const SaaedApp({
    super.key,
    required this.apiService,
    required this.authService,
    required this.localeProvider,
    required this.themeProvider,
    this.tripNotifications,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        // Locale provider for language switching
        ChangeNotifierProvider.value(value: localeProvider),
        // Theme provider (system / light / dark)
        ChangeNotifierProvider.value(value: themeProvider),
        // Authentication (JWT + auto-login)
        ChangeNotifierProvider.value(value: authService),
        // Pinned trip notification + Android foreground service
        Provider<TripNotificationService>.value(
          value: tripNotifications ?? TripNotificationService.instance,
        ),
        // Global app state (shares the same API client)
        ChangeNotifierProvider(
          create: (_) => AppState(apiService: apiService)..initialize(),
        ),
      ],
      child: Consumer2<LocaleProvider, ThemeProvider>(
        builder: (context, locale, theme, child) {
          return MaterialApp(
            title: 'Saaed',
            debugShowCheckedModeBanner: false,

            // Localization
            locale: locale.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],

            // Theme
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: theme.mode,

            // Status and navigation bars follow the resolved theme, so the
            // full-bleed map screens (which have no AppBar to set it) keep
            // legible system icons in both light and dark.
            builder: (context, child) => _SystemBars(child: child),

            // Auth gate decides splash → dashboard (if logged in) → home.
            home: const AuthGate(),
          );
        },
      ),
    );
  }
}

/// Keeps the Android status and navigation bars in step with the active theme.
///
/// Screens that have an [AppBar] get their overlay style from [AppBarTheme];
/// the map screens are full-bleed and have none, so this supplies the default
/// for them and re-applies it whenever the user switches light/dark.
class _SystemBars extends StatelessWidget {
  final Widget? child;

  const _SystemBars({this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final iconBrightness = isDark ? Brightness.light : Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: iconBrightness,
        statusBarBrightness: isDark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: theme.colorScheme.surface,
        systemNavigationBarIconBrightness: iconBrightness,
      ),
      child: child ?? const SizedBox.shrink(),
    );
  }
}
