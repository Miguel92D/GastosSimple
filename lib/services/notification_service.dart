import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tz;
import 'package:shared_preferences/shared_preferences.dart';
import '../features/transactions/repositories/transaction_repository.dart';
import '../core/i18n/app_locale_controller.dart';

class NotificationService {
  static final NotificationService instance = NotificationService._init();
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  NotificationService._init();

  static const _enabledKey = 'notifications_enabled';
  static const _timeKey = 'notification_time'; // HH:mm
  static const int _reminderId = 100;
  static const int defaultHour = 20;

  // Reto 365 (D-039): un aviso por día de la semana, ids 101 (lunes) a 107.
  static const _challengeEnabledKey = 'challenge_reminder_enabled';
  static const _challengeTimeKey = 'challenge_reminder_time';
  static const int _challengeBaseId = 100;
  static const int challengeDefaultHour = 21;

  Future<void> init() async {
    tz.initializeTimeZones();
    _configureLocalTimeZone();
    // Ícono de la barra de estado: el $ en blanco. El ícono de la app ya no
    // sirve porque tiene fondo (P-24) y Android lo mostraría como un cuadrado.
    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@drawable/ic_stat_simple');

    const InitializationSettings initializationSettings =
        InitializationSettings(android: initializationSettingsAndroid);

    await _notifications.initialize(initializationSettings);

    // Android 13+ exige el permiso POST_NOTIFICATIONS en runtime;
    // sin esto el recordatorio diario nunca se muestra.
    await _notifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
  }

  /// Sin esto `tz.local` queda en UTC y el recordatorio de las 20:00 sonaba
  /// a las 17:00 en Argentina. No hay paquete para leer el nombre IANA del
  /// sistema, así que se elige una zona con el mismo desfase actual
  /// (prefiriendo Buenos Aires).
  void _configureLocalTimeZone() {
    final offset = DateTime.now().timeZoneOffset;
    try {
      final preferred = tz.getLocation('America/Argentina/Buenos_Aires');
      if (tz.TZDateTime.now(preferred).timeZoneOffset == offset) {
        tz.setLocalLocation(preferred);
        return;
      }
      for (final location in tz.timeZoneDatabase.locations.values) {
        if (tz.TZDateTime.now(location).timeZoneOffset == offset) {
          tz.setLocalLocation(location);
          return;
        }
      }
    } catch (_) {
      // Si falla, queda UTC (comportamiento anterior).
    }
  }

  Future<void> scheduleDailyReminder() async {
    final prefs = await SharedPreferences.getInstance();
    final settings = _readSettings(prefs);
    // Lo que manda es lo guardado en prefs: si el plugin falla no se corta
    // el flujo, porque antes el error llegaba a Ajustes y el interruptor
    // no se movía hasta salir y volver a entrar (P-25).
    try {
      if (!settings.enabled) {
        await _notifications.cancel(_reminderId);
        return;
      }
      final l10n = AppLocaleController.instance;
      await _scheduleWithFallback(
        id: _reminderId,
        title: l10n.text('reminder_notification_title'),
        body: l10n.text('reminder_notification_body'),
        date: _nextInstanceOfTime(settings.hour, settings.minute),
        repeat: DateTimeComponents.time,
      );
    } on PlatformException catch (e) {
      debugPrint('No se pudo programar el recordatorio: $e');
    }
  }

  /// Recordatorio del Reto. La librería ignora la fecha de un aviso diario
  /// (sonaría hoy aunque ya se haya guardado): por eso son siete semanales
  /// y se saltea el de hoy. Al volver a abrir la app se repone.
  Future<void> scheduleChallengeReminder({
    required bool savedToday,
    required bool finished,
  }) async {
    final settings = await getChallengeReminder();
    if (!settings.enabled) return; // ya se cancelaron al apagarlo
    final l10n = AppLocaleController.instance;
    final now = tz.TZDateTime.now(tz.local);
    final first = _nextInstanceOfTime(settings.hour, settings.minute);
    try {
      for (var i = 0; i < DateTime.daysPerWeek; i++) {
        final date = tz.TZDateTime(
          tz.local,
          first.year,
          first.month,
          first.day + i,
          settings.hour,
          settings.minute,
        );
        final id = _challengeBaseId + date.weekday;
        final isToday =
            date.year == now.year &&
            date.month == now.month &&
            date.day == now.day;
        if (finished || (savedToday && isToday)) {
          await _notifications.cancel(id);
          continue;
        }
        await _scheduleWithFallback(
          id: id,
          title: l10n.text('challenge_notification_title'),
          body: l10n.text('challenge_notification_body'),
          date: date,
          repeat: DateTimeComponents.dayOfWeekAndTime,
        );
      }
    } on PlatformException catch (e) {
      debugPrint('No se pudo programar el recordatorio del reto: $e');
    }
  }

  Future<({bool enabled, int hour, int minute})> getChallengeReminder() async {
    final prefs = await SharedPreferences.getInstance();
    final time = _parseTime(
      prefs.getString(_challengeTimeKey),
      challengeDefaultHour,
    );
    return (
      enabled: prefs.getBool(_challengeEnabledKey) ?? false,
      hour: time.hour,
      minute: time.minute,
    );
  }

  /// Igual que [setReminderEnabled]. Quien llama reprograma después con
  /// [scheduleChallengeReminder].
  Future<bool> setChallengeReminderEnabled(bool enabled) async {
    if (enabled && !await _requestPermission()) return false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_challengeEnabledKey, enabled);
    if (!enabled) {
      try {
        for (var d = 1; d <= DateTime.daysPerWeek; d++) {
          await _notifications.cancel(_challengeBaseId + d);
        }
      } on PlatformException catch (e) {
        debugPrint('No se pudo cancelar el recordatorio del reto: $e');
      }
    }
    return true;
  }

  Future<void> setChallengeReminderTime(int hour, int minute) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_challengeTimeKey, _formatTime(hour, minute));
  }

  Future<void> _scheduleWithFallback({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime date,
    required DateTimeComponents repeat,
  }) async {
    Future<void> schedule(AndroidScheduleMode mode) =>
        _schedule(id, title, body, date, repeat, mode);
    try {
      await schedule(AndroidScheduleMode.exactAllowWhileIdle);
    } on PlatformException {
      // Android 12+ puede denegar alarmas exactas (SCHEDULE_EXACT_ALARM).
      // Un recordatorio diario no necesita precisión de segundos: caemos
      // a modo inexacto antes que perder la notificación.
      await schedule(AndroidScheduleMode.inexactAllowWhileIdle);
    }
  }

  ({bool enabled, int hour, int minute}) _readSettings(
    SharedPreferences prefs,
  ) {
    final enabled = prefs.getBool(_enabledKey) ?? true;
    final time = _parseTime(prefs.getString(_timeKey), defaultHour);
    return (enabled: enabled, hour: time.hour, minute: time.minute);
  }

  /// Hora guardada como HH:mm.
  ({int hour, int minute}) _parseTime(String? value, int defaultHour) {
    final parts = value?.split(':') ?? const [];
    return (
      hour: parts.isEmpty ? defaultHour : int.tryParse(parts[0]) ?? defaultHour,
      minute: parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0,
    );
  }

  String _formatTime(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  /// Configuración actual del recordatorio (para la pantalla de Ajustes).
  Future<({bool enabled, int hour, int minute})> getReminderSettings() async {
    return _readSettings(await SharedPreferences.getInstance());
  }

  /// Activa o desactiva el recordatorio. Al activarlo pide el permiso de
  /// notificaciones (Android 13+); si el usuario lo niega devuelve false y
  /// no lo activa, para que el interruptor no mienta.
  Future<bool> setReminderEnabled(bool enabled) async {
    if (enabled && !await _requestPermission()) return false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, enabled);
    await scheduleDailyReminder();
    return true;
  }

  /// false si el usuario negó los avisos.
  Future<bool> _requestPermission() async {
    try {
      final granted = await _notifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
      return granted != false;
    } on PlatformException {
      // "Ya hay un pedido de permiso en curso": no se activa.
      return false;
    }
  }

  Future<void> setReminderTime(int hour, int minute) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_timeKey, _formatTime(hour, minute));
    await scheduleDailyReminder();
  }

  Future<void> _schedule(
    int id,
    String title,
    String body,
    tz.TZDateTime date,
    DateTimeComponents repeat,
    AndroidScheduleMode scheduleMode,
  ) async {
    await _notifications.zonedSchedule(
      id,
      title,
      body,
      date,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'daily_reminder',
          'Daily Reminders',
          channelDescription:
              'Reminds you to register transactions if you haven\'t yet',
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: scheduleMode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: repeat,
    );
  }

  tz.TZDateTime _nextInstanceOfTime(int hour, int minute) {
    final tz.TZDateTime now = tz.TZDateTime.now(tz.local);
    tz.TZDateTime scheduledDate = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (scheduledDate.isBefore(now)) {
      scheduledDate = scheduledDate.add(const Duration(days: 1));
    }
    return scheduledDate;
  }

  Future<void> checkAndNotify() async {
    // This could be called from a background task or on app resume
    final transactions = await TransactionRepository.getTransactionsToday();
    if (transactions.isEmpty) {
      // Send immediate notification if it's evening?
      // Actually, scheduling is better.
    }
  }
}
