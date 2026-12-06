# Build settings that stay on this computer

`dev.json` holds the App Check debug token for dev builds. It is a secret
(anyone with it can pass App Check on dev), so git ignores it.

1. Copy `dev.example.json` to `dev.json`.
2. Paste the token from Firebase console → App Check → Apps → the dev
   Android app → ⋮ → Manage debug tokens.
3. Run: `flutter run --flavor dev --dart-define-from-file=dart_defines/dev.json`

Without it the app makes its own debug token on first run and prints it in
the log ("Enter this debug secret into the allow list…"); register that one
instead if you prefer.
