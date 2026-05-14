# Saaed - Vehicle Towing Service Platform

A professional MVP for a vehicle towing service platform built with Flutter. This app connects users who need towing services with nearby service providers (flatbed, tow truck, recovery vehicles).

![Flutter](https://img.shields.io/badge/Flutter-3.10+-blue.svg)
![Dart](https://img.shields.io/badge/Dart-3.0+-blue.svg)
![License](https://img.shields.io/badge/License-MIT-green.svg)

## Features

### For Users (Service Requesters)
- 📍 Auto-detect current location
- 🔍 Find nearby available tow truck providers
- 📱 Real-time tracking of provider en route
- 📞 Direct call to assigned provider
- ❌ Cancel request capability

### For Providers (Tow Truck Operators)
- 🔄 Toggle availability status (Online/Offline)
- 📬 Receive incoming service requests
- ✅ Accept or reject requests
- 🗺️ Navigate to user location
- 📊 View job statistics

### Technical Features
- 🗺️ OpenStreetMap integration (100% free, no API keys)
- 📍 Simulated real-time location tracking
- 🏗️ Clean, modular architecture
- 🔌 Ready for backend integration

## Screenshots

*Coming soon*

## Architecture

```
lib/
├── main.dart                    # App entry point
├── core/
│   ├── constants/              # App-wide constants
│   ├── theme/                  # Colors, typography, theme
│   └── services/               # Location services
├── data/
│   ├── models/                 # Data models
│   ├── repositories/           # Data access layer
│   └── mock/                   # Mock data for development
├── features/
│   ├── home/                   # Role selection screen
│   ├── requester/              # User requesting service
│   │   └── screens/
│   └── provider/               # Service provider screens
│       └── screens/
└── shared/
    ├── widgets/                # Reusable UI components
    └── providers/              # State management
```

## Getting Started

### Prerequisites
- Flutter SDK ^3.10.0
- Dart SDK ^3.0.0

### Installation

1. Clone the repository:
```bash
git clone https://github.com/yourusername/saaed.git
cd saaed
```

2. Install dependencies:
```bash
flutter pub get
```

3. Run the app:
```bash
flutter run
```

### Optional: Custom Fonts

To use the Outfit font (recommended for best appearance):

1. Download Outfit from [Google Fonts](https://fonts.google.com/specimen/Outfit)
2. Place the `.ttf` files in `assets/fonts/`
3. Uncomment the fonts section in `pubspec.yaml`

## Usage

### As a User Needing Help
1. Open the app and tap "I Need Help"
2. Your location is auto-detected
3. Tap "Request Towing"
4. Wait for a provider to accept
5. Track the provider on the map
6. Meet the provider when they arrive
7. Pay in cash

### As a Service Provider
1. Open the app and tap "I'm a Provider"
2. Toggle your availability to "Online"
3. Wait for incoming requests
4. Accept or reject requests
5. Navigate to the user
6. Mark arrival and complete the job

## Future Integration Points

The codebase is designed for easy integration with real backend services:

### Authentication
```dart
// In main.dart, before runApp():
await Firebase.initializeApp();
// Add FirebaseAuthProvider to MultiProvider
```

### Real-time Database
```dart
// Replace MockProviderRepository with:
class FirebaseProviderRepository implements IProviderRepository {
  // Implement using Firestore
}
```

### Live Location
```dart
// Replace MockLocationService with:
class RealLocationService implements ILocationService {
  // Use geolocator package
}
```

### Push Notifications
```dart
// In main.dart:
await FirebaseMessaging.instance.requestPermission();
// Handle incoming notifications
```

### Payments
```dart
// In request completion flow:
// Add Stripe/PayPal payment sheet
```

## Key Files

| File | Description |
|------|-------------|
| `lib/main.dart` | App entry point, providers setup |
| `lib/data/models/` | Core data structures |
| `lib/data/repositories/` | Data access abstraction |
| `lib/shared/providers/` | State management |
| `lib/shared/widgets/app_map.dart` | Map component |
| `lib/features/requester/` | User request flow |
| `lib/features/provider/` | Provider workflow |

## Dependencies

| Package | Purpose |
|---------|---------|
| `flutter_map` | OpenStreetMap display |
| `latlong2` | Geographic calculations |
| `provider` | State management |
| `uuid` | Unique ID generation |
| `intl` | Internationalization |

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Run tests: `flutter test`
5. Submit a pull request

## License

This project is licensed under the MIT License.

## Acknowledgments

- OpenStreetMap for free map tiles
- Flutter team for the amazing framework
- Google Fonts for the Outfit typeface
