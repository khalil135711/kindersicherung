#!/usr/bin/env bash
# Run once inside the app/ folder: creates the Android scaffold and copies the native code.
set -e
flutter create --platforms=android --org com.example --project-name kindersicherung .
cp android_overlay/kotlin/MainActivity.kt android/app/src/main/kotlin/com/example/kindersicherung/MainActivity.kt
cp android_overlay/manifest/AndroidManifest.xml android/app/src/main/AndroidManifest.xml
flutter pub get
echo "Done. Start with: flutter run"
