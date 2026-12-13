import 'package:auth/src/auth_state.dart';
import 'package:go_router/go_router.dart';

/// Declarative go_router redirect guards for renter and staff consoles.
abstract final class AuthRouteGuards {
  static String? requiresAuth(
    AuthState auth,
    GoRouterState state, {
    String loginPath = '/login',
  }) {
    if (!auth.isSignedIn) {
      final from = Uri.encodeComponent(state.uri.toString());
      return '$loginPath?from=$from';
    }
    return null;
  }

  static String? requiresRenter(
    AuthState auth,
    GoRouterState state, {
    String loginPath = '/login',
    bool isLoginRequired = false,
  }) {
    if (auth.isSignedIn && !auth.isRenter) {
      return loginPath;
    }
    if (isLoginRequired && !auth.isSignedIn) {
      final from = Uri.encodeComponent(state.uri.toString());
      return '$loginPath?from=$from';
    }
    return null;
  }

  static String? requiresStaff(
    AuthState auth,
    GoRouterState state, {
    String loginPath = '/login',
  }) {
    if (!auth.isStaff) {
      final from = Uri.encodeComponent(state.uri.toString());
      return '$loginPath?from=$from';
    }
    return null;
  }

  static String? requiresPermission(
    AuthState auth,
    GoRouterState state,
    String permission, {
    String loginPath = '/login',
    String forbiddenPath = '/forbidden',
  }) {
    final staffRedirect = requiresStaff(auth, state, loginPath: loginPath);
    if (staffRedirect != null) return staffRedirect;
    if (!auth.hasPermission(permission)) return forbiddenPath;
    return null;
  }

  static String? requiresAnyPermission(
    AuthState auth,
    GoRouterState state,
    List<String> permissions, {
    String loginPath = '/login',
    String forbiddenPath = '/forbidden',
  }) {
    final staffRedirect = requiresStaff(auth, state, loginPath: loginPath);
    if (staffRedirect != null) return staffRedirect;
    if (!auth.hasAnyPermission(permissions)) return forbiddenPath;
    return null;
  }
}
