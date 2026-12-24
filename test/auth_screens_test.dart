import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/providers/reporting_provider.dart';
import 'package:mi_despensa_app/screens/auth/email_verification_screen.dart';
import 'package:mi_despensa_app/screens/auth/login_screen.dart';
import 'package:mi_despensa_app/screens/auth/register_screen.dart';
import 'package:mi_despensa_app/services/auth_service.dart';
import 'package:mi_despensa_app/services/firebase_reporting_service.dart';
import 'package:mi_despensa_app/widgets/auth_layout.dart';
import 'package:mi_despensa_app/widgets/brand_panel.dart';
import 'package:mi_despensa_app/widgets/language_menu.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;

class _RegisterAuth extends FakeAuthService {
  final created = <(String, String, String)>[];
  Object? error;

  @override
  Future<AppUser> createUserWithEmailAndPassword(String email, String password,
      String name, UserRole role, List<String> assignedRestaurants) async {
    created.add((name, email, password));
    if (error case final error?) throw error;
    return super.createUserWithEmailAndPassword(
        email, password, name, role, assignedRestaurants);
  }
}

void main() {
  late _RegisterAuth auth;
  late AppConfigProvider config;

  Future<void> pumpScreen(
    WidgetTester tester,
    Widget home, {
    Size size = const Size(1366, 768),
    String lang = 'es',
    bool pendingEmail = false,
    bool settle = true,
  }) async {
    SharedPreferences.setMockInitialValues({'app_language': lang});
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    auth = _RegisterAuth()..emailVerified = !pendingEmail;
    final firestore = FakeFirestoreService();
    config = AppConfigProvider(auth, firestore);
    if (pendingEmail) {
      await config.syncAfterAuth(AppUser(
        uid: 'u',
        email: 'ana@x.com',
        role: UserRole.viewer,
        assignedRestaurants: const [],
      ));
    }
    await tester.pumpWidget(MultiProvider(
      // Cada idioma arranca con sus propios servicios.
      key: UniqueKey(),
      providers: [
        ChangeNotifierProvider.value(value: config),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ChangeNotifierProvider(
            create: (_) => InventoryManagementProvider(firestore)),
        ChangeNotifierProvider(
            create: (_) => ProductCatalogProvider(firestore)),
        ChangeNotifierProvider(
            create: (_) =>
                ReportingProvider(FirebaseReportingService(firestore))),
        Provider<AuthService>.value(value: auth),
      ],
      child: MaterialApp(home: home),
    ));
    if (settle) await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  group('crear cuenta', () {
    Future<void> open(WidgetTester tester) async {
      await pumpScreen(tester, const LoginScreen());
      await tap(tester, 'Crear cuenta nueva');
    }

    Future<void> fill(WidgetTester tester, {String repeat = 'secreta1'}) async {
      final fields = find.byType(TextFormField);
      for (final (index, text)
          in ['Ana', 'ana@x.com', 'secreta1', repeat].indexed) {
        await tester.enterText(fields.at(index), text);
      }
    }

    testWidgets('crea la cuenta y vuelve', (tester) async {
      await open(tester);
      await fill(tester);
      await tap(tester, 'Crear cuenta');
      expect(auth.created, [('Ana', 'ana@x.com', 'secreta1')]);
      expect(config.currentUser?.email, 'ana@x.com');
      expect(find.byType(RegisterScreen), findsNothing);
    });

    testWidgets('Enter en el último campo también la crea', (tester) async {
      await open(tester);
      await fill(tester);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(auth.created, hasLength(1));
    });

    testWidgets('controla que las contraseñas coincidan', (tester) async {
      await open(tester);
      await fill(tester, repeat: 'otra1234');
      await tap(tester, 'Crear cuenta');
      expect(auth.created, isEmpty);
      expect(find.byType(RegisterScreen), findsOneWidget);
    });

    testWidgets('muestra el error y no pierde lo escrito', (tester) async {
      await open(tester);
      auth.error = FirebaseAuthException(code: 'email-already-in-use');
      await fill(tester);
      await tap(tester, 'Crear cuenta');
      expect(find.byIcon(Icons.error_outline), findsOneWidget);
      expect(find.text('ana@x.com'), findsOneWidget);
    });

    testWidgets('cada contraseña se muestra por separado', (tester) async {
      await open(tester);
      await tester.tap(find.byIcon(Icons.visibility_outlined).first);
      await tester.pumpAndSettle();
      expect(
        [
          for (final field in tester.widgetList<TextField>(
              find.byType(TextField, skipOffstage: true)))
            field.obscureText,
        ],
        [false, false, false, true],
      );
    });

    testWidgets('se puede volver al login', (tester) async {
      await open(tester);
      await tap(tester, AppStrings.translate('es', 'already_account'));
      expect(find.byType(RegisterScreen), findsNothing);
      expect(find.text('Entrar'), findsOneWidget);
    });
  });

  group('verificar correo', () {
    Future<void> open(WidgetTester tester) =>
        pumpScreen(tester, const EmailVerificationScreen(), pendingEmail: true);

    testWidgets('dice a qué correo se envió y avisa si falta', (tester) async {
      await open(tester);
      expect(find.text('ana@x.com'), findsOneWidget);
      await tap(tester, 'Ya verifiqué mi correo');
      expect(find.byType(SnackBar), findsOneWidget);
      expect(config.isEmailVerified, isFalse);
      auth.emailVerified = true;
      await tap(tester, 'Ya verifiqué mi correo');
      expect(config.isEmailVerified, isTrue);
    });

    testWidgets('reenviar una vez y esperar para repetir', (tester) async {
      await open(tester);
      await tester.tap(find.text('Reenviar correo de verificación'));
      await tester.pump();
      await tester.pump();
      expect(auth.verificationEmailsSent, 1);
      expect(find.textContaining('(60s)'), findsOneWidget);
      await tester.tap(find.textContaining('(60s)'));
      await tester.pump(const Duration(seconds: 1));
      expect(auth.verificationEmailsSent, 1);
      expect(find.textContaining('(59s)'), findsOneWidget);
      // Cierra la pantalla: corta el reloj.
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('salir cierra la sesión', (tester) async {
      await open(tester);
      await tap(tester, 'Usar otro correo / Cerrar sesión');
      expect(config.currentUser, isNull);
    });
  });

  group('la campana', () {
    final cloche = find.byKey(const ValueKey('cloche'));

    // Sin esperar a que termine, para verla en el medio.
    Future<void> openLogin(WidgetTester tester, {Size? size}) async {
      await pumpScreen(tester, const SizedBox(),
          size: size ?? const Size(1366, 768));
      await pumpScreen(tester, const LoginScreen(),
          size: size ?? const Size(1366, 768), settle: false);
    }

    testWidgets('tapa la tarjeta, se levanta y sale', (tester) async {
      await openLogin(tester);
      expect(cloche, findsOneWidget);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.getRect(cloche).bottom,
          greaterThan(tester.getRect(find.byType(Card)).bottom));
      await tester.pump(const Duration(milliseconds: 840));
      expect(tester.getRect(cloche).bottom, lessThan(40));
      await tester.pumpAndSettle();
      expect(cloche, findsNothing);
    });

    testWidgets('no se repite al cambiar de idioma ni al volver',
        (tester) async {
      await openLogin(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byType(LanguageMenu));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deutsch'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(cloche, findsNothing);
      await tester.pumpAndSettle();
      await tap(tester, AppStrings.translate('de', 'create_account'));
      await tester
          .tap(find.text(AppStrings.translate('de', 'already_account')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(cloche, findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('no sale con las animaciones desactivadas', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      await openLogin(tester);
      expect(cloche, findsNothing);
      expect(find.text('Entrar'), findsOneWidget);
    });

    testWidgets('no sale en una ventana angosta', (tester) async {
      await openLogin(tester, size: const Size(700, 800));
      expect(cloche, findsNothing);
    });
  });

  testWidgets('en oscuro no depende del tema de la consola', (tester) async {
    await pumpScreen(
      tester,
      const AuthLayout(
          title: 'T', subtitle: 'S', dark: true, children: [Text('contenido')]),
    );
    final inside = Theme.of(tester.element(find.text('contenido')));
    expect(inside.brightness, Brightness.dark);
  });

  testWidgets('entran en todos los idiomas y tamaños', (tester) async {
    for (final screen in const [RegisterScreen(), EmailVerificationScreen()]) {
      for (final lang in AppStrings.supportedCodes) {
        for (final size in const [
          Size(1366, 768),
          Size(780, 420),
          Size(360, 640),
        ]) {
          final reason = '$screen $lang $size';
          await pumpScreen(tester, screen,
              size: size, lang: lang, pendingEmail: true);
          expect(tester.takeException(), isNull, reason: reason);
          expect(
            tester.widget<BrandPanel>(find.byType(BrandPanel)).compact,
            size.width < 780,
            reason: reason,
          );
          // El idioma no tapa la tarjeta.
          expect(
            tester
                .getRect(find.byType(LanguageMenu))
                .overlaps(tester.getRect(find.byType(Card))),
            isFalse,
            reason: reason,
          );
        }
      }
    }
  });
}
