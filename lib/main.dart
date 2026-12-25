import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mi_despensa_app/services/auth_service.dart';
import 'package:mi_despensa_app/services/firestore_service.dart';
import 'package:mi_despensa_app/services/reporting_service.dart';
import 'package:mi_despensa_app/services/sharing_service.dart';
import 'package:mi_despensa_app/services/firebase_auth_service.dart';
import 'package:mi_despensa_app/services/firebase_firestore_service.dart';
import 'package:mi_despensa_app/services/firebase_reporting_service.dart';
import 'package:mi_despensa_app/services/firebase_menu_service.dart';
import 'package:mi_despensa_app/services/menu_service.dart';
import 'package:mi_despensa_app/providers/app_config_provider.dart';
import 'package:mi_despensa_app/providers/locale_provider.dart';
import 'package:mi_despensa_app/providers/product_catalog_provider.dart';
import 'package:mi_despensa_app/providers/inventory_management_provider.dart';
import 'package:mi_despensa_app/providers/reporting_provider.dart';
import 'package:mi_despensa_app/providers/theme_provider.dart';
import 'package:mi_despensa_app/screens/auth/email_verification_screen.dart';
import 'package:mi_despensa_app/screens/auth/login_screen.dart';
import 'package:mi_despensa_app/screens/inventory/inventory_list_screen.dart';
import 'package:mi_despensa_app/screens/auth/register_screen.dart';
import 'package:mi_despensa_app/screens/reports/reports_screen.dart';
import 'package:mi_despensa_app/screens/inventory/add_edit_product_screen.dart';
import 'package:mi_despensa_app/screens/inventory/csv_import_screen.dart';
import 'package:mi_despensa_app/screens/operations/operations_hub_screen.dart';
import 'package:mi_despensa_app/screens/settings/settings_screen.dart';
import 'package:mi_despensa_app/screens/settings/locations_screen.dart';
import 'package:mi_despensa_app/screens/settings/areas_screen.dart';
import 'package:mi_despensa_app/screens/settings/categories_screen.dart';
import 'package:mi_despensa_app/screens/settings/suppliers_screen.dart';
import 'package:mi_despensa_app/screens/settings/restaurant_settings_screen.dart';
import 'package:mi_despensa_app/screens/settings/user_management_screen.dart';
import 'package:mi_despensa_app/screens/web/web_dashboard_screen.dart';
import 'package:mi_despensa_app/l10n/app_strings.dart';
import 'package:mi_despensa_app/theme/app_theme.dart';
import 'package:mi_despensa_app/theme/web_theme.dart';
import 'package:mi_despensa_app/widgets/brand_panel.dart';
import 'firebase_options.dart';

void main() async {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      );
    } catch (e) {
      debugPrint("Firebase initialization failed: $e");
    }

    final AuthService authService = FirebaseAuthService();
    final FirestoreService firestoreService = FirebaseFirestoreService();
    final ReportingService reportingService =
        FirebaseReportingService(firestoreService);
    final SharingService sharingService = SharingServiceImpl();

    runApp(
      MultiProvider(
        providers: [
          Provider<AuthService>(create: (_) => authService),
          Provider<FirestoreService>(create: (_) => firestoreService),
          Provider<MenuService>(create: (_) => FirebaseMenuService()),
          Provider<ReportingService>(create: (_) => reportingService),
          Provider<SharingService>(create: (_) => sharingService),
          ChangeNotifierProvider<ThemeProvider>(create: (_) => ThemeProvider()),
          ChangeNotifierProvider<LocaleProvider>(
              create: (_) => LocaleProvider()),
          ChangeNotifierProvider<AppConfigProvider>(
            create: (_) => AppConfigProvider(authService, firestoreService),
          ),
          ChangeNotifierProvider<ProductCatalogProvider>(
            create: (_) => ProductCatalogProvider(firestoreService),
          ),
          ChangeNotifierProvider<InventoryManagementProvider>(
            create: (_) => InventoryManagementProvider(firestoreService),
          ),
          ChangeNotifierProvider<ReportingProvider>(
            create: (_) => ReportingProvider(reportingService),
          ),
        ],
        child: const MyApp(),
      ),
    );
  }, (error, stack) {
    debugPrint("Uncaught error in main: $error");
    debugPrint(stack.toString());
  });
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeProvider = Provider.of<ThemeProvider>(context);
    final localeProvider = Provider.of<LocaleProvider>(context);

    return MaterialApp(
      title: 'Mi Despensa',
      debugShowCheckedModeBanner: false,
      themeMode: themeProvider.themeMode,
      theme: kIsWeb ? WebThemeData.light() : AppTheme.light,
      darkTheme: kIsWeb ? WebThemeData.dark() : AppTheme.dark,
      locale: localeProvider.locale,
      supportedLocales: [
        for (final code in AppStrings.supportedCodes) Locale(code),
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: const AuthGate(),
      routes: {
        '/login': (context) => const AuthGate(),
        '/register': (context) => const RegisterScreen(),
        '/inventory': (context) => const AuthGate(),
        '/add_product': (context) => AddEditProductScreen(
              restaurantId:
                  Provider.of<AppConfigProvider>(context, listen: false)
                          .selectedRestaurant
                          ?.id ??
                      '',
            ),
        '/reports': (context) => const ReportsScreen(),
        '/operations': (context) => const OperationsHubScreen(),
        '/csv_import': (context) => const CsvImportScreen(),
        '/settings': (context) => const SettingsScreen(),
        '/locations': (context) => const LocationsScreen(),
        '/categories': (context) => const CategoriesScreen(),
        '/suppliers': (context) => const SuppliersScreen(),
        '/areas': (context) => const AreasScreen(),
        '/restaurant_settings': (context) => const RestaurantSettingsScreen(),
        '/user_management': (context) => const UserManagementScreen(),
      },
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AppConfigProvider>(
      builder: (context, appConfig, child) {
        if (appConfig.isLoading) {
          return const SplashScreen();
        }

        if (appConfig.currentUser == null) {
          return const LoginScreen();
        }

        if (!appConfig.isEmailVerified) {
          return const EmailVerificationScreen();
        }

        return kIsWeb
            ? const WebDashboardScreen()
            : const InventoryListScreen();
      },
    );
  }
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Para que el dibujo ya esté cuando se levanta la campana del login.
    unawaited(precacheImage(BrandPanel.drawing, context));

    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: Image.asset(
                'assets/icons/app_icon.png',
                width: 92,
                height: 92,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 22),
            Text(
              context.tr('app_name'),
              style: theme.textTheme.titleLarge?.copyWith(fontSize: 26),
            ),
            const SizedBox(height: 6),
            Text(
              context.tr('splash_subtitle'),
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 13),
            ),
            const SizedBox(height: 32),
            const SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
          ],
        ),
      ),
    );
  }
}
