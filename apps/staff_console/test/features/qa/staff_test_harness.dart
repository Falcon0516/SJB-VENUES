import 'dart:io';
import 'dart:ui' as ui;

import 'package:api_client/api_client.dart';
import 'package:auth/auth.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';

class StubAuthController extends AuthController {
  StubAuthController(this._initial);

  final AuthState _initial;

  @override
  AuthState build() => _initial;
}

AuthState buildStaffAuthState({
  required String id,
  required String name,
  required String email,
  required List<String> roles,
  required List<String> permissions,
  Map<String, bool> navigation = const <String, bool>{},
}) {
  return AuthState(
    status: AuthStatus.authenticated,
    user: AuthUserDto(
      id: id,
      name: name,
      email: email,
      phone: '+918028612445',
      roleType: UserRoleType.staff,
      isVerified: true,
      locale: 'en',
    ),
    staffMe: StaffMeDto(
      user: AuthUserDto(
        id: id,
        name: name,
        email: email,
        phone: '+918028612445',
        roleType: UserRoleType.staff,
        isVerified: true,
        locale: 'en',
      ),
      roles: roles,
      permissions: permissions,
      navigation: navigation,
    ),
  );
}

AuthState superAdminAuthState() => buildStaffAuthState(
      id: 'usr-staff-superadmin',
      name: 'Ramesh Rao',
      email: 'superadmin@sjbit.local',
      roles: const ['super_admin'],
      permissions: PermissionCode.all,
      navigation: const {
        'home': true,
        'requests': true,
        'calendar': true,
        'reports': true,
        'venues': true,
        'content': true,
        'payments': true,
        'users': true,
        'setup': true,
      },
    );

AuthState administrationAuthState() => buildStaffAuthState(
      id: 'usr-staff-admin',
      name: 'Meenakshi Sundaram',
      email: 'admin@sjbit.local',
      roles: const ['administration'],
      permissions: const [
        PermissionCode.bookingsView,
        PermissionCode.bookingsApprove,
        PermissionCode.venuesView,
        PermissionCode.venuesEdit,
        PermissionCode.venuesBookingMode,
        PermissionCode.catalogEdit,
        PermissionCode.pricingEdit,
        PermissionCode.formsEdit,
        PermissionCode.contentEdit,
        PermissionCode.brandingEdit,
        PermissionCode.reportsView,
        PermissionCode.usersView,
      ],
      navigation: const {
        'home': true,
        'requests': true,
        'calendar': true,
        'reports': true,
        'venues': true,
        'content': true,
        'payments': true,
        'users': true,
        'setup': false,
      },
    );

AuthState principalAuthState() => buildStaffAuthState(
      id: 'usr-staff-principal',
      name: 'Dr. Puttaraju K.',
      email: 'principal@sjbit.local',
      roles: const ['principal'],
      permissions: const [
        PermissionCode.bookingsView,
        PermissionCode.bookingsApprove,
        PermissionCode.bookingsOverride,
        PermissionCode.priorityReserve,
        PermissionCode.reportsView,
        PermissionCode.reportsExecutive,
        PermissionCode.venuesView,
        PermissionCode.auditView,
      ],
      navigation: const {
        'home': true,
        'requests': true,
        'calendar': true,
        'reports': true,
        'venues': false,
        'content': false,
        'payments': false,
        'users': false,
        'setup': false,
      },
    );

AuthState financeAuthState() => buildStaffAuthState(
      id: 'usr-staff-finance',
      name: 'Kavitha Deshmukh',
      email: 'finance@sjbit.local',
      roles: const ['finance'],
      permissions: const [
        PermissionCode.bookingsView,
        PermissionCode.reportsView,
        PermissionCode.paymentsView,
        PermissionCode.paymentsRefund,
        PermissionCode.depositsRelease,
        PermissionCode.invoicesView,
      ],
    );

AuthState coordinatorAuthState() => buildStaffAuthState(
      id: 'usr-staff-coordinator',
      name: 'Suresh Gowda',
      email: 'coordinator@sjbit.local',
      roles: const ['venue_coordinator'],
      permissions: const [
        PermissionCode.bookingsView,
        PermissionCode.venuesView,
      ],
    );

bool _fontsLoaded = false;

Future<void> ensureDesignSystemTestFontsLoaded() async {
  if (_fontsLoaded) return;
  _fontsLoaded = true;

  final baseCandidates = [
    Directory('../../packages/design_system/assets/fonts'),
    Directory('packages/design_system/assets/fonts'),
  ];
  Directory? fontDir;
  for (final dir in baseCandidates) {
    if (dir.existsSync()) {
      fontDir = dir;
      break;
    }
  }
  if (fontDir == null) return;

  Future<void> loadFontFamily(String family, List<String> files) async {
    final loader = FontLoader(family);
    var added = false;
    for (final fileName in files) {
      final f = File('${fontDir!.path}/$fileName');
      if (f.existsSync()) {
        final bytes = f.readAsBytesSync();
        loader.addFont(Future.value(ByteData.view(bytes.buffer)));
        added = true;
      }
    }
    if (added) {
      await loader.load();
    }
  }

  await loadFontFamily('Fraunces', ['Fraunces-Variable.ttf']);
  await loadFontFamily('Inter', [
    'Inter-Regular.ttf',
    'Inter-Medium.ttf',
    'Inter-SemiBold.ttf',
    'Inter-Bold.ttf',
    'Inter-Italic.ttf',
  ]);
}

Future<ProviderContainer> pumpStaffScreen(
  WidgetTester tester, {
  required Widget child,
  required AuthState authState,
  Size viewport = const Size(1280, 960),
  ThemeMode themeMode = ThemeMode.light,
  double textScale = 1.0,
  GlobalKey? boundaryKey,
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();

  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view
      ..resetPhysicalSize()
      ..resetDevicePixelRatio();
  });

  final container = ProviderContainer(
    overrides: [
      appEnvProvider.overrideWithValue(
        const AppEnv(
          environment: AppEnvMode.local,
          authMode: AuthMode.dev,
          apiBaseUrl: 'http://localhost:8000/api/v1',
          useFakeApi: true,
        ),
      ),
      staffSharedPreferencesProvider.overrideWithValue(prefs),
      tokenStorageProvider.overrideWithValue(MemoryTokenStorage()),
      authControllerProvider.overrideWith(() => StubAuthController(authState)),
    ],
  );
  addTearDown(container.dispose);

  final app = MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(isDesktop: viewport.width >= 900),
    darkTheme: AppTheme.dark(isDesktop: viewport.width >= 900),
    themeMode: themeMode,
    builder: (context, widget) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
      ),
      child: widget ?? const SizedBox.shrink(),
    ),
    home: Scaffold(body: child),
  );

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: boundaryKey == null
          ? app
          : RepaintBoundary(key: boundaryKey, child: app),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Directory resolveQaScreensDirectory() {
  final candidates = [
    Directory('../../docs/qa/screens'),
    Directory('docs/qa/screens'),
  ];
  for (final d in candidates) {
    if (d.parent.parent.existsSync()) {
      d.createSync(recursive: true);
      return d;
    }
  }
  final fallback = Directory('../../docs/qa/screens')..createSync(recursive: true);
  return fallback;
}

Future<File> captureBoundaryPng(
  WidgetTester tester, {
  required GlobalKey boundaryKey,
  required String filename,
}) async {
  final outDir = resolveQaScreensDirectory();
  final target = File('${outDir.path}/$filename');
  await tester.runAsync(() async {
    final renderObject = boundaryKey.currentContext?.findRenderObject()
        as RenderRepaintBoundary?;
    if (renderObject == null) {
      throw StateError('RepaintBoundary not mounted for $filename');
    }
    final image = await renderObject.toImage();
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) {
      throw StateError('Failed encoding PNG for $filename');
    }
    target.writeAsBytesSync(byteData.buffer.asUint8List());
  });
  return target;
}
