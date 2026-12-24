import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/models/data_models.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/screens/auth/login_screen.dart';
import 'package:mi_despensa_app/screens/auth/register_screen.dart';
import 'package:mi_despensa_app/services/auth_service.dart';
import 'package:mi_despensa_app/widgets/brand_panel.dart';
import 'package:mi_despensa_app/widgets/language_menu.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'services_and_providers_test.dart'
    show FakeAuthService, FakeFirestoreService;

class _LoginAuth extends FakeAuthService {
  final attempts = <(String, String)>[];
  final resets = <String>[];
  Object? error;

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    resets.add(email);
    if (error case final error?) throw error;
  }

  @override
  Future<AppUser> signInWithEmailAndPassword(
      String email, String password) async {
    attempts.add((email, password));
    if (error case final error?) throw error;
    return AppUser(
      uid: 'u',
      email: email,
      role: UserRole.viewer,
      assignedRestaurants: const [],
    );
  }
}

void main() {
  late _LoginAuth auth;
  late AppConfigProvider config;

  Future<void> pumpLogin(
    WidgetTester tester, {
    Size size = const Size(1366, 768),
    String lang = 'es',
  }) async {
    SharedPreferences.setMockInitialValues({'app_language': lang});
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    auth = _LoginAuth();
    config = AppConfigProvider(auth, FakeFirestoreService());
    await tester.pumpWidget(MultiProvider(
      // Cada idioma arranca con sus propios servicios.
      key: UniqueKey(),
      providers: [
        ChangeNotifierProvider.value(value: config),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        Provider<AuthService>.value(value: auth),
      ],
      child: const MaterialApp(home: LoginScreen()),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, String email, String password) async {
    await tester.enterText(find.byType(TextFormField).first, email);
    await tester.enterText(find.byType(TextFormField).last, password);
    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();
  }

  testWidgets('entra con el correo y la contraseña', (tester) async {
    await pumpLogin(tester);
    await fill(tester, 'ana@x.com', 'secreta1');
    expect(auth.attempts, [('ana@x.com', 'secreta1')]);
    expect(config.currentUser?.uid, 'u');
  });

  testWidgets('no intenta entrar con datos inválidos', (tester) async {
    await pumpLogin(tester);
    await fill(tester, 'ana', '');
    expect(auth.attempts, isEmpty);
  });

  testWidgets('muestra el error y deja volver a probar', (tester) async {
    await pumpLogin(tester);
    auth.error = FirebaseAuthException(code: 'wrong-password');
    await fill(tester, 'ana@x.com', 'secreta1');
    expect(find.text('La contraseña es incorrecta.'), findsOneWidget);
    auth.error = null;
    await fill(tester, 'ana@x.com', 'secreta2');
    expect(find.text('La contraseña es incorrecta.'), findsNothing);
    expect(config.currentUser?.uid, 'u');
  });

  group('olvidé mi contraseña', () {
    const notice = 'Si existe una cuenta con ana@x.com, te llegará un correo '
        'para cambiar la contraseña. Revisa también el spam.';

    Future<void> reset(WidgetTester tester, String email) async {
      await tester.enterText(find.byType(TextFormField).first, email);
      await tester.tap(find.text('¿Olvidaste tu contraseña?'));
      await tester.pumpAndSettle();
    }

    testWidgets('avisa igual exista o no la cuenta', (tester) async {
      for (final error in [
        null,
        FirebaseAuthException(code: 'user-not-found'),
      ]) {
        await pumpLogin(tester);
        auth.error = error;
        await reset(tester, ' ana@x.com ');
        expect(auth.resets, ['ana@x.com']);
        expect(find.text(notice), findsOneWidget);
      }
    });

    testWidgets('si falla el envío no dice que salió', (tester) async {
      await pumpLogin(tester);
      auth.error = FirebaseAuthException(code: 'network-request-failed');
      await reset(tester, 'ana@x.com');
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text(notice), findsNothing);
    });

    testWidgets('sin correo no envía nada', (tester) async {
      await pumpLogin(tester);
      await reset(tester, '  ');
      expect(auth.resets, isEmpty);
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });

  testWidgets('el menú cambia el idioma', (tester) async {
    await pumpLogin(tester);
    await tester.tap(find.byType(LanguageMenu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Deutsch'));
    await tester.pumpAndSettle();
    expect(find.text('Passwort vergessen?'), findsOneWidget);
    expect(find.text('Deutsch'), findsOneWidget);
    expect(find.text('Español'), findsNothing);
  });

  testWidgets('abre el registro', (tester) async {
    await pumpLogin(tester);
    await tester.tap(find.text('Crear cuenta nueva'));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);
  });

  testWidgets('la marca va al costado, o arriba si es angosta', (tester) async {
    BrandPanel panel() => tester.widget(find.byType(BrandPanel));
    await pumpLogin(tester);
    expect(panel().compact, isFalse);
    // En una pantalla común entra entero, sin deslizar.
    final scroll = tester.state<ScrollableState>(find
        .descendant(
            of: find.byType(SingleChildScrollView),
            matching: find.byType(Scrollable))
        .first);
    expect(scroll.position.maxScrollExtent, 0);
    await pumpLogin(tester, size: const Size(700, 800));
    expect(panel().compact, isTrue);
  });

  testWidgets('entra en todos los idiomas y tamaños', (tester) async {
    for (final lang in AppStrings.supportedCodes) {
      for (final size in const [
        Size(1366, 768),
        Size(780, 420),
        Size(360, 640),
      ]) {
        await pumpLogin(tester, size: size, lang: lang);
        expect(tester.takeException(), isNull, reason: '$lang $size');
        // El idioma no tapa la tarjeta.
        expect(
          tester
              .getRect(find.byType(LanguageMenu))
              .overlaps(tester.getRect(find.byType(Card))),
          isFalse,
          reason: '$lang $size',
        );
      }
    }
  });
}
