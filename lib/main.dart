import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/constants/app_constants.dart';
import 'dependency_injection.dart';
import 'presentation/components/components.dart';
import 'presentation/pages/pages.dart';
import 'presentation/providers/auth_provider.dart';
import 'presentation/providers/theme_provider.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: DependencyInjection.providers,
      child: Consumer<ThemeProvider>(
        builder: (context, theme, _) => MaterialApp(
          debugShowCheckedModeBanner: false,
          title: AppConstants.appName,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: theme.mode,
          builder: (context, child) => AppSystemBarSpace(child: AppConnectionBanner(child: child!)),
          home: const bool.fromEnvironment('GALLERY')
              ? const ComponentGalleryPage()
              : const AppWrapper(),
        ),
      ),
    );
  }
}

class AppWrapper extends StatefulWidget {
  const AppWrapper({super.key});

  @override
  State<AppWrapper> createState() => _AppWrapperState();
}

class _AppWrapperState extends State<AppWrapper> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AuthProvider>().checkAuthStatus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = context.watch<AuthProvider>().status;

    // Cada pantalla grande entra con un fundido; el login conserva su estado
    // mientras cambia entre "cargando", "sin sesión" y "error".
    final (key, page) = switch (status) {
      AuthStatus.authenticated => ('shell', const MainShellPage() as Widget),
      AuthStatus.initial => ('loading', const AppLoadingScreen()),
      AuthStatus.contextError => ('error', const SessionErrorPage()),
      AuthStatus.loading ||
      AuthStatus.unauthenticated ||
      AuthStatus.error => ('login', const LoginPage()),
    };
    // 150 ms: entre el login y la app no hay por qué hacer esperar más.
    return AppFadeSwitcher(
      duration: const Duration(milliseconds: 150),
      child: KeyedSubtree(key: ValueKey(key), child: page),
    );
  }
}
