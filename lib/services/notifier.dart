// Avisos del sistema (notificaciones locales).
//
// Son gratuitas: las genera la propia app cuando le llega un cambio de
// Firestore (por ejemplo, la pareja registró un pago). Llegan mientras la app
// está abierta o en segundo plano; si Android la cierra del todo, los avisos
// pendientes se ven al volver a abrirla. Para avisos con la app cerrada haría
// falta un servidor (Firebase Cloud Messaging + Cloud Functions), que
// requiere el plan pago de Firebase.

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Muestra avisos. En tests y en el modo demo se usa [SilentNotifier].
abstract class Notifier {
  Future<void> show(String title, String body);
}

class SilentNotifier implements Notifier {
  /// Avisos "mostrados", para poder revisarlos en los tests.
  final shown = <(String, String)>[];

  @override
  Future<void> show(String title, String body) async => shown.add((title, body));
}

/// Avisos reales en Android.
class LocalNotifier implements Notifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  int _nextId = 0;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'movimientos',
      'Movimientos de la pareja',
      channelDescription: 'Pagos para confirmar, gastos nuevos y presupuestos.',
      importance: Importance.high,
      priority: Priority.high,
      icon: 'ic_notification',
    ),
  );

  /// Prepara el canal y pide permiso (Android 13 en adelante lo exige).
  Future<void> init() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
        ),
      );
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (e) {
      debugPrint('No se pudieron activar los avisos: $e');
    }
  }

  @override
  Future<void> show(String title, String body) async {
    if (!_ready) return;
    try {
      await _plugin.show(
          id: _nextId++, title: title, body: body, notificationDetails: _details);
    } catch (e) {
      debugPrint('No se pudo mostrar el aviso: $e');
    }
  }
}
