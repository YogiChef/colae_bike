import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart'; // ← เพิ่มบรรทัดนี้

class NotificationService {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static Future<void> _initPlugin() async {
    const AndroidInitializationSettings android = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    const DarwinInitializationSettings ios = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const InitializationSettings settings = InitializationSettings(
      android: android,
      iOS: ios,
    );

    await _notificationsPlugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: _onDidReceiveNotificationResponse,
      onDidReceiveBackgroundNotificationResponse:
          _onDidReceiveBackgroundNotificationResponse,
    );

    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'new_order_channel',
      'ออร์เดอร์ใหม่',
      importance: Importance.max,
      sound: RawResourceAndroidNotificationSound('new_order_sound'),
      playSound: true,
      enableVibration: true,
      showBadge: true,
    );

    await _notificationsPlugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(channel);
  }

  static Future<void> init() async {
    final status = await Permission.notification.request();
    print('📢 Notification Permission: $status');
    await _initPlugin();
    print('🔊 Rider NotificationService init สำเร็จ');
  }

  static Future<void> initBackground() async {
    await _initPlugin();
  }

  static void _onDidReceiveNotificationResponse(NotificationResponse response) {
    print('🛵 กด Notification (foreground): ${response.payload}');
  }

  @pragma('vm:entry-point')
  static void _onDidReceiveBackgroundNotificationResponse(
    NotificationResponse response,
  ) {
    print('🛵 กด Notification (background): ${response.payload}');
  }

  static Future<void> showNotification(RemoteMessage message) async {
    final notification = message.notification;
    final data = message.data;

    final String title =
        notification?.title ?? data['title'] ?? '🛵 มีออร์เดอร์ใหม่!';

    final String body =
        notification?.body ??
        data['body'] ??
        'มีออร์เดอร์ใหม่เข้ามา กรุณาตรวจสอบด่วน';

    await _notificationsPlugin.show(
      id: message.hashCode,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          'new_order_channel',
          'ออร์เดอร์ใหม่',
          importance: Importance.max,
          priority: Priority.max,
          sound: const RawResourceAndroidNotificationSound('new_order_sound'),
          playSound: true,
          enableVibration: true,
          fullScreenIntent: true,
          autoCancel: true,
          category: AndroidNotificationCategory.alarm,
          visibility: NotificationVisibility.public,
          channelShowBadge: true,
          ongoing: false,
        ),
      ),
      payload: data['order_id'] ?? data['orderId'] ?? '',
    );
  }
}
