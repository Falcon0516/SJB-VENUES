import 'dart:typed_data';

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

  Future<Result<GoogleOAuthConfigDto, AppFailure>> getGoogleOAuthConfig();

  Future<Result<TokenSessionDto, AppFailure>> exchangeGoogleToken({
    String? idToken,
    String? accessToken,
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

  Future<Result<TokenSessionDto, AppFailure>> refreshSession(
    String refreshToken, {
    String? appScope,
  });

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
    List<String>? documentIds,
    String? layout,
    String? eventType,
    String? billingName,
    String? billingGstin,
    String? billingStateCode,
    String? organiserNotes,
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

  Future<Result<CustomiserAskResponseDto, AppFailure>> askConcierge(
    String query, {
    List<Map<String, String>> history = const [],
    String? confirmedIntent,
  });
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

abstract interface class StaffAiRepository {
  Future<Result<StaffAiAskResponseDto, AppFailure>> ask({
    required String query,
    DateTime? date,
    String? month,
    String? venueId,
    String? bookingId,
    String? userId,
    List<Map<String, String>> history = const [],
  });

  Future<Result<StaffAiSummarizeResponseDto, AppFailure>> summarize({
    required String scope,
    DateTime? date,
    String? month,
    String? venueId,
  });
}

abstract interface class MediaRepository {
  Future<Result<MediaUploadTicketDto, AppFailure>> createUploadTicket({
    required String fileName,
    required String contentType,
    required int byteSize,
    required bool isPrivateDocument,
    String? purpose,
  });

  Future<Result<UploadedUserMediaDto, AppFailure>> uploadAdminMediaMultipart({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    String purpose = 'venue_photo',
    void Function(double progress)? onProgress,
  });
}

abstract interface class ProfileRepository {
  Future<Result<UserProfileDto, AppFailure>> getProfile();

  Future<Result<UserProfileDto, AppFailure>> updateProfile({
    String? name,
    String? email,
    String? phone,
    RenterType? renterType,
    String? organisationName,
    String? profession,
    String? organisationDescription,
    String? gstin,
    String? billingStateCode,
    String? billingStateName,
    String? billingAddress,
    String? photoUrl,
    String? bannerUrl,
    String? locale,
    Map<String, dynamic>? extra,
  });

  Future<Result<UploadedUserMediaDto, AppFailure>> uploadProfileMedia({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    String purpose = 'profile_photo',
    void Function(double progress)? onProgress,
  });

  Future<Result<DocumentRecordDto, AppFailure>> uploadDocument({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    DocumentKind kind = DocumentKind.other,
    String? bookingId,
    void Function(double progress)? onProgress,
  });

  Future<Result<List<DocumentRecordDto>, AppFailure>> listDocuments();

  Future<Result<void, AppFailure>> deleteDocument(String documentId);

  String documentDownloadUrl(String documentId);

  String bookingInvoicePdfUrl(String bookingId, {String? kind});

  Future<Result<Uint8List, AppFailure>> downloadDocumentBytes(
    String documentId,
  );

  Future<Result<Uint8List, AppFailure>> downloadBookingInvoicePdf(
    String bookingId, {
    String? kind,
  });
}

abstract interface class AdminApi {
  Future<Result<AdminVenueRecordDto, AppFailure>> createVenue(
    AdminVenueCreateDto request,
  );
}
