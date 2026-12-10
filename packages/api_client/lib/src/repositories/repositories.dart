import 'package:api_client/src/models/models.dart';
import 'package:core/core.dart';

abstract interface class AuthRepository {
  Future<Result<TokenSessionDto, AppFailure>> signInWithDevProvider({
    required String provider,
    required String identifier,
    RenterType? renterType,
    String? name,
  });

  Future<Result<TokenSessionDto, AppFailure>> exchangeFirebaseToken({
    required String idToken,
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

  Future<Result<TokenSessionDto, AppFailure>> loginRenterWithPassword({
    required String identifier,
    required String password,
  });

  Future<Result<StaffLoginChallengeDto, AppFailure>> loginStaff({
    required String email,
    required String password,
  });

  Future<Result<TokenSessionDto, AppFailure>> verifyStaffTwoFactor({
    required String tempToken,
    required String code,
  });

  Future<Result<TokenSessionDto, AppFailure>> refreshSession(String refreshToken);

  Future<Result<void, AppFailure>> logout({String? refreshToken});

  Future<Result<StaffMeDto, AppFailure>> fetchStaffMe();
}

abstract interface class SettingsRepository {
  Future<Result<PublicSettingsDto, AppFailure>> getPublicSettings();
}

abstract interface class VenuesRepository {
  Future<Result<CursorPage<VenueSummaryDto>, AppFailure>> listVenues({
    String? query,
    String? category,
    int? minCapacity,
    DateTime? date,
    bool instantOnly = false,
  });

  Future<Result<VenueDetailDto, AppFailure>> getVenueBySlug(String slug);
}

abstract interface class AvailabilityRepository {
  Future<Result<List<DayAvailabilityDto>, AppFailure>> getAvailability({
    required String venueId,
    required DateTime fromUtc,
    required DateTime toUtc,
  });
}

abstract interface class PricingRepository {
  Future<Result<PriceQuoteDto, AppFailure>> quote(PriceQuoteRequestDto request);
}

abstract interface class BookingsRepository {
  Future<Result<CursorPage<BookingSummaryDto>, AppFailure>> listMyBookings({
    BookingStatus? status,
  });

  Future<Result<BookingDetailDto, AppFailure>> getBookingDetail(String id);

  Future<Result<BookingDetailDto, AppFailure>> createBooking({
    required String venueId,
    required DateTime startsAtUtc,
    required DateTime endsAtUtc,
    required String eventName,
    required int attendees,
    required String purpose,
    required Map<String, int> addonQuantities,
    required String idempotencyKey,
  });

  Future<Result<CancelEstimateDto, AppFailure>> estimateCancellation(String id);

  Future<Result<BookingDetailDto, AppFailure>> cancelBooking({
    required String id,
    required String reason,
  });
}

abstract interface class CustomiserRepository {
  Future<Result<Map<String, dynamic>, AppFailure>> parseDescription(
    String description,
  );

  Future<Result<List<CustomiserRecommendationDto>, AppFailure>> recommend(
    Map<String, dynamic> answers,
  );
}

abstract interface class FormsRepository {
  Future<Result<FormDefinitionDto, AppFailure>> getPublishedForm(FormKey key);
}

abstract interface class StaffRepository {
  Future<Result<StaffDashboardDto, AppFailure>> getDashboard();

  Future<Result<CursorPage<BookingSummaryDto>, AppFailure>> listStaffQueue({
    BookingStatus? status,
    bool? needsPrincipal,
  });

  Future<Result<BookingDetailDto, AppFailure>> decideBooking({
    required String bookingId,
    required ApprovalDecision decision,
    String? note,
    String? conditions,
    String? reason,
  });
}

abstract interface class MediaRepository {
  Future<Result<MediaUploadTicketDto, AppFailure>> createUploadTicket({
    required String fileName,
    required String contentType,
    required int byteSize,
    required bool isPrivateDocument,
  });
}
