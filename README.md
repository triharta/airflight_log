# Air Flight Log

Flutter CRUD client for the `air_flight_scraper` API.

## Local setup

```powershell
Copy-Item config.env.example config.env
# Set API_KEY to the same value used by air_flight_scraper/.env.
flutter pub get
flutter run -d android
```

The Android build needs an Android SDK and a connected device or emulator. If `flutter devices` does not show Android, install Android Studio and the Android SDK first. The app uses `http://10.0.2.2:3000` for the Android emulator; a physical phone needs the computer's LAN IP and an API server bound to that network interface.

`config.env` is ignored by git. The API key is client-side configuration and is not a secret in a distributed Flutter build. For a public production app, put authentication in a server-side proxy instead of shipping the API key in the app.

The UI supports loading, empty, error, search, date filtering, create, update, and delete states. The design uses a flight-log direction: warm paper, navy ink, and a restrained signal-orange accent. The layout reflows into a compact single-column list on narrow screens.

## Checks

```powershell
dart format lib test
flutter analyze
flutter test
flutter build web --release
```

## Design direction

The Android UI follows [desain.md](./desain.md): warm alabaster surface, slate-teal primary action, muted rust FAB, compact three-column flight metrics, source filtering, and a thumb-friendly slide-up-style editor dialog.
