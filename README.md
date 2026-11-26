# Saaed — Vehicle Towing & Roadside Assistance (Flutter App)

Saaed connects customers who need roadside help (towing, flat tire, fuel delivery, jump start) with nearby service providers in Oman. One app serves both roles — customers and tow-truck operators — backed by the ASP.NET Core API in `../ServiceProvider`.

![Flutter](https://img.shields.io/badge/Flutter-3.10+-blue.svg)
![Dart](https://img.shields.io/badge/Dart-3.10+-blue.svg)

## Features

### For Customers (Requesters)
- 📍 GPS pickup with map-based location picker (center-pin, reverse geocoding)
- 🛠️ Service types: Towing, Flat Tire, Fuel Delivery, Jump Start
- 🏁 Optional drop-off destination (towing fare computed per km)
- 🕐 Schedule a request for later, or request immediately
- 📷 Attach a photo of the vehicle/problem
- 💰 Up-front fare estimate (OMR), final fare on completion
- 🤝 Mutual accept: a provider proposes, you confirm or decline
- 📱 Live provider tracking with road route and ETA
- 💬 In-app chat with the assigned provider
- ⭐ Rate the provider after completion
- 🚨 One-tap emergency call (9999)

### For Providers (Operators)
- 🔄 Online/Offline availability toggle
- 📬 Targeted incoming requests (within your service radius, matching your offered services)
- 🗺️ Turn-by-turn handoff to Google Maps; in-app route to pickup and drop-off
- 📊 Earnings dashboard (today / week / total) and job stats
- ✅ Verified badge (admin-granted)
- 💬 In-app chat with the customer
- ⭐ Rate the customer after completion

### Technical
- 🗺️ OpenStreetMap via `flutter_map` (CartoDB tiles, dark tiles in dark mode) — no API keys
- 🛣️ OSRM road routing (override server with `--dart-define=ROUTING_BASE_URL=...`)
- ⚡ SignalR real-time push (payload-first, 30s REST polling as fallback)
- 🔐 Phone + OTP login, JWT persisted in `flutter_secure_storage`, sliding session
- 🌐 English + Arabic (RTL) with persisted language choice
- 🌙 Light / Dark / System theme, persisted
- 📡 Provider GPS: 10s idle push, 5s live streaming during an active job

## Architecture

```
lib/
├── main.dart                    # Bootstrap: ApiService, AuthService, providers, theme/locale
├── core/
│   ├── constants/               # API endpoints, fares, tunables, map tiles
│   ├── l10n/                    # Hand-rolled en/ar localization
│   ├── services/                # ApiService (REST), AuthService, RealtimeService (SignalR),
│   │                            #   RealLocationService (GPS), RoutingService (OSRM)
│   ├── theme/                   # Light + dark Material 3 themes (Safety Orange / Deep Navy)
│   └── utils/
├── data/models/                 # TowRequestModel, ServiceProviderModel, ChatMessageModel, ...
├── features/
│   ├── auth/                    # Login + OTP screens, AuthGate routing
│   ├── home/                    # Role chooser
│   ├── requester/screens/       # Request flow, location picker, live tracking
│   ├── provider/screens/        # Dashboard, active job, service-in-progress, settings, registration
│   ├── chat/                    # Shared in-app chat screen
│   └── activity/                # Request history (both roles)
└── shared/
    ├── providers/               # AppState, RequesterState, ProviderState, ThemeProvider, LocaleProvider
    └── widgets/                 # AppMap (animated camera, smooth markers, routes), shared UI
```

## Request Lifecycle

```
Scheduled → Searching → AwaitingCustomer → Accepted → Arrived → InProgress → Completed
                ↑              │ (decline)                (Cancelled possible until Accepted)
                └──────────────┘
```

- Providers **propose** themselves (`AwaitingCustomer`); the customer **confirms** or declines.
- Provider GPS streams to the customer only after confirmation.
- Scheduled requests are promoted to `Searching` by a backend worker when due.

## Getting Started

1. Start the backend (see `../ServiceProvider`) — it listens on `http://localhost:5268` and auto-applies migrations.
2. Install dependencies and run:

```bash
flutter pub get
```

```bash
flutter run --dart-define=API_BASE_URL=http://<your-machine-ip>:5268/api
```

Without the define, the app targets `http://localhost:5268/api` (works on emulators with host loopback; physical devices need your LAN IP or `adb reverse`).

Dev OTP code is `1234` (echoed by the backend in Development only).

## Configuration

| Define | Default | Purpose |
|--------|---------|---------|
| `API_BASE_URL` | `http://localhost:5268/api` | Backend base URL (use HTTPS in release) |
| `ROUTING_BASE_URL` | public OSRM demo server | Self-hosted OSRM for production |

## Not Yet Wired (external accounts required)

- **SMS OTP delivery** — backend has the hook (Twilio/Unifonic/Omantel) but dev uses code `1234`.
- **Push notifications (FCM)** — events arrive via SignalR while the app runs; background push needs a Firebase project.
- **Online payments** — fares are computed and shown; collection is cash-to-driver. Thawani/AmwalPay integration point is the completion flow.
- **Release signing** — `android/app/build.gradle.kts` still signs release builds with the debug keystore.
