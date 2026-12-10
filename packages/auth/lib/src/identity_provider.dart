import 'package:api_client/api_client.dart';
import 'package:core/core.dart';

/// Abstraction hiding Firebase/Google SDKs behind a testable interface so apps run locally
/// without external Firebase configuration.
abstract interface class IdentityProvider {
  Future<Result<TokenSessionDto, AppFailure>> signInWithGoogle({
    required String emailHint,
    RenterType? renterType,
    String? name,
  });

  Future<Result<void, AppFailure>> requestEmailOtp(String email);

  Future<Result<TokenSessionDto, AppFailure>> verifyEmailOtp({
    required String email,
    required String code,
    String? name,
    RenterType renterType = RenterType.externalIndividual,
  });

  Future<Result<void, AppFailure>> requestPhoneOtp(String phone);

  Future<Result<TokenSessionDto, AppFailure>> verifyPhoneOtp({
    required String phone,
    required String code,
    String? name,
    RenterType renterType = RenterType.externalIndividual,
  });

  Future<void> signOut();
}

/// Local development identity adapter using backend dev endpoints or FakeApi.
class DevIdentityProvider implements IdentityProvider {
  const DevIdentityProvider(this._authRepository);

  final AuthRepository _authRepository;

  @override
  Future<Result<TokenSessionDto, AppFailure>> signInWithGoogle({
    required String emailHint,
    RenterType? renterType,
    String? name,
  }) {
    return _authRepository.signInWithDevProvider(
      provider: 'google',
      identifier: emailHint,
      renterType: renterType,
      name: name,
    );
  }

  @override
  Future<Result<void, AppFailure>> requestEmailOtp(String email) =>
      _authRepository.requestEmailOtp(email);

  @override
  Future<Result<TokenSessionDto, AppFailure>> verifyEmailOtp({
    required String email,
    required String code,
    String? name,
    RenterType renterType = RenterType.externalIndividual,
  }) =>
      _authRepository.verifyEmailOtp(
        email: email,
        code: code,
        name: name,
        renterType: renterType,
      );

  @override
  Future<Result<void, AppFailure>> requestPhoneOtp(String phone) =>
      _authRepository.requestPhoneOtp(phone);

  @override
  Future<Result<TokenSessionDto, AppFailure>> verifyPhoneOtp({
    required String phone,
    required String code,
    String? name,
    RenterType renterType = RenterType.externalIndividual,
  }) =>
      _authRepository.verifyPhoneOtp(
        phone: phone,
        code: code,
        name: name,
        renterType: renterType,
      );

  @override
  Future<void> signOut() async {}
}
