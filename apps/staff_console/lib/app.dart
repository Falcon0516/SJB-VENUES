import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/l10n/app_localizations.dart';
import 'package:staff_console/router/app_router.dart';

class StaffConsoleApp extends ConsumerWidget {
  const StaffConsoleApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(staffRouterProvider);
    final themeMode = ref.watch(staffThemeModeProvider);
    final motionPrefs = ref.watch(staffMotionPreferencesProvider);
    final isDesktop = context.isExpanded;

    return HeritageProvider(
      child: MotionPreferencesScope(
        preferences: motionPrefs,
        child: MaterialApp.router(
          title: 'SJB Venue Hub — Staff Console',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(isDesktop: isDesktop),
          darkTheme: AppTheme.dark(isDesktop: isDesktop),
          themeMode: themeMode,
          routerConfig: router,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
  }
}
