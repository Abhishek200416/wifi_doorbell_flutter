import 'dart:typed_data'; // For Int64List
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'bell_player.dart';
import 'udp_service.dart';
import 'screens/home_screen.dart';

final FlutterLocalNotificationsPlugin _notifications =
    FlutterLocalNotificationsPlugin();

@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse response) {
  // Intentionally left blank; tapping just brings the app to foreground.
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 1) Initialize Android settings (app icon).
  const AndroidInitializationSettings androidInit =
      AndroidInitializationSettings('@mipmap/ic_launcher');
  final InitializationSettings initSettings =
      InitializationSettings(android: androidInit);

  await _notifications.initialize(
    initSettings,
    onDidReceiveNotificationResponse: (response) {
      // When the user taps the notification, we simply do nothing special here.
      // The system will bring the app to the foreground by default.
    },
    onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
  );

  // 2) Create our “Doorbell Alert” channel once.
  final AndroidNotificationChannel channel = AndroidNotificationChannel(
    'doorbell_alert_channel', // id
    'Doorbell Alerts', // name
    description: 'Notifies when doorbell rings',
    importance: Importance.high,
    playSound: true,
    sound: RawResourceAndroidNotificationSound('bell'),
    enableVibration: true,
    vibrationPattern: Int64List.fromList([0, 500, 250, 500]),
    enableLights: false,
  );

  await _notifications
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.createNotificationChannel(channel);

  runApp(WiFiDoorbellApp());
}

Future<void> _showBellNotification() async {
  final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
    'doorbell_alert_channel',
    'Doorbell Alerts',
    channelDescription: 'Notifies when a UDP “bell” packet arrives',
    importance: Importance.high,
    priority: Priority.high,
    ticker: 'Doorbell',
    playSound: true,
    sound: RawResourceAndroidNotificationSound('bell'),
  );

  final NotificationDetails details =
      NotificationDetails(android: androidDetails);

  await _notifications.show(
    0,
    '🔔 Doorbell Alert',
    'Someone’s at your door',
    details,
    // No payload needed; tapping simply resumes the app.
  );
}

class WiFiDoorbellApp extends StatefulWidget {
  @override
  _WiFiDoorbellAppState createState() => _WiFiDoorbellAppState();
}

class _WiFiDoorbellAppState extends State<WiFiDoorbellApp> {
  bool _isListening = false;
  bool _bellRang = false;
  late final UDPService _udpService;

  @override
  void initState() {
    super.initState();

    _udpService = UDPService(
      onConnectionStatusChange: (listening) {
        setState(() => _isListening = listening);
      },
      onBell: () {
        setState(() => _bellRang = true);
        _showBellNotification();
        BellPlayer.playBell(); // start looping the local bell sound
      },
    );
    _udpService.start();
  }

  @override
  void dispose() {
    _udpService.stop();
    super.dispose();
  }

  void _handleRefresh() {
    _udpService.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Wi-Fi Doorbell',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primarySwatch: Colors.teal,
        scaffoldBackgroundColor: Colors.grey.shade50,
        appBarTheme: AppBarTheme(
          backgroundColor: Colors.teal.shade700,
          elevation: 2,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.teal.shade700,
            foregroundColor: Colors.white,
            padding: EdgeInsets.symmetric(vertical: 12, horizontal: 24),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
        ),
      ),
      home: HomeScreen(
        isListening: _isListening,
        bellRang: _bellRang,
        onBellAcknowledged: () {
          BellPlayer.stopBell(); // stop looping
          setState(() => _bellRang = false);
          _notifications.cancel(0);
        },
        onRefresh: _handleRefresh,
      ),
    );
  }
}
