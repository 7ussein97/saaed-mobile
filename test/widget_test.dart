// Basic smoke test: the app builds with its injected services.

import 'package:flutter_test/flutter_test.dart';
import 'package:saaed/core/services/services.dart';
import 'package:saaed/main.dart';
import 'package:saaed/shared/providers/providers.dart';

void main() {
  testWidgets('App builds without errors', (WidgetTester tester) async {
    final api = ApiService();
    final auth = AuthService(api: api);

    await tester.pumpWidget(SaaedApp(
      apiService: api,
      authService: auth,
      localeProvider: LocaleProvider(),
      themeProvider: ThemeProvider(),
    ));
    await tester.pump();

    // The splash or home renders without throwing.
    expect(find.byType(SaaedApp), findsOneWidget);
  });
}
