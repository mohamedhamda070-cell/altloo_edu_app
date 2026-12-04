import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'store.dart';

class Dhikr {
  static final _notif = FlutterLocalNotificationsPlugin();
  static final _player = AudioPlayer();
  static Timer? _timer;

  static Future<void> init() async {
    const init = InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher'));
    await _notif.initialize(init);
    final a = _notif.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await a?.requestNotificationsPermission();
    apply();
  }

  static void apply() {
    _timer?.cancel();
    _timer = null;
    if (Store.dhikrOn) {
      _timer = Timer.periodic(const Duration(minutes: 30), (_) => fire());
    }
  }

  static Future<void> fire() async {
    try {
      await _notif.show(
        1,
        'تذكير الذكر',
        'سبحان الله، الحمد لله، لا إله إلا الله',
        const NotificationDetails(
          android: AndroidNotificationDetails('dhikr', 'تذكير الذكر',
              channelDescription: 'تذكير بالذكر كل ٣٠ دقيقة',
              importance: Importance.high,
              priority: Priority.high,
              playSound: false),
        ),
      );
    } catch (_) {}
    await playSound();
  }

  static Future<void> playSound() async {
    try {
      await _player.stop();
      await _player.play(AssetSource('dhikr.mp3'));
    } catch (_) {}
  }

  static Future<void> stopSound() async {
    try {
      await _player.stop();
    } catch (_) {}
  }
}
