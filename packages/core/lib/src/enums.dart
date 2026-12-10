/// Canonical enumerations, permissions, settings keys, and error codes
/// mirroring `docs/contracts/` and `backend/app/core/enums.py`.
library;

enum AppEnvMode {
  local('local'),
  staging('staging'),
  production('production');

  const AppEnvMode(this.wireValue);
  final String wireValue;

  static AppEnvMode fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => AppEnvMode.local,
      );
}

enum AuthMode {
  dev('dev'),
  firebase('firebase');

  const AuthMode(this.wireValue);
  final String wireValue;

  static AuthMode fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => AuthMode.dev,
      );
}

enum UserRoleType {
  renter('renter'),
  staff('staff');

  const UserRoleType(this.wireValue);
  final String wireValue;

  static UserRoleType fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => UserRoleType.renter,
      );
}

enum RenterType {
  externalOrganisation('external_organisation'),
  externalIndividual('external_individual');

  const RenterType(this.wireValue);
  final String wireValue;

  static RenterType fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => RenterType.externalIndividual,
      );
}

enum RenterCategory {
  externalOrganisation('external_organisation'),
  externalIndividual('external_individual'),
  internal('internal');

  const RenterCategory(this.wireValue);
  final String wireValue;

  static RenterCategory fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => RenterCategory.externalIndividual,
      );
}

enum AuthProviderKind {
  firebaseGoogle('firebase_google'),
  firebasePhone('firebase_phone'),
  emailOtp('email_otp'),
  phoneOtp('phone_otp'),
  password('password');

  const AuthProviderKind(this.wireValue);
  final String wireValue;

  static AuthProviderKind fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => AuthProviderKind.emailOtp,
      );
}

enum StaffRoleName {
  superAdmin('super_admin'),
  administration('administration'),
  principal('principal'),
  venueCoordinator('venue_coordinator'),
  finance('finance');

  const StaffRoleName(this.wireValue);
  final String wireValue;

  static StaffRoleName fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => StaffRoleName.administration,
      );
}

/// Canonical 36 RBAC permission strings from `docs/contracts/permissions.md`.
abstract final class PermissionCode {
  static const String bookingsView = 'bookings.view';
  static const String bookingsApprove = 'bookings.approve';
  static const String bookingsOverride = 'bookings.override';
  static const String bookingsInternalCreate = 'bookings.internal_create';
  static const String bookingsCancel = 'bookings.cancel';
  static const String priorityReserve = 'priority.reserve';

  static const String venuesView = 'venues.view';
  static const String venuesEdit = 'venues.edit';
  static const String venuesBookingMode = 'venues.booking_mode';

  static const String catalogEdit = 'catalog.edit';
  static const String pricingEdit = 'pricing.edit';
  static const String contentEdit = 'content.edit';
  static const String formsEdit = 'forms.edit';
  static const String notificationsEdit = 'notifications.edit';
  static const String contactEdit = 'contact.edit';
  static const String brandingEdit = 'branding.edit';

  static const String paymentsView = 'payments.view';
  static const String paymentsRefund = 'payments.refund';
  static const String depositsRelease = 'deposits.release';
  static const String invoicesView = 'invoices.view';
  static const String invoicesReissue = 'invoices.reissue';

  static const String usersView = 'users.view';
  static const String usersManage = 'users.manage';
  static const String rolesManage = 'roles.manage';
  static const String auditView = 'audit.view';

  static const String reportsView = 'reports.view';
  static const String reportsExecutive = 'reports.executive';

  static const String configEscalation = 'config.escalation';
  static const String configApprovalWorkflows = 'config.approval_workflows';
  static const String configCancellation = 'config.cancellation';
  static const String configDeposit = 'config.deposit';
  static const String configTaxInvoice = 'config.tax_invoice';
  static const String configIntegrations = 'config.integrations';
  static const String configAi = 'config.ai';
  static const String configFlags = 'config.flags';
  static const String settingsEdit = 'settings.edit';

  static const List<String> all = [
    bookingsView,
    bookingsApprove,
    bookingsOverride,
    bookingsInternalCreate,
    bookingsCancel,
    priorityReserve,
    venuesView,
    venuesEdit,
    venuesBookingMode,
    catalogEdit,
    pricingEdit,
    contentEdit,
    formsEdit,
    notificationsEdit,
    contactEdit,
    brandingEdit,
    paymentsView,
    paymentsRefund,
    depositsRelease,
    invoicesView,
    invoicesReissue,
    usersView,
    usersManage,
    rolesManage,
    auditView,
    reportsView,
    reportsExecutive,
    configEscalation,
    configApprovalWorkflows,
    configCancellation,
    configDeposit,
    configTaxInvoice,
    configIntegrations,
    configAi,
    configFlags,
    settingsEdit,
  ];
}

/// Canonical settings keys from `docs/contracts/settings_keys.md`.
abstract final class SettingKey {
  static const String bookingAdvanceWindowDays = 'booking.advance_window_days';
  static const String bookingMinLeadHours = 'booking.min_lead_hours';
  static const String bookingMaxDurationHours = 'booking.max_duration_hours';
  static const String bookingHoldMinutes = 'booking.hold_minutes';
  static const String bookingPaymentDeadlineHours =
      'booking.payment_deadline_hours';
  static const String bookingDefaultBufferMinutes =
      'booking.default_buffer_minutes';
  static const String bookingOperatingHoursDefault =
      'booking.operating_hours_default';
  static const String bookingDefaultApprovalPolicyId =
      'booking.default_approval_policy_id';
  static const String cancellationTiers = 'cancellation.tiers';
  static const String depositPolicy = 'deposit.policy';
  static const String taxConfig = 'tax.config';
  static const String invoiceNumbering = 'invoice.numbering';
  static const String contactAdmin = 'contact.admin';
  static const String branding = 'branding';
  static const String aiEnabled = 'ai.enabled';
  static const String aiWeights = 'ai.weights';
  static const String aiMonthlyBudgetPaise = 'ai.monthly_budget_paise';
  static const String notificationsChannelsPerEvent =
      'notifications.channels_per_event';
  static const String flagAiCustomiserEnabled = 'flags.ai_customiser_enabled';
  static const String flagInstantBookingEnabled =
      'flags.instant_booking_enabled';
  static const String flagReviewsEnabled = 'flags.reviews_enabled';
  static const String flagRescheduleEnabled = 'flags.reschedule_enabled';
  static const String flagCallbackRequestsEnabled =
      'flags.callback_requests_enabled';
  static const String flagMaintenanceMode = 'flags.maintenance_mode';
}

enum VenueStatus {
  active('active'),
  hidden('hidden'),
  maintenance('maintenance');

  const VenueStatus(this.wireValue);
  final String wireValue;

  static VenueStatus fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => VenueStatus.active,
      );
}

enum BookingMode {
  request('request'),
  instant('instant');

  const BookingMode(this.wireValue);
  final String wireValue;

  static BookingMode fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => BookingMode.request,
      );
}

enum MediaKind {
  photo('photo'),
  video('video'),
  tour360('360'),
  floorplan('floorplan');

  const MediaKind(this.wireValue);
  final String wireValue;

  static MediaKind fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => MediaKind.photo,
      );
}

enum AddonUnit {
  piece('piece'),
  hour('hour'),
  event('event');

  const AddonUnit(this.wireValue);
  final String wireValue;

  static AddonUnit fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => AddonUnit.piece,
      );
}

enum BlockReason {
  maintenance('maintenance'),
  institute('institute'),
  exam('exam'),
  holiday('holiday'),
  priorityReservation('priority_reservation');

  const BlockReason(this.wireValue);
  final String wireValue;

  static BlockReason fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => BlockReason.maintenance,
      );
}

enum BookingStatus {
  draft('draft'),
  requested('requested'),
  underReview('under_review'),
  needsChanges('needs_changes'),
  approved('approved'),
  paymentPending('payment_pending'),
  confirmed('confirmed'),
  completed('completed'),
  rejected('rejected'),
  expired('expired'),
  cancelled('cancelled');

  const BookingStatus(this.wireValue);
  final String wireValue;

  bool get isSlotBlocking => const {
        BookingStatus.requested,
        BookingStatus.underReview,
        BookingStatus.needsChanges,
        BookingStatus.approved,
        BookingStatus.paymentPending,
        BookingStatus.confirmed,
      }.contains(this);

  bool get isTerminal => const {
        BookingStatus.completed,
        BookingStatus.rejected,
        BookingStatus.expired,
        BookingStatus.cancelled,
      }.contains(this);

  static BookingStatus fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => BookingStatus.draft,
      );
}

enum ApprovalPolicyMode {
  anyOne('any_one'),
  sequential('sequential'),
  allRequired('all_required');

  const ApprovalPolicyMode(this.wireValue);
  final String wireValue;

  static ApprovalPolicyMode fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => ApprovalPolicyMode.anyOne,
      );
}

enum ApprovalDecision {
  approve('approve'),
  approveWithConditions('approve_with_conditions'),
  requestChanges('request_changes'),
  reject('reject'),
  forward('forward');

  const ApprovalDecision(this.wireValue);
  final String wireValue;

  static ApprovalDecision fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => ApprovalDecision.approve,
      );
}

enum EscalationMatchMode {
  all('all'),
  any('any');

  const EscalationMatchMode(this.wireValue);
  final String wireValue;

  static EscalationMatchMode fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => EscalationMatchMode.all,
      );
}

enum EscalationOperator {
  eq('eq'),
  neq('neq'),
  inList('in'),
  notIn('not_in'),
  gt('gt'),
  gte('gte'),
  lt('lt'),
  lte('lte'),
  between('between');

  const EscalationOperator(this.wireValue);
  final String wireValue;

  static EscalationOperator fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => EscalationOperator.eq,
      );
}

enum EscalationField {
  venueId('venue_id'),
  venueTag('venue_tag'),
  renterType('renter_type'),
  attendees('attendees'),
  durationHours('duration_hours'),
  durationDays('duration_days'),
  totalPaise('total_paise'),
  addonsTotalPaise('addons_total_paise'),
  daysAhead('days_ahead'),
  isWeekend('is_weekend'),
  eventType('event_type');

  const EscalationField(this.wireValue);
  final String wireValue;

  static EscalationField fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => EscalationField.venueId,
      );
}

enum BookingEventType {
  created('created'),
  submitted('submitted'),
  openedForReview('opened_for_review'),
  approved('approved'),
  approvedWithConditions('approved_with_conditions'),
  changesRequested('changes_requested'),
  resubmitted('resubmitted'),
  rejected('rejected'),
  forwarded('forwarded'),
  paymentInitiated('payment_initiated'),
  paymentCaptured('payment_captured'),
  paymentFailed('payment_failed'),
  confirmed('confirmed'),
  completed('completed'),
  expired('expired'),
  cancelled('cancelled'),
  rescheduled('rescheduled'),
  noteAdded('note_added'),
  callLogged('call_logged'),
  callbackRequested('callback_requested'),
  priorityAffected('priority_affected'),
  depositReleased('deposit_released'),
  refundIssued('refund_issued');

  const BookingEventType(this.wireValue);
  final String wireValue;

  static BookingEventType fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => BookingEventType.created,
      );
}

enum PaymentStatus {
  created('created'),
  authorized('authorized'),
  captured('captured'),
  failed('failed'),
  refunded('refunded'),
  partiallyRefunded('partially_refunded');

  const PaymentStatus(this.wireValue);
  final String wireValue;

  static PaymentStatus fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => PaymentStatus.created,
      );
}

enum PaymentMethodKind {
  upi('upi'),
  card('card'),
  netbanking('netbanking'),
  wallet('wallet'),
  mock('mock'),
  other('other');

  const PaymentMethodKind(this.wireValue);
  final String wireValue;

  static PaymentMethodKind fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => PaymentMethodKind.other,
      );
}

enum DepositMode {
  fixed('fixed'),
  percentOfRental('percent_of_rental'),
  perVenue('per_venue');

  const DepositMode(this.wireValue);
  final String wireValue;

  static DepositMode fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => DepositMode.fixed,
      );
}

enum DepositStatus {
  held('held'),
  released('released'),
  partiallyReleased('partially_released'),
  forfeited('forfeited');

  const DepositStatus(this.wireValue);
  final String wireValue;

  static DepositStatus fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => DepositStatus.held,
      );
}

enum FormKey {
  customiser('customiser'),
  profile('profile');

  const FormKey(this.wireValue);
  final String wireValue;

  static FormKey fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => FormKey.customiser,
      );
}

enum VersionedDocStatus {
  draft('draft'),
  published('published'),
  archived('archived');

  const VersionedDocStatus(this.wireValue);
  final String wireValue;

  static VersionedDocStatus fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => VersionedDocStatus.draft,
      );
}

enum DocumentKind {
  idProof('id_proof'),
  orgLetter('org_letter'),
  gstCertificate('gst_certificate'),
  eventPermit('event_permit'),
  other('other');

  const DocumentKind(this.wireValue);
  final String wireValue;

  static DocumentKind fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => DocumentKind.other,
      );
}

enum DocumentStatus {
  pending('pending'),
  verified('verified'),
  rejected('rejected');

  const DocumentStatus(this.wireValue);
  final String wireValue;

  static DocumentStatus fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => DocumentStatus.pending,
      );
}

enum NotificationEvent {
  bookingRequested('booking_requested'),
  requestReceivedStaff('request_received_staff'),
  needsChanges('needs_changes'),
  approvedPayNow('approved_pay_now'),
  rejected('rejected'),
  paymentReceived('payment_received'),
  paymentFailed('payment_failed'),
  holdExpiring('hold_expiring'),
  reminder24h('reminder_24h'),
  reminder2h('reminder_2h'),
  postEventReview('post_event_review'),
  cancelled('cancelled'),
  refundIssued('refund_issued'),
  depositReleased('deposit_released'),
  rescheduled('rescheduled'),
  priorityReservationAffected('priority_reservation_affected'),
  callbackRequested('callback_requested'),
  requestWaitingTooLong('request_waiting_too_long'),
  invoiceReady('invoice_ready');

  const NotificationEvent(this.wireValue);
  final String wireValue;

  static NotificationEvent fromWire(String value) => values.firstWhere(
        (e) => e.wireValue == value,
        orElse: () => NotificationEvent.bookingRequested,
      );
}

enum ErrorCode {
  validationError('VALIDATION_ERROR'),
  unauthenticated('UNAUTHENTICATED'),
  forbidden('FORBIDDEN'),
  notFound('NOT_FOUND'),
  conflict('CONFLICT'),
  slotUnavailable('SLOT_UNAVAILABLE'),
  outsideOperatingHours('OUTSIDE_OPERATING_HOURS'),
  outsideBookingWindow('OUTSIDE_BOOKING_WINDOW'),
  leadTimeTooShort('LEAD_TIME_TOO_SHORT'),
  blackoutDate('BLACKOUT_DATE'),
  capacityExceeded('CAPACITY_EXCEEDED'),
  durationExceeded('DURATION_EXCEEDED'),
  invalidTransition('INVALID_TRANSITION'),
  versionConflict('VERSION_CONFLICT'),
  alreadyDecided('ALREADY_DECIDED'),
  approvalStepNotAllowed('APPROVAL_STEP_NOT_ALLOWED'),
  addonStock('ADDON_STOCK'),
  priceChanged('PRICE_CHANGED'),
  paymentFailed('PAYMENT_FAILED'),
  paymentSignatureInvalid('PAYMENT_SIGNATURE_INVALID'),
  refundNotAllowed('REFUND_NOT_ALLOWED'),
  rateLimited('RATE_LIMITED'),
  otpInvalid('OTP_INVALID'),
  otpExpired('OTP_EXPIRED'),
  twoFactorRequired('TWO_FACTOR_REQUIRED'),
  accountBlocked('ACCOUNT_BLOCKED'),
  idempotencyConflict('IDEMPOTENCY_CONFLICT'),
  uploadInvalid('UPLOAD_INVALID'),
  templateInvalid('TEMPLATE_INVALID'),
  configInvalid('CONFIG_INVALID'),
  internalError('INTERNAL_ERROR'),
  serviceUnavailable('SERVICE_UNAVAILABLE');

  const ErrorCode(this.wireValue);
  final String wireValue;

  static ErrorCode? tryFromWire(String? value) {
    if (value == null) return null;
    for (final item in values) {
      if (item.wireValue == value) return item;
    }
    return null;
  }
}
