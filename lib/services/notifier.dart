// Avisos del sistema.
//
// Lo que hace la pareja llega por push; la app avisa por su cuenta solo los
// presupuestos (y, sin push, como en el modo demo, también lo de la pareja).
// Los dos caminos usan la misma "tag" para cada novedad:
//   - Avisos push (Firebase Cloud Messaging): los manda el "cartero" de
//     functions/sender.js, que corre en GitHub cada 5 minutos, y llegan
//     aunque la app esté cerrada.
//   - Avisos locales: los genera la app cuando le llega un cambio mientras
//     está abierta (y los de presupuestos, que solo calcula la app).

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../data/repository.dart';

/// Muestra avisos. En tests y en el modo demo se usa [SilentNotifier].
abstract class Notifier {
  /// [tag] identifica la novedad (la misma que usa el servidor).
  Future<void> show(String title, String body, {String? tag});
}

class SilentNotifier implements Notifier {
  /// Avisos "mostrados", para poder revisarlos en los tests.
  final shown = <(String, String)>[];
  final tags = <String?>[];

  @override
  Future<void> show(String title, String body, {String? tag}) async {
    shown.add((title, body));
    tags.add(tag);
  }
}

/// Canal de Android de los avisos (lo usan también los push del servidor).
const _channel = AndroidNotificationChannel(
  'movimientos',
  'Movimientos de la pareja',
  description: 'Pagos para confirmar, gastos nuevos y presupuestos.',
  importance: Importance.high,
);

/// Avisos locales en Android.
class LocalNotifier implements Notifier {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  int _nextId = 1;

  /// Prepara el canal y pide permiso (Android 13 en adelante lo exige).
  Future<void> init() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
        ),
      );
      final android = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      // El canal tiene que existir antes de que llegue el primer push.
      await android?.createNotificationChannel(_channel);
      await android?.requestNotificationsPermission();
      _ready = true;
    } catch (e) {
      debugPrint('No se pudieron activar los avisos: $e');
    }
  }

  @override
  Future<void> show(String title, String body, {String? tag}) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        // Con tag, el id es 0: así coincide con el aviso push del servidor
        // (Android identifica cada aviso por tag + id) y uno reemplaza al otro.
        id: tag == null ? _nextId++ : 0,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            importance: Importance.high,
            priority: Priority.high,
            icon: 'ic_notification',
            tag: tag,
          ),
        ),
      );
    } catch (e) {
      debugPrint('No se pudo mostrar el aviso: $e');
    }
  }
}

/// Registra este celular para recibir avisos push del servidor.
class PushRegistration {
  PushRegistration(this.repo);
  final Repository repo;
  String? _registeredFor;

  /// Guarda el token de este celular en la cuenta de [uid] (una vez por
  /// cuenta) y lo mantiene al día si Google lo cambia.
  Future<void> register(String uid) async {
    if (_registeredFor == uid) return;
    _registeredFor = uid;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      // getToken/onTokenRefresh dan el token que entiende el servidor
      // (firebase-admin sendEachForMulticast). Las funciones nuevas
      // (register/onRegistered) devuelven otro identificador.
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token != null) await repo.savePushToken(token);
      // ignore: deprecated_member_use
      messaging.onTokenRefresh.listen((t) => repo.savePushToken(t).catchError((_) {}));
    } catch (e) {
      _registeredFor = null; // se reintenta la próxima vez
      debugPrint('No se pudo registrar el celular para avisos: $e');
    }
  }
}
