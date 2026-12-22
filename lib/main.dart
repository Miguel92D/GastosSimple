import 'dart:ui';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:gastos_simple/core/i18n/app_locale_controller.dart';
import 'package:provider/provider.dart';
import 'package:flutter/material.dart';
import 'firebase_options.dart';
import 'services/theme_service.dart';
import 'services/security_service.dart';
import 'services/purchase_service.dart';
import 'services/error_service.dart';
import 'services/notification_service.dart';
import 'services/currency_service.dart';
import 'services/pro_service.dart';

import 'core/router/app_router.dart';
import 'core/ui/app_colors.dart';
import 'core/state/month_controller.dart';
import 'core/router/navigation_service.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/state/app_state.dart';
import 'core/ui/error_guard.dart';
import 'features/transactions/screens/quick_entry_screen.dart';
import 'core/ui/app_theme.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'features/settings/screens/pin_screen.dart';
import 'features/challenge/controllers/challenge_controller.dart';
import 'features/settings/screens/consent_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Los reportes de fallos son opcionales: si Firebase no arranca, la app
  // (que guarda todo en el teléfono) tiene que abrir igual. Antes un error
  // acá dejaba la pantalla en blanco para siempre.
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
  } catch (e) {
    debugPrint('Firebase no arrancó: $e');
  }

  await initializeDateFormatting('es', null);
  await initializeDateFormatting('en', null);

  await CurrencyService.instance.loadCurrency();
  await AppState.instance.loadProEntitlement();
  await AppState.instance.loadConsent();

  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Builder(
      builder: (context) =>
          ErrorService.instance.getErrorWidget(context, details),
    );
  };

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: AppLocaleController.instance),
        ChangeNotifierProvider.value(value: AppState.instance),
        ChangeNotifierProvider.value(value: ThemeService.instance),
        ChangeNotifierProvider.value(value: SecurityService.instance),
        ChangeNotifierProvider.value(value: CurrencyService.instance),
        ChangeNotifierProvider.value(value: ProService.instance),
        ChangeNotifierProvider.value(value: MonthController.instance),
      ],
      child: const ErrorGuard(child: GastosSimpleApp()),
    ),
  );
}

class GastosSimpleApp extends StatefulWidget {
  const GastosSimpleApp({super.key});

  @override
  State<GastosSimpleApp> createState() => _GastosSimpleAppState();
}

class _GastosSimpleAppState extends State<GastosSimpleApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeServices();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      SecurityService.instance.lock();
    } else if (state == AppLifecycleState.resumed) {
      _checkSecurityOnResume();
      // Android deja la app viva en segundo plano: al volver se pregunta de
      // nuevo si la compra de PRO sigue vigente (D-027).
      PurchaseService.instance.refreshOwnershipIfPro();
      ChallengeController.instance.refreshReminder();
    }
  }

  void _checkSecurityOnResume() async {
    final security = SecurityService.instance;
    final securityEnabled = security.isPinActive || security.isBiometricActive;

    // Si la pantalla de PIN ya está visible no se apila otra encima
    // (cada ciclo background/foreground hacía un push adicional).
    if (securityEnabled &&
        !security.isUnlocked &&
        !security.isPinPromptVisible) {
      NavigationService.navigate("/pin");
    }
  }

  Future<void> _initializeServices() async {
    try {
      // El recordatorio diario solo puede programarse cuando el plugin de
      // notificaciones ya terminó su init, por eso va en secuencia.
      await Future.wait([
        NotificationService.instance.init().then((_) async {
          await NotificationService.instance.scheduleDailyReminder();
          await ChallengeController.instance.refreshReminder();
        }),
        PurchaseService.instance.init(),
      ]);
    } catch (e) {
      debugPrint('Error initializing services: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final localeString = context.watch<AppLocaleController>().locale;

    return MaterialApp(
      title: r'$imple',
      navigatorKey: NavigationService.navigatorKey,
      debugShowCheckedModeBanner: false,
      locale: Locale(localeString),
      supportedLocales: const [Locale('es'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeMode: ThemeMode.dark,
      theme: AppTheme.brandTheme,
      darkTheme: AppTheme.brandTheme,
      home: const InitialGuard(),
      onGenerateRoute: AppRouter.generateRoute,
    );
  }
}

class InitialGuard extends StatelessWidget {
  const InitialGuard({super.key});

  @override
  Widget build(BuildContext context) {
    // Escuchamos los cambios en el servicio de seguridad
    final security = context.watch<SecurityService>();
    final appState = context.watch<AppState>();

    // Primera apertura: consentimiento de reportes de fallos (Crashlytics
    // arranca apagado hasta que el usuario responda).
    if (!appState.hasConsented) {
      return const ConsentScreen();
    }

    // Mientras se cargan los ajustes (PIN, biométricos) del almacenamiento seguro
    if (!security.isInitialized) {
      return const Scaffold(
        backgroundColor: AppColors.darkBackground,
        body: Center(
          child: CircularProgressIndicator(color: AppColors.primaryPurple),
        ),
      );
    }

    final bool securityEnabled =
        security.isPinActive || security.isBiometricActive;

    // Si la seguridad está activa y el app está bloqueada, mostramos la pantalla de PIN
    // como contenido principal (esto evita saltos de navegación y race conditions)
    if (securityEnabled && !security.isUnlocked) {
      return const PinScreen();
    }

    // Si no hay seguridad o ya está desbloqueado, entramos a la app
    return const QuickEntryScreen();
  }
}
