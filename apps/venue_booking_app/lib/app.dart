import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:venue_booking_app/bootstrap/app_bootstrap.dart';
import 'package:venue_booking_app/l10n/app_localizations.dart';
import 'package:venue_booking_app/router/app_router.dart';

class VenueBookingApp extends ConsumerWidget {
  const VenueBookingApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(renterRouterProvider);
    final themeMode = ref.watch(themeModeProvider);
    final motionPrefs = ref.watch(motionPreferencesProvider);
    final settings = ref.watch(publicSettingsProvider).valueOrNull;
    final isDesktop = context.isExpanded;
    final branding = settings?.branding;
    final shortName = branding?.shortName?.trim();
    final instName = branding?.institutionName?.trim();
    final appTitle = (shortName != null && shortName.isNotEmpty)
        ? shortName
        : ((instName != null && instName.isNotEmpty)
            ? instName
            : 'SJB Venue Hub');

    return HeritageProvider(
      child: MotionPreferencesScope(
        preferences: motionPrefs,
        child: MaterialApp.router(
          title: appTitle,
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
          builder: (context, child) {
            final navProgressController =
                ref.watch(topNavProgressControllerProvider);
            final body = (settings?.maintenanceMode ?? false)
                ? Column(
                    children: [
                      const OfflineBanner(
                        message:
                            'Scheduled maintenance is underway. Browsing and saved passes remain available.',
                      ),
                      Expanded(child: child ?? const SizedBox.shrink()),
                    ],
                  )
                : (child ?? const SizedBox.shrink());
            return Stack(
              children: [
                body,
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: SafeArea(
                      bottom: false,
                      child: TopNavProgressHairline(
                        controller: navProgressController,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
