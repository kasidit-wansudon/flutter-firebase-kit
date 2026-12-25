import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'firebase_options.dart';
import 'src/providers.dart';
import 'ui/feed_page.dart';
import 'ui/sign_in_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const options = DefaultFirebaseOptions.currentPlatform;
  await Firebase.initializeApp(options: options);
  if (options.projectId.startsWith('demo-')) {
    // The ports of backend/firebase.json.
    await FirebaseAuth.instance.useAuthEmulator('localhost', 10254);
    FirebaseFirestore.instance.useFirestoreEmulator('localhost', 10255);
    await FirebaseStorage.instance.useStorageEmulator('localhost', 10256);
  }
  // Ten minutes unless told otherwise, and all that time without a message.
  FirebaseStorage.instance
    ..setMaxUploadRetryTime(const Duration(seconds: 30))
    ..setMaxOperationRetryTime(const Duration(seconds: 30));
  runApp(const ProviderScope(child: KitApp()));
}

class KitApp extends ConsumerWidget {
  const KitApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(userProvider);
    return MaterialApp(
      // A key per member: signing out, perhaps in another tab, closes all the
      // pages of the last one.
      key: ValueKey(user.value?.uid),
      title: 'Firebase Kit',
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: user.when(
        data: (user) =>
            user == null ? const SignInPage() : FeedPage(uid: user.uid),
        loading: () => const Scaffold(),
        error: (_, _) => const SignInPage(),
      ),
    );
  }
}

ThemeData _theme() {
  const ink = Color(0xFF22305B);
  return ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: ink,
      primary: ink,
      surface: const Color(0xFFFDFBF7),
    ),
    inputDecorationTheme: const InputDecorationThemeData(
      border: OutlineInputBorder(),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
    ),
  );
}
