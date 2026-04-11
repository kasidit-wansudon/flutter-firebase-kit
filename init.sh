#!/bin/bash
# init.sh — Scaffold Flutter Firebase kit
set -e
echo "Scaffolding flutter-firebase-kit..."
mkdir -p lib/services
mkdir -p lib/screens/auth
mkdir -p lib/screens/home
mkdir -p lib/models
mkdir -p lib/providers
mkdir -p test

cat > pubspec.yaml << 'EOF'
name: flutter_firebase_kit
description: Flutter Firebase integration kit
version: 1.0.0+1
environment:
  sdk: ">=3.4.0 <4.0.0"
  flutter: ">=3.22.0"
dependencies:
  flutter:
    sdk: flutter
  firebase_core: ^2.30.1
  firebase_auth: ^4.19.6
  cloud_firestore: ^4.17.5
  firebase_storage: ^11.7.7
  firebase_messaging: ^14.9.4
  firebase_crashlytics: ^3.5.8
  flutter_riverpod: ^2.5.1
dev_dependencies:
  flutter_test:
    sdk: flutter
flutter:
  uses-material-design: true
EOF

cat > .gitignore << 'EOF'
.dart_tool/
build/
google-services.json
GoogleService-Info.plist
.flutter-plugins
.env
EOF

echo "✅ flutter-firebase-kit scaffold complete!"
echo "Next: flutterfire configure && flutter pub get"
