// lib/main.dart
// Main entry point for Bike Box app
// Setup: Firebase, Auth, Theme, Router, Riverpod for thai_address_picker

// ignore_for_file: deprecated_member_use

import 'package:colae_bike/auth/login_page.dart';
import 'package:colae_bike/auth/rider_registor_station_page.dart';
import 'package:colae_bike/auth/waiting_approval_page.dart';
import 'package:colae_bike/providers/order_provider.dart';
import 'package:colae_bike/providers/rider_order_provider.dart';
import 'package:colae_bike/services/notification_sevice.dart';
import 'package:colae_bike/tabs/explore_tab.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:provider/provider.dart';
import 'package:thai_address_picker/thai_address_picker.dart'
    hide ChangeNotifierProvider;

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  await NotificationService.initBackground();
  await NotificationService.showNotification(message);
}

Future<void> _saveFcmToken() async {
  try {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) {
      FirebaseAuth.instance.authStateChanges().listen((user) async {
        if (user != null) await _saveFcmToken();
      });
      return;
    }
    final token = await FirebaseMessaging.instance.getToken();
    if (token == null) return;
    await FirebaseFirestore.instance.collection('riders').doc(uid).update({
      'fcmToken': token,
    });
  } catch (e) {
    print('❌ _saveFcmToken error: $e');
  }
}

Future<void> _updateFcmToken(String newToken) async {
  try {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    await FirebaseFirestore.instance.collection('riders').doc(uid).update({
      'fcmToken': newToken,
    });
    print('✅ FCM token refreshed: $newToken');
  } catch (e) {
    print('❌ _updateFcmToken error: $e');
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  await Firebase.initializeApp();
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: false,
  );
  await FirebaseAppCheck.instance.activate(
    androidProvider: kReleaseMode
        ? AndroidProvider.playIntegrity
        : AndroidProvider.debug,
  );
  await FirebaseAppCheck.instance.setTokenAutoRefreshEnabled(true);

  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  await NotificationService.init();
  await FirebaseMessaging.instance.requestPermission(
    alert: true,
    badge: true,
    sound: true,
  );

  await _saveFcmToken();
  FirebaseMessaging.instance.onTokenRefresh.listen(_updateFcmToken);

  FirebaseMessaging.onMessage.listen((RemoteMessage message) {
    NotificationService.showNotification(message);
  });

  runApp(const ProviderScope(child: BikeBoxApp()));
}

class BikeBoxApp extends StatelessWidget {
  const BikeBoxApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => OrderProvider()),
        ChangeNotifierProvider(create: (_) => RiderOrderProvider()),
      ],
      child: ScreenUtilInit(
        designSize: const Size(360, 690),
        minTextAdapt: true,
        splitScreenMode: true,
        builder: (context, child) {
          return MaterialApp(
            title: 'Bike Box',
            theme: ThemeData(
              primarySwatch: Colors.green,
              scaffoldBackgroundColor: Colors.grey[50],
              appBarTheme: const AppBarTheme(
                backgroundColor: Colors.white,
                elevation: 0,
                foregroundColor: Colors.green,
              ),
            ),
            home: const AuthWrapper(),
            debugShowCheckedModeBanner: false,
            routes: {
              '/login': (context) => const LoginScreen(),
              '/rider_registration': (context) => const RiderRegisterPage(),
              '/waiting_approval': (context) => const WaitingApprovalPage(),
              '/home': (context) => const ExploreTab(),
            },
          );
        },
      ),
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        if (authSnapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (!authSnapshot.hasData || authSnapshot.data == null) {
          return const LoginScreen();
        }

        final uid = authSnapshot.data!.uid;

        return StreamBuilder<DocumentSnapshot>(
          stream: FirebaseFirestore.instance
              .collection('riders')
              .doc(uid)
              .snapshots(),
          builder: (context, riderSnapshot) {
            if (riderSnapshot.connectionState == ConnectionState.waiting) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }
            if (!riderSnapshot.hasData || !riderSnapshot.data!.exists) {
              return const RiderRegisterPage();
            }

            final riderData =
                riderSnapshot.data!.data() as Map<String, dynamic>?;
            final bool approved = riderData?['approved'] ?? false;

            if (!approved) {
              return const WaitingApprovalPage();
            }

            return const ExploreTab();
          },
        );
      },
    );
  }
}
