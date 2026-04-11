# flutter-firebase-kit

Complete Flutter + Firebase integration kit covering Authentication, Firestore, Cloud Storage, FCM Push Notifications, and Crashlytics.

## Features
- Firebase Auth (email, Google, Apple)
- Cloud Firestore real-time data
- Firebase Cloud Storage (image upload)
- FCM push notifications
- Firebase Crashlytics error tracking
- Firebase Analytics events
- Remote Config

## Tech Stack
- Flutter 3.22+ / Dart 3.4+
- firebase_core ^2.30
- firebase_auth ^4.19
- cloud_firestore ^4.17
- firebase_storage ^11.7
- firebase_messaging ^14.9
- firebase_crashlytics ^3.5

## Database Schema (Firestore Collections)

```
/users/{userId}
  - email: string
  - displayName: string
  - photoURL: string
  - createdAt: timestamp

/posts/{postId}
  - authorId: string (ref to users)
  - title: string
  - content: string
  - images: array<string>
  - createdAt: timestamp

/notifications/{notifId}
  - userId: string
  - title: string
  - body: string
  - read: bool
  - createdAt: timestamp
```

## API Reference

| Method | Endpoint | Description |
|--------|----------|-------------|
| POST | /api/v1/auth/firebase | Verify Firebase ID token |
| POST | /api/v1/storage/upload | Upload file to Firebase Storage |
| POST | /api/v1/notifications/send | Send FCM notification |
| GET  | /api/v1/config | Get remote config values |

## Quick Start
```bash
./init.sh
flutterfire configure
flutter pub get && flutter run
```
