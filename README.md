# flutter-firebase-kit

A starting point for Flutter apps on Firebase: sign-in, a live feed of posts and
picture upload, together with the security rules and tests for them. It runs on the
Firebase emulators, so you can try all of it without a Firebase account.

| Firebase product | What the kit does with it |
|---|---|
| Authentication | e-mail and password, password reset, Google (in a browser) |
| Cloud Firestore | profiles, a feed that is live at the top and loads older pages |
| Cloud Storage | up to four pictures per post, checked before the upload and by the rules |

## Quick start

You need Flutter 3.47 or newer, and for the emulators Node.js 22 and Java 21 or newer.
Below Node.js 24.12 `npm ci` prints a warning about one package; it works all the same.

In the first terminal:

```bash
cd backend
npm ci
npm run emulators
```

In the second one:

```bash
flutter pub get
flutter run -d chrome
```

Create an account with any address, nothing is sent. The emulators forget everything
when they stop.

### Your own project

```bash
dart pub global activate flutterfire_cli
flutterfire configure
cd backend
npx firebase login
npx firebase deploy --only firestore:rules,storage --project <your-project>
```

`flutterfire configure` replaces `lib/firebase_options.dart`. The app connects to the
emulators only as long as the project id starts with `demo-`, which is also what
Firebase reserves that prefix for.

In the Firebase console create the Firestore database and the storage bucket (Google
asks for a billing account for the bucket), and switch on the two sign-in methods.
[Allow your origin](https://firebase.google.com/docs/storage/web/download-files#cors_configuration)
to read from the bucket, otherwise the browser does not show the pictures.

## The parts that are easy to get wrong

**Waiting for a write without a connection.** Firestore does not fail then. The future
stays open until there is a connection, perhaps for hours, and a page that awaits it
hangs. `Posts.publish` waits for eight seconds and then leaves the post to Firestore;
the feed shows it as waiting. If the server refuses it later, its pictures are
removed.

**A live first page and older pages under it.** When new posts arrive, others drop off the
live page and would vanish from the feed. When somebody was offline for long, there
can be a hole between the two parts. `FeedPages` in
[lib/src/feed.dart](lib/src/feed.dart) puts them together, as plain Dart without
Firebase.

**Order of the steps.** Pictures are uploaded before the post is written, and the post is
deleted before its pictures, so that nobody sees a post with holes.

**Ids are chosen by the writer.** Whoever creates a document names it, and that name must
not end up in a pattern: with the id `x|.*` a rule with `matches` would accept the
picture of somebody else. The rules compare whole paths.

**What the profile gives away.** All members can read it, so the e-mail address is not in
it. Wrong password and unknown address get the same message.

**Addresses of pictures.** Posts store paths. A download address from `getDownloadURL`
opens the file for everybody who has it, whatever the rules say.

## Data

```
users/{uid}      displayName, createdAt
posts/{postId}   authorId, title, content, images (storage paths), createdAt
```

Files are at `posts/{uid}/{postId}/{0-3}`. The rules check the form of every document, set
the time on the server, require a limit for lists, and refuse pictures from other
folders, other types than JPEG, PNG, WebP and GIF, and files from 5 MB. A post is
1 to 120 characters of title and up to 5000 of text, counted as Dart and JavaScript do:
a Thai letter with its vowel and tone mark is three.

## Tests

```bash
flutter analyze
flutter test                 # the app, with fakes for the three products
cd backend && npm test       # the rules, on the real emulators
```

Stop `npm run emulators` before the second one, both use the same ports.

## Limits

- Web only. For phones run `flutter create --platforms=android,ios .` and
  `flutterfire configure`; Google sign-in needs the `google_sign_in` package there.
  None of this has been tried.
- It has run against the emulators, never against a real Firebase project.
- Posts and names cannot be edited. E-mail addresses are not verified.
- Nothing limits how many posts or files one member creates.
- Older pages do not notice when somebody else deletes a post. Reload to see it.
- If the app is closed between upload and post, the pictures stay in the bucket.
- Push messages, Crashlytics, Analytics and Remote Config are not part of the kit:
  the emulators do not have them, so nothing about them could be shown to work.
