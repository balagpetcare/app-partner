// Public Firebase Android client configuration. Generated from the registered apps.
import 'package:firebase_core/firebase_core.dart';

FirebaseOptions telemedFirebaseOptions(String packageName) {
  switch (packageName) {
    case 'com.pranidoctor.user.pranidoctor_user':
      return const FirebaseOptions(
        apiKey: "AIzaSyCG53AhWOXez_PAXqU8YAr4ozDrLsJ1Hs8",
        appId: "1:128867499381:android:5c8641cf6a5c32a7c4673c",
        messagingSenderId: "128867499381",
        projectId: "prani-doctor",
      );
    case 'com.pranidoctor.partner':
      return const FirebaseOptions(
        apiKey: "AIzaSyCG53AhWOXez_PAXqU8YAr4ozDrLsJ1Hs8",
        appId: "1:128867499381:android:81718bed9790d6f7c4673c",
        messagingSenderId: "128867499381",
        projectId: "prani-doctor",
      );
    default:
      throw ArgumentError('Unknown Android package');
  }
}
