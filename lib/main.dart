name: Build Maqam APK

on:
  push:
    branches: [ main ]

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with:
          channel: 'stable'

      - name: Create Android Platform Files
        run: flutter create --project-name maqam_iptv .

      - name: Configure Android Manifest and Gradle
        run: |
          sed -i 's/<application/<uses-permission android:name="android.permission.INTERNET" \/>\n    <application android:usesCleartextTraffic="true"/' android/app/src/main/AndroidManifest.xml
          sed -i 's/minSdk = flutter.minSdkVersion/minSdk = 21/' android/app/build.gradle.kts || true
          sed -i 's/minSdkVersion flutter.minSdkVersion/minSdkVersion 21/' android/app/build.gradle || true

      - run: flutter pub get

      - name: Fix InAppWebView Proguard
        run: |
          find ~/.pub-cache -name "build.gradle" -path "*flutter_inappwebview_android*" -exec sed -i 's/proguard-android.txt/proguard-android-optimize.txt/g' {} +

      - run: flutter build apk --release

      - name: Upload APK
        uses: actions/upload-artifact@v4
        with:
          name: maqam-iptv-release
          path: build/app/outputs/flutter-apk/app-release.apk
