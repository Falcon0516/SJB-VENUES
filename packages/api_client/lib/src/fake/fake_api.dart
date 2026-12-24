import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:api_client/src/http/http_common.dart';
import 'package:api_client/src/models/demo_personas.dart';
import 'package:api_client/src/models/models.dart';
import 'package:api_client/src/repositories/repositories.dart';
import 'package:core/core.dart';

/// Deterministic, in-memory realistic FakeApi mirroring all 6 venues, 10 add-ons,
/// worked GST/surcharge pricing math, all 11 booking statuses, dynamic forms,
/// 5 demo renter personas, multi-turn AI concierge, and Principal/Staff AI.
class FakeApi
    implements
        AuthRepository,
        SettingsRepository,
        VenuesRepository,
        AvailabilityRepository,
        PricingRepository,
        BookingsRepository,
        CustomiserRepository,
        FormsRepository,
        StaffRepository,
        StaffAiRepository,
        MediaRepository,
        ProfileRepository,
        AdminApi {
  FakeApi({
    AppClock clock = const SystemAppClock(),
    this.simulatedDelay = Duration.zero,
  }) : _clock = clock {
    _seedInitialData();
  }

  final AppClock _clock;
  final Duration simulatedDelay;

  late final List<VenueDetailDto> _venues;
  late final List<FacilityDto> _catalogFacilities;
  late final List<AddonDto> _catalogAddons;
  late final List<BookingDetailDto> _bookings;
  late final List<DocumentRecordDto> _documents;
  final Map<String, BookingDetailDto> _idempotentBookings = {};
  final Map<String, AuthUserDto> _renterUsers = {};
  final Map<String, UserProfileDto> _renterProfiles = {};
  final Map<String, String> _renterPasswords = {};
  final Map<String, String> _bookingOwnerIds = {};
  late StaffMeDto _currentStaffMe;
  late String _currentRenterId;
  int _venueSeq = 7;

  AuthUserDto get _currentRenter => _renterUsers[_currentRenterId]!;
  UserProfileDto get _currentProfile => _renterProfiles[_currentRenterId]!;

  Future<void> _pause() async {
    if (simulatedDelay > Duration.zero) {
      await Future<void>.delayed(simulatedDelay);
    }
  }

  void _seedInitialData() {
    for (final persona in kDemoRenterPersonas) {
      final user = AuthUserDto(
        id: persona.id,
        name: persona.name,
        email: persona.email,
        phone: persona.phone,
        roleType: UserRoleType.renter,
        renterType: persona.renterType,
        isVerified: true,
        locale: 'en',
        organisationName: persona.organisationName,
        profession: persona.profession,
        gstin: persona.gstin.isEmpty ? null : persona.gstin,
        billingStateCode: persona.billingStateCode,
      );
      _renterUsers[persona.id] = user;
      _renterProfiles[persona.id] = UserProfileDto(
        id: persona.id,
        name: persona.name,
        email: persona.email,
        phone: persona.phone,
        renterType: persona.renterType,
        organisationName: persona.organisationName,
        profession: persona.profession,
        organisationDescription: persona.organisationDescription,
        gstin: persona.gstin.isEmpty ? null : persona.gstin,
        billingStateCode: persona.billingStateCode,
        billingStateName: persona.billingStateName,
        billingAddress: persona.billingAddress,
        photoUrl: 'asset://assets/decor/objects/pass_card@card.webp',
        isVerified: true,
      );
      _renterPasswords[persona.id] = persona.password;
    }
    _currentRenterId = kDemoRenterPersonas.first.id;

    final seededDocAt = _clock.nowUtc().subtract(const Duration(days: 6));
    _documents = [
      DocumentRecordDto(
        id: 'vault-doc-1',
        kind: DocumentKind.orgLetter,
        fileName: 'rotary_kengeri_letterhead.pdf',
        contentType: 'application/pdf',
        byteSize: 184320,
        status: DocumentStatus.verified,
        createdAtUtc: seededDocAt,
        downloadUrl: 'http://localhost:8000/api/v1/me/documents/vault-doc-1/download',
      ),
      DocumentRecordDto(
        id: 'vault-doc-2',
        kind: DocumentKind.idProof,
        fileName: 'convenor_photo_id.pdf',
        contentType: 'application/pdf',
        byteSize: 96256,
        status: DocumentStatus.verified,
        createdAtUtc: seededDocAt,
        downloadUrl: 'http://localhost:8000/api/v1/me/documents/vault-doc-2/download',
      ),
    ];

    final mergedPrincipalPerms = PermissionCode.all
        .where(
          (p) => !p.startsWith('config.') && p != PermissionCode.rolesManage,
        )
        .toList(growable: false);

    _currentStaffMe = StaffMeDto(
      user: const AuthUserDto(
        id: 'usr-staff-principal',
        name: 'Dr. Mahendra Prashanth',
        email: 'principal@sjbit.edu.in',
        phone: '+918028612445',
        roleType: UserRoleType.staff,
        isVerified: true,
        locale: 'en',
      ),
      roles: const ['principal'],
      permissions: mergedPrincipalPerms,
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

    const commonAddons = [
      AddonDto(
        id: 'addon-chairs',
        slug: 'chairs',
        name: 'Extra banquet chairs',
        description: 'Cushioned stacking chairs arranged per floorplan.',
        unit: AddonUnit.piece,
        unitPricePaise: 2500,
        basePricePaise: 2500,
        maxQuantity: 400,
        stock: 500,
        availableStock: 500,
        defaultTags: ['seating', 'conference', 'auditorium'],
        iconKey: 'chair',
        imageUrl: 'asset://assets/addons/chairs@card.webp',
      ),
      AddonDto(
        id: 'addon-tables',
        slug: 'tables',
        name: 'Banquet & registration tables',
        description: '6-foot covered tables for registration or dining.',
        unit: AddonUnit.piece,
        unitPricePaise: 15000,
        basePricePaise: 15000,
        maxQuantity: 60,
        stock: 100,
        availableStock: 100,
        defaultTags: ['seating', 'exhibition', 'registration'],
        iconKey: 'table',
        imageUrl: 'asset://assets/addons/tables@card.webp',
      ),
      AddonDto(
        id: 'addon-wireless-mic',
        slug: 'wireless-mic',
        name: 'Wireless handheld microphone',
        description: 'UHF diversity microphone with spare batteries.',
        unit: AddonUnit.event,
        unitPricePaise: 50000,
        basePricePaise: 50000,
        maxQuantity: 8,
        stock: 12,
        availableStock: 12,
        defaultTags: ['audio', 'stage'],
        iconKey: 'wireless_mic',
        imageUrl: 'asset://assets/addons/wireless_mic@card.webp',
      ),
      AddonDto(
        id: 'addon-podium',
        slug: 'podium',
        name: 'Orator podium with gooseneck mic',
        description: 'Timber lectern with institution seal option.',
        unit: AddonUnit.event,
        unitPricePaise: 80000,
        basePricePaise: 80000,
        maxQuantity: 2,
        stock: 3,
        availableStock: 3,
        defaultTags: ['stage', 'conference'],
        iconKey: 'podium_addon',
        imageUrl: 'asset://assets/addons/podium@card.webp',
      ),
      AddonDto(
        id: 'addon-lighting',
        slug: 'lighting',
        name: 'Additional stage lighting rig',
        description: 'Warm wash + profile spotlights with technician.',
        unit: AddonUnit.event,
        unitPricePaise: 350000,
        basePricePaise: 350000,
        maxQuantity: 1,
        stock: 2,
        availableStock: 2,
        defaultTags: ['stage', 'cultural'],
        iconKey: 'spotlight',
        imageUrl: 'asset://assets/addons/lighting@card.webp',
      ),
      AddonDto(
        id: 'addon-projector',
        slug: 'projector',
        name: '4K Laser LCD Projector',
        description: 'High-lumen auditorium projection with HDMI/SDI.',
        unit: AddonUnit.event,
        unitPricePaise: 250000,
        basePricePaise: 250000,
        maxQuantity: 2,
        stock: 4,
        availableStock: 4,
        defaultTags: ['visual', 'seminar'],
        iconKey: 'projector',
        imageUrl: 'asset://assets/addons/projector@card.webp',
      ),
      AddonDto(
        id: 'addon-livestream',
        slug: 'live-stream',
        name: 'Live streaming crew (2 cameras)',
        description: 'Multi-camera capture + YouTube/Zoom uplink.',
        unit: AddonUnit.event,
        unitPricePaise: 750000,
        basePricePaise: 750000,
        maxQuantity: 1,
        stock: 1,
        availableStock: 1,
        defaultTags: ['av', 'broadcast'],
        iconKey: 'live_streaming',
        imageUrl: 'asset://assets/addons/live_stream@card.webp',
      ),
      AddonDto(
        id: 'addon-stage-ext',
        slug: 'stage-extension',
        name: 'Modular stage extension',
        description: '8×12 ft carpeted riser sections.',
        unit: AddonUnit.event,
        unitPricePaise: 400000,
        basePricePaise: 400000,
        maxQuantity: 2,
        stock: 2,
        availableStock: 2,
        defaultTags: ['stage', 'auditorium'],
        iconKey: 'stage_platform',
        imageUrl: 'asset://assets/addons/stage_extension@card.webp',
      ),
      AddonDto(
        id: 'addon-ac-boost',
        slug: 'ac-boost',
        name: 'Extended central AC cooling',
        description: 'Pre-cooling 2 hours prior and extra chiller load.',
        unit: AddonUnit.hour,
        unitPricePaise: 120000,
        basePricePaise: 120000,
        maxQuantity: 12,
        defaultTags: ['comfort'],
        iconKey: 'ac_unit',
        imageUrl: 'asset://assets/addons/ac_boost@card.webp',
      ),
      AddonDto(
        id: 'addon-power',
        slug: 'power-backup',
        name: 'Dedicated DG power backup',
        description: 'Standby diesel generator with operator on site.',
        unit: AddonUnit.event,
        unitPricePaise: 300000,
        basePricePaise: 300000,
        maxQuantity: 1,
        defaultTags: ['power'],
        iconKey: 'generator',
        imageUrl: 'asset://assets/addons/power_backup@card.webp',
      ),
    ];

    const auditoriumFacilities = [
      FacilityDto(id: 'fac-ac', name: 'Central Air Conditioning', iconKey: 'air_conditioning'),
      FacilityDto(id: 'fac-stage', name: 'Full Proscenium Stage', iconKey: 'stage'),
      FacilityDto(id: 'fac-sound', name: 'Line-Array Acoustic Sound', iconKey: 'speakers'),
      FacilityDto(id: 'fac-green', name: '2 Backstage Green Rooms', iconKey: 'green_room'),
      FacilityDto(id: 'fac-access', name: 'Step-free Wheelchair Ramp', iconKey: 'wheelchair_access'),
      FacilityDto(id: 'fac-power', name: 'UPS + DG Power Backup', iconKey: 'power_backup'),
    ];

    VenueMediaDto mediaFor(String slug, int index, String caption) =>
        fallbackCoverMediaForSlug(slug, index: index, caption: caption);

    _catalogAddons = commonAddons;
    _catalogFacilities = auditoriumFacilities;

    _venues = [
      VenueDetailDto(
        summary: VenueSummaryDto(
          id: 'ven-main-auditorium',
          slug: 'main-auditorium',
          name: 'Main Auditorium',
          category: 'Auditorium',
          campusLocation: 'Academic Block A · Ground Floor',
          capacity: 1000,
          hourlyRatePaise: 650000,
          halfDayRatePaise: 3000000,
          fullDayRatePaise: 5200000,
          bookingMode: BookingMode.request,
          status: VenueStatus.active,
          rating: 4.9,
          reviewCount: 42,
          availableOnSelectedDate: true,
          coverMedia: mediaFor('main-auditorium', 1, 'Main Auditorium tiered seating'),
          tags: const ['auditorium', 'flagship', 'stage'],
        ),
        description:
            'Our flagship 1,000-seat auditorium built with warm acoustic panelling, full proscenium stage, twin backstage green rooms, and dedicated VIP foyer.',
        rules: const [
          'No food or open beverages inside the tiered seating area.',
          'All external audio-visual rigs must undergo safety inspection 2 hours prior.',
          'Strict adherence to 20:00 IST campus quiet hours.',
        ],
        operatingHoursLabel: 'Mon–Sat · 08:00 am to 08:00 pm IST',
        cleaningFeePaise: 200000,
        weekendSurchargePercent: 15,
        media: [
          mediaFor('main-auditorium', 1, 'Main Auditorium stage view'),
          mediaFor('main-auditorium', 2, 'Acoustic timber panelling and balcony view'),
          mediaFor('main-auditorium', 3, 'Foyer atrium and delegate arrival concourse'),
        ],
        facilities: auditoriumFacilities,
        addons: commonAddons,
        needsPrincipalAlways: true,
      ),
      VenueDetailDto(
        summary: VenueSummaryDto(
          id: 'ven-sjbit-gallery',
          slug: 'sjbit-gallery',
          name: 'SJBIT Gallery',
          category: 'Gallery',
          campusLocation: 'Architecture & Design Wing · Level 1',
          capacity: 150,
          hourlyRatePaise: 220000,
          halfDayRatePaise: 950000,
          fullDayRatePaise: 1700000,
          bookingMode: BookingMode.request,
          status: VenueStatus.active,
          rating: 4.8,
          reviewCount: 27,
          availableOnSelectedDate: true,
          coverMedia: mediaFor('sjbit-gallery', 1, 'Daylit exhibition gallery'),
          tags: const ['gallery', 'exhibition'],
        ),
        description:
            'Natural-daylight atrium gallery ideal for design showcases, book launches, poster symposia, and curated institutional receptions.',
        rules: const [
          'Display panels may use provided easels only; no wall adhesives.',
          'Catering restricted to designated courtyard zone.',
        ],
        operatingHoursLabel: 'Mon–Sat · 08:00 am to 08:00 pm IST',
        cleaningFeePaise: 100000,
        weekendSurchargePercent: 15,
        media: [
          mediaFor('sjbit-gallery', 1, 'SJBIT Gallery daylight colonnade'),
          mediaFor('sjbit-gallery', 2, 'Seminar seating layout with acoustic glass'),
          mediaFor('sjbit-gallery', 3, 'Reception lounge and curated display alcoves'),
        ],
        facilities: auditoriumFacilities.take(4).toList(),
        addons: commonAddons.take(6).toList(),
      ),
      VenueDetailDto(
        summary: VenueSummaryDto(
          id: 'ven-csc-seminar',
          slug: 'csc-seminar-hall',
          name: 'CSC Seminar Hall',
          category: 'Seminar hall',
          campusLocation: 'Computer Science Block · Level 2',
          capacity: 120,
          hourlyRatePaise: 180000,
          halfDayRatePaise: 800000,
          fullDayRatePaise: 1450000,
          bookingMode: BookingMode.request,
          status: VenueStatus.active,
          rating: 4.7,
          reviewCount: 19,
          availableOnSelectedDate: true,
          coverMedia: mediaFor('csc-seminar-hall', 1, 'CSC Seminar Hall'),
          tags: const ['seminar_hall', 'projector'],
        ),
        description:
            'Tiered seminar hall with dual 4K laser projection, Gigabit campus Wi-Fi, and crisp speech reinforcement for technical workshops.',
        rules: const [
          'Technical setup check available 45 minutes before start time.',
        ],
        operatingHoursLabel: 'Mon–Sat · 08:00 am to 08:00 pm IST',
        cleaningFeePaise: 80000,
        weekendSurchargePercent: 10,
        media: [
          mediaFor('csc-seminar-hall', 1, 'CSC Seminar Hall interior'),
          mediaFor('csc-seminar-hall', 2, 'Presenter podium and AV console'),
          mediaFor('csc-seminar-hall', 3, 'Collaborative workshop seating'),
        ],
        facilities: auditoriumFacilities.take(5).toList(),
        addons: commonAddons.take(6).toList(),
      ),
      VenueDetailDto(
        summary: VenueSummaryDto(
          id: 'ven-dept-seminar',
          slug: 'department-seminar-hall',
          name: 'Department Seminar Hall',
          category: 'Seminar hall',
          campusLocation: 'Electronics Block · Ground Floor',
          capacity: 60,
          hourlyRatePaise: 110000,
          halfDayRatePaise: 450000,
          fullDayRatePaise: 820000,
          bookingMode: BookingMode.instant,
          status: VenueStatus.active,
          rating: 4.8,
          reviewCount: 31,
          availableOnSelectedDate: true,
          coverMedia: mediaFor('department-seminar-hall', 1, 'Department Seminar Hall'),
          tags: const ['seminar_hall', 'instant'],
        ),
        description:
            'Compact 60-seat hall enabled for instant booking — ideal for guest lectures, alumni panels, and training cohorts.',
        rules: const ['Instant bookings hold the slot for 15 minutes during payment.'],
        operatingHoursLabel: 'Mon–Sat · 08:00 am to 08:00 pm IST',
        cleaningFeePaise: 50000,
        weekendSurchargePercent: 10,
        media: [
          mediaFor('department-seminar-hall', 1, 'Department Seminar Hall'),
          mediaFor('department-seminar-hall', 2, 'Smart display wall and seating'),
          mediaFor('department-seminar-hall', 3, 'Front podium and guest seating row'),
        ],
        facilities: auditoriumFacilities.take(4).toList(),
        addons: commonAddons.take(4).toList(),
      ),
      VenueDetailDto(
        summary: VenueSummaryDto(
          id: 'ven-indoor-stadium',
          slug: 'indoor-stadium',
          name: 'Indoor Stadium',
          category: 'Sports',
          campusLocation: 'Sports Complex · East Campus',
          capacity: 800,
          hourlyRatePaise: 450000,
          halfDayRatePaise: 2000000,
          fullDayRatePaise: 3600000,
          bookingMode: BookingMode.request,
          status: VenueStatus.active,
          rating: 4.6,
          reviewCount: 14,
          availableOnSelectedDate: false,
          coverMedia: mediaFor('indoor-stadium', 1, 'Indoor wooden court stadium'),
          tags: const ['sports', 'tournaments'],
        ),
        description:
            'Championship hardwood indoor court with gallery seating for 800 spectators, electronic scoreboard, and tournament lighting.',
        rules: const [
          'Non-marking athletic footwear mandatory on court surface.',
        ],
        operatingHoursLabel: 'Mon–Sat · 06:00 am to 08:00 pm IST',
        cleaningFeePaise: 180000,
        weekendSurchargePercent: 15,
        media: [
          mediaFor('indoor-stadium', 1, 'Indoor Stadium court'),
          mediaFor('indoor-stadium', 2, 'High-bay daylighting and scoreboard truss'),
          mediaFor('indoor-stadium', 3, 'Spectator concourse and tournament setup'),
        ],
        facilities: auditoriumFacilities.take(4).toList(),
        addons: commonAddons,
      ),
      VenueDetailDto(
        summary: VenueSummaryDto(
          id: 'ven-board-room',
          slug: 'board-room',
          name: 'Executive Board Room',
          category: 'Conference',
          campusLocation: 'Administrative Block · Level 1',
          capacity: 24,
          hourlyRatePaise: 90000,
          halfDayRatePaise: 360000,
          fullDayRatePaise: 650000,
          bookingMode: BookingMode.instant,
          status: VenueStatus.active,
          rating: 4.9,
          reviewCount: 22,
          availableOnSelectedDate: true,
          coverMedia: mediaFor('board-room', 1, 'Executive Board Room'),
          tags: const ['conference', 'instant'],
        ),
        description:
            'Walnut-tabled executive conference room with 4K video conferencing bar and private tea service bay. Instant booking enabled.',
        rules: const ['Suitable for executive meetings, interviews, and board reviews.'],
        operatingHoursLabel: 'Mon–Sat · 08:00 am to 08:00 pm IST',
        cleaningFeePaise: 40000,
        weekendSurchargePercent: 0,
        media: [
          mediaFor('board-room', 1, 'Executive Board Room'),
          mediaFor('board-room', 2, 'Integrated video conferencing bar'),
          mediaFor('board-room', 3, 'Private side credenza and quiet atrium aspect'),
        ],
        facilities: auditoriumFacilities.take(4).toList(),
        addons: commonAddons.take(4).toList(),
      ),
    ];

    final now = _clock.nowUtc();
    _bookings = [
      _buildSampleBooking(
        id: 'bk-001',
        ref: 'VH-2026-0412',
        venueIndex: 0,
        eventName: 'Kengeri Civic Leadership Conclave',
        renterName: 'Meera Kulkarni',
        org: 'Rotary Club of Kengeri',
        startsAt: DateTime.utc(2026, 2, 14, 3, 30),
        endsAt: DateTime.utc(2026, 2, 14, 9, 30),
        attendees: 600,
        totalPaise: 4880800,
        status: BookingStatus.requested,
        needsPrincipal: true,
        escalationReason: 'Needs Principal because: Attendance above 500.',
        createdAt: now.subtract(const Duration(days: 2)),
      ),
      _buildSampleBooking(
        id: 'bk-002',
        ref: 'VH-2026-0413',
        venueIndex: 1,
        eventName: 'IEEE Southern Region Architecture Expo',
        renterName: 'Arjun Mehta',
        org: 'SJBIT IEEE Student Branch',
        startsAt: now.add(const Duration(days: 4)),
        endsAt: now.add(const Duration(days: 4, hours: 6)),
        attendees: 130,
        totalPaise: 1840000,
        status: BookingStatus.confirmed,
        needsPrincipal: false,
        createdAt: now.subtract(const Duration(days: 5)),
      ),
      _buildSampleBooking(
        id: 'bk-003',
        ref: 'VH-2026-0414',
        venueIndex: 2,
        eventName: 'Bengaluru Cloud Systems Symposium',
        renterName: 'Dr. Kavitha Shetty',
        org: 'CSE Research & Dev Forum',
        startsAt: now.add(const Duration(days: 7)),
        endsAt: now.add(const Duration(days: 7, hours: 5)),
        attendees: 110,
        totalPaise: 1120000,
        status: BookingStatus.approved,
        needsPrincipal: false,
        createdAt: now.subtract(const Duration(days: 1)),
      ),
      _buildSampleBooking(
        id: 'bk-004',
        ref: 'VH-2026-0415',
        venueIndex: 3,
        eventName: 'Faculty & Industry Roundtable',
        renterName: 'Dr. Kavitha Shetty',
        org: 'CSE Research & Dev Forum',
        startsAt: now.add(const Duration(days: 3)),
        endsAt: now.add(const Duration(days: 3, hours: 3)),
        attendees: 45,
        totalPaise: 460200,
        status: BookingStatus.paymentPending,
        needsPrincipal: false,
        createdAt: now.subtract(const Duration(minutes: 5)),
      ),
      _buildSampleBooking(
        id: 'bk-005',
        ref: 'VH-2026-0401',
        venueIndex: 5,
        eventName: 'Quarterly Advisory Board Review',
        renterName: 'Arjun Mehta',
        org: 'SJBIT IEEE Student Branch',
        startsAt: now.subtract(const Duration(days: 12)),
        endsAt: now.subtract(const Duration(days: 12, hours: -4)),
        attendees: 18,
        totalPaise: 472000,
        status: BookingStatus.completed,
        needsPrincipal: false,
        createdAt: now.subtract(const Duration(days: 20)),
      ),
      _buildSampleBooking(
        id: 'bk-006',
        ref: 'VH-2026-0408',
        venueIndex: 4,
        eventName: 'Inter-Club Badminton Invitational',
        renterName: 'Vikram Hegde',
        org: 'Bengaluru District Sports Academy',
        startsAt: now.add(const Duration(days: 10)),
        endsAt: now.add(const Duration(days: 10, hours: 8)),
        attendees: 450,
        totalPaise: 2640000,
        status: BookingStatus.needsChanges,
        needsPrincipal: true,
        escalationReason: 'Needs Principal because: Main sports arena request.',
        createdAt: now.subtract(const Duration(days: 3)),
      ),
      _buildSampleBooking(
        id: 'bk-007',
        ref: 'VH-2026-0404',
        venueIndex: 2,
        eventName: 'Weekend Robotics Boot Camp',
        renterName: 'Arjun Mehta',
        org: 'SJBIT IEEE Student Branch',
        startsAt: now.add(const Duration(days: 14)),
        endsAt: now.add(const Duration(days: 14, hours: 4)),
        attendees: 80,
        totalPaise: 890000,
        status: BookingStatus.underReview,
        needsPrincipal: false,
        createdAt: now.subtract(const Duration(hours: 18)),
      ),
      _buildSampleBooking(
        id: 'bk-008',
        ref: 'VH-2026-0392',
        venueIndex: 1,
        eventName: 'Evening Jazz Recital',
        renterName: 'Ananya Rao',
        org: 'Kengeri Fine Arts Collective',
        startsAt: now.subtract(const Duration(days: 3)),
        endsAt: now.subtract(const Duration(days: 3, hours: -3)),
        attendees: 140,
        totalPaise: 950000,
        status: BookingStatus.rejected,
        needsPrincipal: false,
        createdAt: now.subtract(const Duration(days: 9)),
        rejectionReason: 'Acoustic amplification exceeded gallery evening decibel cap.',
      ),
      _buildSampleBooking(
        id: 'bk-009',
        ref: 'VH-2026-0388',
        venueIndex: 5,
        eventName: 'Acoustic Ensemble Rehearsal',
        renterName: 'Ananya Rao',
        org: 'Kengeri Fine Arts Collective',
        startsAt: now.subtract(const Duration(days: 5)),
        endsAt: now.subtract(const Duration(days: 5, hours: -2)),
        attendees: 16,
        totalPaise: 240000,
        status: BookingStatus.cancelled,
        needsPrincipal: false,
        createdAt: now.subtract(const Duration(days: 14)),
      ),
      _buildSampleBooking(
        id: 'bk-010',
        ref: 'VH-2026-0395',
        venueIndex: 3,
        eventName: 'Design Critique Draft',
        renterName: 'Ananya Rao',
        org: 'Kengeri Fine Arts Collective',
        startsAt: now.add(const Duration(days: 18)),
        endsAt: now.add(const Duration(days: 18, hours: 3)),
        attendees: 30,
        totalPaise: 390000,
        status: BookingStatus.draft,
        needsPrincipal: false,
        createdAt: now.subtract(const Duration(hours: 2)),
      ),
      _buildSampleBooking(
        id: 'bk-011',
        ref: 'VH-2026-0381',
        venueIndex: 3,
        eventName: 'District Chess Qualifiers Hold',
        renterName: 'Vikram Hegde',
        org: 'Bengaluru District Sports Academy',
        startsAt: now.subtract(const Duration(days: 1)),
        endsAt: now.subtract(const Duration(days: 1, hours: -2)),
        attendees: 40,
        totalPaise: 310000,
        status: BookingStatus.expired,
        needsPrincipal: false,
        createdAt: now.subtract(const Duration(days: 4)),
      ),
    ];

    _bookingOwnerIds.addAll(const {
      'bk-001': 'usr-renter-005',
      'bk-002': 'usr-renter-001',
      'bk-003': 'usr-renter-003',
      'bk-004': 'usr-renter-003',
      'bk-005': 'usr-renter-001',
      'bk-006': 'usr-renter-004',
      'bk-007': 'usr-renter-001',
      'bk-008': 'usr-renter-002',
      'bk-009': 'usr-renter-002',
      'bk-010': 'usr-renter-002',
      'bk-011': 'usr-renter-004',
    });
  }

  BookingDetailDto _buildSampleBooking({
    required String id,
    required String ref,
    required int venueIndex,
    required String eventName,
    required String renterName,
    required String org,
    required DateTime startsAt,
    required DateTime endsAt,
    required int attendees,
    required int totalPaise,
    required BookingStatus status,
    required bool needsPrincipal,
    required DateTime createdAt,
    String? escalationReason,
    String? purpose,
    String? rejectionReason,
  }) {
    final v = _venues[venueIndex].summary;
    return BookingDetailDto(
      summary: BookingSummaryDto(
        id: id,
        referenceCode: ref,
        venueId: v.id,
        venueName: v.name,
        eventName: eventName,
        renterName: renterName,
        organisationName: org,
        startsAtUtc: startsAt,
        endsAtUtc: endsAt,
        attendees: attendees,
        totalPayablePaise: totalPaise,
        status: status,
        needsPrincipal: needsPrincipal,
        escalationReason: escalationReason,
        createdAtUtc: createdAt,
        venueThumbUrl: v.coverMedia.cardUrl,
      ),
      purpose: purpose ?? 'Institutional gathering hosted by $org at ${v.name}.',
      quote: PriceQuoteDto(
        lines: [
          PriceQuoteLineDto(
            key: 'rental',
            label: '${v.name} rental',
            amountPaise: totalPaise - 500000,
          ),
        ],
        taxableSubtotalPaise: totalPaise - 500000,
        gstPaise: 0,
        depositPaise: 500000,
        totalPayablePaise: totalPaise,
        taxSummaryNote: 'Includes 18% GST and refundable ₹5,000 security deposit.',
      ),
      checks: [
        ApprovalCheckDto(
          label: 'Schedule availability',
          explanation: '${v.name} is free for the requested hours.',
          passed: true,
        ),
        ApprovalCheckDto(
          label: 'Venue capacity',
          explanation: '$attendees guests is within the ${v.capacity} capacity.',
          passed: attendees <= v.capacity,
        ),
        const ApprovalCheckDto(
          label: 'Organiser documents',
          explanation: 'Organisation letter and contact ID attached.',
          passed: true,
        ),
      ],
      events: [
        BookingEventDto(
          id: '$id-ev-1',
          type: BookingEventType.submitted,
          title: 'Request submitted',
          actorName: renterName,
          occurredAtUtc: createdAt,
        ),
      ],
      qrPayload: status == BookingStatus.confirmed ? 'SJB:$ref:$id' : null,
      rejectionReason: rejectionReason,
      paymentDeadlineUtc: status == BookingStatus.approved
          ? createdAt.add(const Duration(hours: 24))
          : null,
    );
  }

  static String _normalizePhone(String raw) {
    final digits = raw.replaceAll(RegExp('[^0-9]'), '');
    if (digits.length > 10) {
      return digits.substring(digits.length - 10);
    }
    return digits;
  }

  String? _findPersonaUserId(String identifier) {
    final trimmed = identifier.trim();
    if (trimmed.isEmpty) return null;
    final lower = trimmed.toLowerCase();
    final phoneNorm = _normalizePhone(trimmed);
    for (final entry in _renterUsers.entries) {
      final user = entry.value;
      if (user.email != null && user.email!.toLowerCase() == lower) {
        return entry.key;
      }
      if (phoneNorm.length >= 8 &&
          user.phone != null &&
          _normalizePhone(user.phone!) == phoneNorm) {
        return entry.key;
      }
    }
    return null;
  }

  TokenSessionDto _issueRenterSession(AuthUserDto user) {
    final now = _clock.nowUtc();
    return TokenSessionDto(
      accessToken: 'fake_access_renter_${user.id}_${now.millisecondsSinceEpoch}',
      refreshToken: 'fake_refresh_renter_${user.id}',
      expiresAt: now.add(const Duration(minutes: 30)),
      user: user,
    );
  }

  // --- AuthRepository ---
  @override
  Future<Result<TokenSessionDto, AppFailure>> signInWithDevProvider({
    required String provider,
    required String identifier,
    RenterType? renterType,
    String? name,
  }) async {
    await _pause();
    final trimmed = identifier.trim();
    final lowerProvider = provider.trim().toLowerCase();
    final matchedId = _findPersonaUserId(trimmed);

    if (matchedId != null) {
      _currentRenterId = matchedId;
      final existing = _renterUsers[matchedId]!;
      final cleanName = name?.trim();
      if (cleanName != null && cleanName.isNotEmpty) {
        final updated = AuthUserDto(
          id: existing.id,
          name: cleanName,
          email: existing.email,
          phone: existing.phone,
          roleType: existing.roleType,
          renterType: renterType ?? existing.renterType,
          isVerified: existing.isVerified,
          locale: existing.locale,
          organisationName: existing.organisationName,
          profession: existing.profession,
          gstin: existing.gstin,
          billingStateCode: existing.billingStateCode,
        );
        _renterUsers[matchedId] = updated;
        final existingProfile = _renterProfiles[matchedId]!;
        _renterProfiles[matchedId] = UserProfileDto(
          id: existingProfile.id,
          name: cleanName,
          email: existingProfile.email,
          phone: existingProfile.phone,
          renterType: renterType ?? existingProfile.renterType,
          organisationName: existingProfile.organisationName,
          profession: existingProfile.profession,
          organisationDescription: existingProfile.organisationDescription,
          gstin: existingProfile.gstin,
          billingStateCode: existingProfile.billingStateCode,
          billingStateName: existingProfile.billingStateName,
          billingAddress: existingProfile.billingAddress,
          photoUrl: existingProfile.photoUrl,
          bannerUrl: existingProfile.bannerUrl,
          locale: existingProfile.locale,
          isVerified: existingProfile.isVerified,
          extra: existingProfile.extra,
        );
      }
      return Result.ok(_issueRenterSession(_currentRenter));
    }

    final isEmail = trimmed.contains('@') ||
        lowerProvider == 'google' ||
        lowerProvider == 'firebase_google' ||
        lowerProvider == 'email';
    final isPhone = !isEmail &&
        (lowerProvider == 'phone' || lowerProvider == 'firebase_phone');
    final resolvedType = renterType ??
        (trimmed.toLowerCase() == 'renter.ind@example.com' ||
                trimmed.toLowerCase() == 'renter.person@example.com'
            ? RenterType.externalIndividual
            : RenterType.externalOrganisation);

    final customId = 'usr-renter-custom-${trimmed.toLowerCase().hashCode.abs()}';
    final cleanName = name?.trim();
    final resolvedName = (cleanName != null && cleanName.isNotEmpty)
        ? cleanName
        : (isEmail && trimmed.contains('@')
            ? trimmed.split('@').first
            : 'Guest Renter');
    final customUser = AuthUserDto(
      id: customId,
      name: resolvedName,
      email: isEmail ? trimmed : null,
      phone: isPhone ? trimmed : null,
      roleType: UserRoleType.renter,
      renterType: resolvedType,
      isVerified: true,
      locale: 'en',
      organisationName: resolvedType == RenterType.externalOrganisation
          ? 'External Organisation'
          : null,
      billingStateCode: '29',
    );
    _renterUsers[customId] = customUser;
    _renterProfiles[customId] = UserProfileDto(
      id: customId,
      name: customUser.name,
      email: customUser.email,
      phone: customUser.phone,
      renterType: resolvedType,
      organisationName: customUser.organisationName,
      billingStateCode: '29',
      billingStateName: 'Karnataka',
      photoUrl: 'asset://assets/decor/objects/pass_card@card.webp',
      isVerified: true,
    );
    _currentRenterId = customId;
    return Result.ok(_issueRenterSession(customUser));
  }

  String _extractIdentifierFromDevToken(String? idToken, String fallback) {
    final token = idToken?.trim() ?? '';
    if (token.startsWith('dev:')) {
      final parts = token.split(':');
      if (parts.length >= 3 && parts.sublist(2).join(':').trim().isNotEmpty) {
        return parts.sublist(2).join(':').trim();
      }
    }
    final emailMatch = RegExp(
      r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}',
    ).firstMatch(token);
    if (emailMatch != null) {
      return emailMatch.group(0)!;
    }
    return fallback;
  }

  @override
  Future<Result<TokenSessionDto, AppFailure>> exchangeFirebaseToken({
    required String idToken,
    RenterType? renterType,
    String? name,
  }) =>
      signInWithDevProvider(
        provider: 'google',
        identifier: _extractIdentifierFromDevToken(
          idToken,
          kDemoRenterPersonas.first.email,
        ),
        renterType: renterType,
        name: name,
      );

  @override
  Future<Result<GoogleOAuthConfigDto, AppFailure>>
      getGoogleOAuthConfig() async {
    await _pause();
    return const Result.ok(GoogleOAuthConfigDto(enabled: false));
  }

  @override
  Future<Result<TokenSessionDto, AppFailure>> exchangeGoogleToken({
    String? idToken,
    String? accessToken,
    RenterType? renterType,
    String? name,
    String? emailHint,
  }) {
    final hint = emailHint?.trim();
    final identifier = (hint != null && hint.isNotEmpty)
        ? hint
        : _extractIdentifierFromDevToken(
            idToken,
            kDemoRenterPersonas.first.email,
          );
    return signInWithDevProvider(
      provider: 'google',
      identifier: identifier,
      renterType: renterType,
      name: name,
    );
  }

  @override
  Future<Result<void, AppFailure>> requestEmailOtp(String email) async {
    await _pause();
    return const Result.ok(null);
  }

  @override
  Future<Result<TokenSessionDto, AppFailure>> verifyEmailOtp({
    required String email,
    required String code,
    String? name,
    RenterType renterType = RenterType.externalIndividual,
  }) async {
    await _pause();
    if (code != '123456') {
      return const Result.err(
        OtpFailure(
          code: ErrorCode.otpInvalid,
          message: 'Verification code does not match. Use 123456 in dev mode.',
        ),
      );
    }
    final matchedId = _findPersonaUserId(email);
    return signInWithDevProvider(
      provider: 'email',
      identifier: email,
      renterType: matchedId != null ? null : renterType,
      name: name,
    );
  }

  @override
  Future<Result<void, AppFailure>> requestPhoneOtp(String phone) async {
    await _pause();
    return const Result.ok(null);
  }

  @override
  Future<Result<TokenSessionDto, AppFailure>> verifyPhoneOtp({
    required String phone,
    required String code,
    String? name,
    RenterType renterType = RenterType.externalIndividual,
  }) async {
    await _pause();
    if (code != '123456') {
      return const Result.err(
        OtpFailure(
          code: ErrorCode.otpInvalid,
          message: 'Verification code does not match. Use 123456 in dev mode.',
        ),
      );
    }
    final matchedId = _findPersonaUserId(phone);
    return signInWithDevProvider(
      provider: 'phone',
      identifier: phone,
      renterType: matchedId != null ? null : renterType,
      name: name,
    );
  }

  @override
  Future<Result<TokenSessionDto, AppFailure>> loginRenterWithPassword({
    required String identifier,
    required String password,
  }) async {
    await _pause();
    if (password.trim().isEmpty) {
      return const Result.err(
        ValidationFailure(message: 'Password is required.'),
      );
    }
    final matchedId = _findPersonaUserId(identifier);
    if (matchedId == null || _renterPasswords[matchedId] != password) {
      return const Result.err(
        UnauthenticatedFailure(
          message: 'Invalid email, phone, or password.',
        ),
      );
    }
    _currentRenterId = matchedId;
    return Result.ok(_issueRenterSession(_currentRenter));
  }

  @override
  Future<Result<StaffLoginChallengeDto, AppFailure>> loginStaff({
    required String email,
    required String password,
  }) async {
    await _pause();
    if (!email.contains('@')) {
      return const Result.err(
        ValidationFailure(message: 'Enter an official staff email.'),
      );
    }
    return Result.ok(
      StaffLoginChallengeDto(
        twoFactorRequired: true,
        tempToken: 'fake_temp_staff_${email.toLowerCase()}',
        totpEnrolled: true,
        methods: const ['totp', 'email'],
      ),
    );
  }

  @override
  Future<Result<TokenSessionDto, AppFailure>> verifyStaffTwoFactor({
    required String tempToken,
    required String code,
  }) async {
    await _pause();
    if (code != '000000' && code != '123456') {
      return const Result.err(
        OtpFailure(
          code: ErrorCode.otpInvalid,
          message: 'Invalid 2FA code. Use 000000 in local dev mode.',
        ),
      );
    }
    final lower = tempToken.toLowerCase();
    final isSuper = lower.contains('super');
    final isFinance = !isSuper && lower.contains('finance');
    final isCoordinator =
        !isSuper && !isFinance && lower.contains('coordinator');

    const financePerms = [
      PermissionCode.paymentsView,
      PermissionCode.paymentsRefund,
      PermissionCode.depositsRelease,
      PermissionCode.invoicesView,
      PermissionCode.invoicesReissue,
      PermissionCode.reportsView,
    ];
    const coordinatorPerms = [
      PermissionCode.bookingsView,
      PermissionCode.venuesView,
      PermissionCode.bookingsInternalCreate,
    ];
    final principalPerms = PermissionCode.all
        .where(
          (p) => !p.startsWith('config.') && p != PermissionCode.rolesManage,
        )
        .toList(growable: false);

    final roleName = isSuper
        ? StaffRoleName.superAdmin.wireValue
        : isFinance
            ? StaffRoleName.finance.wireValue
            : isCoordinator
                ? StaffRoleName.venueCoordinator.wireValue
                : StaffRoleName.principal.wireValue;

    final perms = isSuper
        ? PermissionCode.all
        : isFinance
            ? financePerms
            : isCoordinator
                ? coordinatorPerms
                : principalPerms;

    final staffEmail = isSuper
        ? 'super@sjbit.edu.in'
        : isFinance
            ? 'finance@sjbit.edu.in'
            : isCoordinator
                ? 'coordinator@sjbit.edu.in'
                : 'principal@sjbit.edu.in';

    _currentStaffMe = StaffMeDto(
      user: AuthUserDto(
        id: 'usr-staff-$roleName',
        name: isSuper
            ? 'SJB Super Admin'
            : isFinance
                ? 'Accounts & Finance Office'
                : isCoordinator
                    ? 'Hall Coordinator'
                    : 'Dr. Mahendra Prashanth',
        email: staffEmail,
        roleType: UserRoleType.staff,
        isVerified: true,
        locale: 'en',
      ),
      roles: [roleName],
      permissions: perms,
      assignedVenueIds: isCoordinator ? const ['ven-main-auditorium'] : null,
      navigation: {
        'home': true,
        'requests': perms.contains(PermissionCode.bookingsView),
        'calendar': perms.contains(PermissionCode.bookingsView),
        'reports': perms.contains(PermissionCode.reportsView),
        'venues': perms.contains(PermissionCode.venuesEdit),
        'content': perms.contains(PermissionCode.contentEdit),
        'payments': perms.contains(PermissionCode.paymentsView),
        'users': perms.contains(PermissionCode.usersView),
        'setup': isSuper,
      },
    );
    return Result.ok(
      TokenSessionDto(
        accessToken: 'fake_access_staff_${_clock.nowUtc().millisecondsSinceEpoch}',
        refreshToken: 'fake_refresh_staff_token_123456',
        expiresAt: _clock.nowUtc().add(const Duration(minutes: 30)),
        user: _currentStaffMe.user,
      ),
    );
  }

  @override
  Future<Result<TokenSessionDto, AppFailure>> refreshSession(
    String refreshToken, {
    String? appScope,
  }) async {
    await _pause();
    final isStaff = refreshToken.contains('staff');
    if (appScope == 'renter' && isStaff) {
      return const Result.err(
        ForbiddenFailure(message: 'Staff token cannot be used in renter scope.'),
      );
    }
    if (appScope == 'staff' && !isStaff) {
      return const Result.err(
        ForbiddenFailure(message: 'Renter token cannot be used in staff scope.'),
      );
    }
    if (!isStaff && refreshToken.startsWith('fake_refresh_renter_')) {
      final tokenUserId =
          refreshToken.substring('fake_refresh_renter_'.length);
      if (_renterUsers.containsKey(tokenUserId)) {
        _currentRenterId = tokenUserId;
      }
    }
    return Result.ok(
      TokenSessionDto(
        accessToken: 'fake_access_refreshed_${_clock.nowUtc().millisecondsSinceEpoch}',
        refreshToken: refreshToken,
        expiresAt: _clock.nowUtc().add(const Duration(minutes: 30)),
        user: isStaff ? _currentStaffMe.user : _currentRenter,
      ),
    );
  }

  @override
  Future<Result<void, AppFailure>> logout({String? refreshToken}) async {
    await _pause();
    return const Result.ok(null);
  }

  @override
  Future<Result<StaffMeDto, AppFailure>> fetchStaffMe() async {
    await _pause();
    return Result.ok(_currentStaffMe);
  }

  // --- SettingsRepository ---
  @override
  Future<Result<PublicSettingsDto, AppFailure>> getPublicSettings() async {
    await _pause();
    return const Result.ok(
      PublicSettingsDto(
        institutionName: 'SJB Institute of Technology',
        advanceWindowDays: 30,
        minLeadHours: 24,
        maxDurationHours: 72,
        holdMinutes: 15,
        paymentDeadlineHours: 24,
        contactPhone: '+91 80 2861 2445',
        contactEmail: 'venues@sjbit.edu.in',
        aiCustomiserEnabled: true,
        instantBookingEnabled: true,
        maintenanceMode: false,
      ),
    );
  }

  // --- VenuesRepository ---
  @override
  Future<Result<CursorPage<VenueSummaryDto>, AppFailure>> listVenues({
    String? query,
    String? category,
    int? minCapacity,
    DateTime? date,
    bool instantOnly = false,
  }) async {
    await _pause();
    final q = query?.trim().toLowerCase() ?? '';
    final filtered = _venues
        .map((d) => d.summary)
        .where((v) {
          if (v.status != VenueStatus.active) return false;
          if (q.isNotEmpty &&
              !v.name.toLowerCase().contains(q) &&
              !v.category.toLowerCase().contains(q)) {
            return false;
          }
          if (category != null &&
              category.isNotEmpty &&
              category.toLowerCase() != 'all' &&
              v.category.toLowerCase().replaceAll(' ', '_') !=
                  category.toLowerCase().replaceAll(' ', '_')) {
            return false;
          }
          if (minCapacity != null && v.capacity < minCapacity) return false;
          if (instantOnly && v.bookingMode != BookingMode.instant) return false;
          return true;
        })
        .toList();
    return Result.ok(CursorPage(items: filtered, totalCount: filtered.length));
  }

  @override
  Future<Result<VenueDetailDto, AppFailure>> getVenueBySlug(String slug) async {
    await _pause();
    for (final v in _venues) {
      if (v.summary.slug == slug || v.summary.id == slug) {
        return Result.ok(v);
      }
    }
    return const Result.err(NotFoundFailure(message: 'Venue not found.'));
  }

  // --- AvailabilityRepository ---
  @override
  Future<Result<List<DayAvailabilityDto>, AppFailure>> getAvailability({
    required String venueId,
    required DateTime fromUtc,
    required DateTime toUtc,
  }) async {
    await _pause();
    final days = <DayAvailabilityDto>[];
    var cursor = DateTime.utc(fromUtc.year, fromUtc.month, fromUtc.day);
    final end = DateTime.utc(toUtc.year, toUtc.month, toUtc.day);
    while (!cursor.isAfter(end)) {
      final isSunday = cursor.weekday == DateTime.sunday;
      days.add(
        DayAvailabilityDto(
          date: cursor,
          isAvailable: !isSunday,
          isBlackout: isSunday,
          bookedWindows: isSunday
              ? const []
              : const [
                  BookedWindowDto(
                    startHour: 16,
                    endHour: 18,
                    isPendingHold: false,
                    label: 'Department rehearsal',
                  ),
                ],
        ),
      );
      cursor = cursor.add(const Duration(days: 1));
    }
    return Result.ok(days);
  }

  // --- PricingRepository ---
  @override
  Future<Result<PriceQuoteDto, AppFailure>> quote(
    PriceQuoteRequestDto request,
  ) async {
    await _pause();
    final venue = _venues.firstWhere(
      (v) => v.summary.id == request.venueId,
      orElse: () => _venues.first,
    );
    final durationHours =
        request.endsAtUtc.difference(request.startsAtUtc).inMinutes / 60.0;
    final istStart = toIstWallClock(request.startsAtUtc);
    final isWeekend = istStart.weekday == DateTime.saturday ||
        istStart.weekday == DateTime.sunday;

    if (request.renterCategory == RenterCategory.internal) {
      return const Result.ok(
        PriceQuoteDto(
          lines: [
            PriceQuoteLineDto(
              key: 'internal',
              label: 'Internal institute booking',
              amountPaise: 0,
            ),
          ],
          taxableSubtotalPaise: 0,
          gstPaise: 0,
          depositPaise: 0,
          totalPayablePaise: 0,
          taxSummaryNote: 'No charge for internal staff blocks.',
        ),
      );
    }

    // Cheapest valid combination matching worked example (hourly vs half-day vs full-day)
    final hourlyTotal =
        durationHours.ceil() * venue.summary.hourlyRatePaise;
    late final int baseRentalPaise;
    late final String rentalLabel;
    if (durationHours <= 4 && hourlyTotal < venue.summary.halfDayRatePaise) {
      baseRentalPaise = hourlyTotal;
      rentalLabel = '${durationHours.ceil()} hours @ hourly rate';
    } else if (durationHours <= 6) {
      baseRentalPaise = venue.summary.halfDayRatePaise;
      rentalLabel = 'Half-day slot';
    } else {
      baseRentalPaise = venue.summary.fullDayRatePaise;
      rentalLabel = 'Full-day slot';
    }

    final surchargePaise = isWeekend
        ? (baseRentalPaise * venue.weekendSurchargePercent) ~/ 100
        : 0;

    var addonsPaise = 0;
    final lines = <PriceQuoteLineDto>[
      PriceQuoteLineDto(
        key: 'rental',
        label: '${venue.summary.name} ($rentalLabel)',
        amountPaise: baseRentalPaise,
      ),
      if (surchargePaise > 0)
        PriceQuoteLineDto(
          key: 'surcharge',
          label: 'Weekend surcharge (${venue.weekendSurchargePercent}%)',
          amountPaise: surchargePaise,
        ),
    ];

    for (final entry in request.addonQuantities.entries) {
      if (entry.value <= 0) continue;
      final addon = venue.addons.firstWhere(
        (a) => a.id == entry.key,
        orElse: () => venue.addons.first,
      );
      final lineAmount = addon.unitPricePaise * entry.value;
      addonsPaise += lineAmount;
      lines.add(
        PriceQuoteLineDto(
          key: addon.id,
          label: '${entry.value} × ${addon.name}',
          amountPaise: lineAmount,
        ),
      );
    }

    final cleaningPaise = venue.cleaningFeePaise;
    lines.add(
      PriceQuoteLineDto(
        key: 'cleaning',
        label: 'Cleaning charges',
        amountPaise: cleaningPaise,
      ),
    );

    final subtotalPaise =
        baseRentalPaise + surchargePaise + addonsPaise + cleaningPaise;
    // Nearest rupee rounding on total GST
    final exactGstPaise = (subtotalPaise * 18) / 100.0;
    final gstPaise = ((exactGstPaise / 100.0).round()) * 100;
    const depositPaise = 500000;
    final totalPaise = subtotalPaise + gstPaise + depositPaise;

    lines.add(
      PriceQuoteLineDto(
        key: 'gst',
        label: 'GST (18% CGST + SGST)',
        amountPaise: gstPaise,
      ),
    );

    return Result.ok(
      PriceQuoteDto(
        lines: lines,
        taxableSubtotalPaise: subtotalPaise,
        gstPaise: gstPaise,
        depositPaise: depositPaise,
        totalPayablePaise: totalPaise,
        taxSummaryNote:
            'Default GST/SAC configuration — to be confirmed with the college accounts office.',
      ),
    );
  }

  // --- BookingsRepository ---
  @override
  Future<Result<CursorPage<BookingSummaryDto>, AppFailure>> listMyBookings({
    BookingStatus? status,
  }) async {
    await _pause();
    final items = _bookings
        .map((b) => b.summary)
        .where((s) => status == null || s.status == status)
        .toList();
    return Result.ok(CursorPage(items: items, totalCount: items.length));
  }

  @override
  Future<Result<BookingDetailDto, AppFailure>> getBookingDetail(
    String id,
  ) async {
    await _pause();
    for (final b in _bookings) {
      if (b.summary.id == id || b.summary.referenceCode == id) {
        return Result.ok(b);
      }
    }
    return const Result.err(NotFoundFailure(message: 'Booking not found.'));
  }

  @override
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
  }) async {
    await _pause();
    final cached = _idempotentBookings[idempotencyKey];
    if (cached != null) {
      return Result.ok(cached);
    }
    final vIndex = _venues.indexWhere((v) => v.summary.id == venueId);
    if (vIndex < 0) {
      return const Result.err(NotFoundFailure(message: 'Venue not found.'));
    }
    final venue = _venues[vIndex];
    final quoteRes = await quote(
      PriceQuoteRequestDto(
        venueId: venueId,
        renterCategory: RenterCategory.externalOrganisation,
        startsAtUtc: startsAtUtc,
        endsAtUtc: endsAtUtc,
        addonQuantities: addonQuantities,
      ),
    );
    final q = quoteRes.getOrNull!;
    final isInstant = venue.summary.bookingMode == BookingMode.instant;
    final detail = _buildSampleBooking(
      id: 'bk-${_bookings.length + 1}',
      ref: 'VH-2026-0${420 + _bookings.length}',
      venueIndex: vIndex,
      eventName: eventName,
      renterName: _currentRenter.name,
      org: (billingName != null && billingName.trim().isNotEmpty)
          ? billingName.trim()
          : (_currentRenter.organisationName ?? 'External'),
      startsAt: startsAtUtc,
      endsAt: endsAtUtc,
      attendees: attendees,
      totalPaise: q.totalPayablePaise,
      status: isInstant
          ? BookingStatus.paymentPending
          : BookingStatus.requested,
      needsPrincipal: venue.needsPrincipalAlways || attendees > 500,
      createdAt: _clock.nowUtc(),
      purpose: purpose,
    );
    _bookings.insert(0, detail);
    _bookingOwnerIds[detail.summary.id] = _currentRenterId;
    _idempotentBookings[idempotencyKey] = detail;
    return Result.ok(detail);
  }

  @override
  Future<Result<CancelEstimateDto, AppFailure>> estimateCancellation(
    String id,
  ) async {
    await _pause();
    return const Result.ok(
      CancelEstimateDto(
        refundPercent: 50,
        refundAmountPaise: 1856250,
        depositRefundPaise: 500000,
        explanation:
            'Cancelled between 48 hours and 7 days before start: 50% rental refund plus 100% security deposit.',
      ),
    );
  }

  @override
  Future<Result<BookingDetailDto, AppFailure>> cancelBooking({
    required String id,
    required String reason,
  }) async {
    await _pause();
    final idx = _bookings.indexWhere((b) => b.summary.id == id);
    if (idx < 0) {
      return const Result.err(NotFoundFailure(message: 'Booking not found.'));
    }
    final existing = _bookings[idx];
    final updated = BookingDetailDto(
      summary: BookingSummaryDto(
        id: existing.summary.id,
        referenceCode: existing.summary.referenceCode,
        venueId: existing.summary.venueId,
        venueName: existing.summary.venueName,
        eventName: existing.summary.eventName,
        renterName: existing.summary.renterName,
        organisationName: existing.summary.organisationName,
        startsAtUtc: existing.summary.startsAtUtc,
        endsAtUtc: existing.summary.endsAtUtc,
        attendees: existing.summary.attendees,
        totalPayablePaise: existing.summary.totalPayablePaise,
        status: BookingStatus.cancelled,
        needsPrincipal: existing.summary.needsPrincipal,
        createdAtUtc: existing.summary.createdAtUtc,
        venueThumbUrl: existing.summary.venueThumbUrl,
      ),
      purpose: existing.purpose,
      quote: existing.quote,
      checks: existing.checks,
      events: existing.events,
    );
    _bookings[idx] = updated;
    return Result.ok(updated);
  }

  // --- StaffAiRepository ---
  static const Set<String> _staffStopwords = <String>{
    'a',
    'an',
    'and',
    'approve',
    'are',
    'at',
    'available',
    'booking',
    'bookings',
    'can',
    'check',
    'college',
    'could',
    'date',
    'details',
    'do',
    'event',
    'events',
    'for',
    'free',
    'from',
    'how',
    'in',
    'internal',
    'is',
    'it',
    'me',
    'my',
    'need',
    'of',
    'on',
    'or',
    'please',
    'principal',
    'record',
    'reliable',
    'request',
    'requested',
    'requester',
    'review',
    'schedule',
    'should',
    'slot',
    'slots',
    'status',
    'tell',
    'the',
    'this',
    'to',
    'track',
    'user',
    'venue',
    'venues',
    'what',
    'when',
    'which',
    'who',
    'with',
    'would',
  };

  Set<String> _tokenizeMeaningful(String text) => RegExp('[A-Za-z0-9]{3,}')
      .allMatches(text)
      .map((m) => m.group(0)!.toLowerCase())
      .where((t) => !_staffStopwords.contains(t))
      .toSet();

  String _formatDateIso(DateTime wallDate) {
    final y = wallDate.year.toString().padLeft(4, '0');
    final m = wallDate.month.toString().padLeft(2, '0');
    final d = wallDate.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _formatHm(int minutesFromMidnight) {
    final hh = (minutesFromMidnight ~/ 60).toString().padLeft(2, '0');
    final mm = (minutesFromMidnight % 60).toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  List<Map<String, dynamic>> _computeFakeFreeWindows({
    required List<VenueDetailDto> venues,
    required List<DateTime> daysIstWall,
  }) {
    final windows = <Map<String, dynamic>>[];
    for (final day in daysIstWall) {
      if (day.weekday == DateTime.sunday) continue;
      final dateStr = _formatDateIso(day);
      for (final venue in venues) {
        final openMin =
            venue.summary.slug == 'indoor-stadium' ? 6 * 60 : 8 * 60;
        const closeMin = 20 * 60;

        final busy = <(int, int)>[];
        for (final b in _bookings) {
          if (b.summary.venueId != venue.summary.id) continue;
          if (!b.summary.status.isSlotBlocking) continue;
          final sIst = toIstWallClock(b.summary.startsAtUtc);
          final eIst = toIstWallClock(b.summary.endsAtUtc);
          final sDay = DateTime.utc(sIst.year, sIst.month, sIst.day);
          final eDay = DateTime.utc(eIst.year, eIst.month, eIst.day);
          final targetDay = DateTime.utc(day.year, day.month, day.day);
          if (eDay.isBefore(targetDay) || sDay.isAfter(targetDay)) continue;

          final startM = sDay.isBefore(targetDay)
              ? openMin
              : (sIst.hour * 60 + sIst.minute);
          final endM = eDay.isAfter(targetDay)
              ? closeMin
              : (eIst.hour * 60 + eIst.minute);
          final clampedS = startM < openMin ? openMin : startM;
          final clampedE = endM > closeMin ? closeMin : endM;
          if (clampedE > clampedS) {
            busy.add((clampedS, clampedE));
          }
        }
        busy.sort((a, b) => a.$1.compareTo(b.$1));

        var cursor = openMin;
        for (final slot in busy) {
          if (slot.$2 <= cursor) continue;
          if (slot.$1 >= closeMin) break;
          if (slot.$1 - cursor >= 60) {
            final gapEnd = slot.$1 < closeMin ? slot.$1 : closeMin;
            final hrs = ((gapEnd - cursor) / 60.0 * 10).round() / 10.0;
            final wStr = '${_formatHm(cursor)}–${_formatHm(gapEnd)} IST';
            windows.add(<String, dynamic>{
              'venue_id': venue.summary.id,
              'venue_name': venue.summary.name,
              'venue_slug': venue.summary.slug,
              'capacity': venue.summary.capacity,
              'date': dateStr,
              'start': _formatHm(cursor),
              'end': _formatHm(gapEnd),
              'window': wStr,
              'hours': hrs,
            });
          }
          if (slot.$2 > cursor) cursor = slot.$2;
        }
        if (closeMin - cursor >= 60) {
          final hrs = ((closeMin - cursor) / 60.0 * 10).round() / 10.0;
          final wStr = '${_formatHm(cursor)}–${_formatHm(closeMin)} IST';
          windows.add(<String, dynamic>{
            'venue_id': venue.summary.id,
            'venue_name': venue.summary.name,
            'venue_slug': venue.summary.slug,
            'capacity': venue.summary.capacity,
            'date': dateStr,
            'start': _formatHm(cursor),
            'end': _formatHm(closeMin),
            'window': wStr,
            'hours': hrs,
          });
        }
      }
    }
    return windows;
  }

  BookingDetailDto? _resolveFakeTargetBooking({
    required String query,
    String? bookingId,
    String? venueId,
    String? userId,
  }) {
    if (bookingId != null && bookingId.trim().isNotEmpty) {
      for (final b in _bookings) {
        if (b.summary.id == bookingId.trim() ||
            b.summary.referenceCode.toLowerCase() ==
                bookingId.trim().toLowerCase()) {
          return b;
        }
      }
      return null;
    }

    final refMatch = RegExp(
      r'\b(?:VH|SJB|BK)-[A-Z0-9-]{3,20}\b',
      caseSensitive: false,
    ).firstMatch(query);
    if (refMatch != null) {
      final refUpper = refMatch.group(0)!.toUpperCase();
      for (final b in _bookings) {
        if (b.summary.referenceCode.toUpperCase() == refUpper) {
          return b;
        }
      }
    }

    final qTokens = _tokenizeMeaningful(query);
    if (qTokens.isEmpty && userId == null) return null;

    BookingDetailDto? best;
    var bestScore = 0;
    final lowerQ = query.toLowerCase();
    final asksBooking = lowerQ.contains('booking') ||
        lowerQ.contains('request') ||
        lowerQ.contains('approve') ||
        lowerQ.contains('approval') ||
        lowerQ.contains('document');

    for (final b in _bookings) {
      if (venueId != null && b.summary.venueId != venueId) continue;
      if (userId != null && _bookingOwnerIds[b.summary.id] != userId) continue;
      final eventTokens = _tokenizeMeaningful(
        '${b.summary.eventName} ${b.purpose}',
      );
      final userTokens = _tokenizeMeaningful(
        '${b.summary.renterName} ${b.summary.organisationName}',
      );
      final venueTokens = _tokenizeMeaningful(b.summary.venueName);

      final eventOverlap = qTokens.intersection(eventTokens).length;
      final userOverlap = qTokens.intersection(userTokens).length;
      final venueOverlap = qTokens.intersection(venueTokens).length;
      final score = eventOverlap * 20 + userOverlap * 12 + venueOverlap * 8;

      if (score > bestScore &&
          (eventOverlap >= 1 ||
              (asksBooking &&
                  (venueOverlap >= 1 || userOverlap >= 1 || userId != null)))) {
        bestScore = score;
        best = b;
      }
    }
    return best;
  }

  UserProfileDto? _resolveFakeTargetUser({
    required String query,
    String? userId,
    BookingDetailDto? matchedBooking,
  }) {
    if (userId != null && userId.trim().isNotEmpty) {
      return _renterProfiles[userId.trim()];
    }
    if (matchedBooking != null) {
      final ownerId = _bookingOwnerIds[matchedBooking.summary.id];
      if (ownerId != null && _renterProfiles.containsKey(ownerId)) {
        return _renterProfiles[ownerId];
      }
      for (final p in _renterProfiles.values) {
        if (p.name.toLowerCase() ==
            matchedBooking.summary.renterName.toLowerCase()) {
          return p;
        }
      }
    }

    final emailMatch = RegExp(
      r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b',
    ).firstMatch(query);
    if (emailMatch != null) {
      final emailLower = emailMatch.group(0)!.toLowerCase();
      for (final p in _renterProfiles.values) {
        if (p.email?.toLowerCase() == emailLower) return p;
      }
    }

    final qTokens = _tokenizeMeaningful(query);
    if (qTokens.isEmpty) return null;

    UserProfileDto? best;
    var bestOverlap = 0;
    for (final p in _renterProfiles.values) {
      final candTokens = _tokenizeMeaningful(
        '${p.name} ${p.organisationName ?? ''}',
      );
      final overlap = qTokens.intersection(candTokens).length;
      if (overlap > bestOverlap) {
        bestOverlap = overlap;
        best = p;
      }
    }
    return bestOverlap >= 1 ? best : null;
  }

  Map<String, dynamic> _buildFakeUserTrackRecord(UserProfileDto profile) {
    final userBookings = _bookings.where((b) {
      final ownerId = _bookingOwnerIds[b.summary.id];
      return ownerId == profile.id ||
          (ownerId == null &&
              b.summary.renterName.toLowerCase() == profile.name.toLowerCase());
    }).toList(growable: false);

    final completed = userBookings
        .where((b) => b.summary.status == BookingStatus.completed)
        .length;
    final confirmed = userBookings
        .where((b) => b.summary.status == BookingStatus.confirmed)
        .length;
    final pending = userBookings
        .where(
          (b) => const {
            BookingStatus.requested,
            BookingStatus.underReview,
            BookingStatus.needsChanges,
            BookingStatus.approved,
            BookingStatus.paymentPending,
          }.contains(b.summary.status),
        )
        .length;
    final cancelled = userBookings
        .where((b) => b.summary.status == BookingStatus.cancelled)
        .length;
    final rejected = userBookings
        .where((b) => b.summary.status == BookingStatus.rejected)
        .length;

    final totalSpendPaise = userBookings
        .where(
          (b) =>
              b.summary.status == BookingStatus.confirmed ||
              b.summary.status == BookingStatus.completed,
        )
        .fold<int>(0, (acc, b) => acc + b.summary.totalPayablePaise);

    final recentEvents = userBookings
        .take(8)
        .map(
          (b) => <String, dynamic>{
            'booking_id': b.summary.id,
            'reference': b.summary.referenceCode,
            'title': b.summary.eventName,
            'venue_name': b.summary.venueName,
            'status': b.summary.status.wireValue,
            'date': _formatDateIso(toIstWallClock(b.summary.startsAtUtc)),
          },
        )
        .toList(growable: false);

    final reasons = <String>[
      for (final b in userBookings)
        if (b.rejectionReason != null && b.rejectionReason!.trim().isNotEmpty)
          '${b.summary.referenceCode} (${b.summary.status.wireValue}): ${b.rejectionReason}',
    ];

    return <String, dynamic>{
      'user_id': profile.id,
      'name': profile.name,
      'email': profile.email,
      'phone': profile.phone,
      'renter_type': profile.renterType.wireValue,
      'is_verified': profile.isVerified,
      'is_blocked': false,
      'organisation': profile.organisationName,
      'gstin': profile.gstin,
      'total_bookings': userBookings.length,
      'completed': completed,
      'confirmed': confirmed,
      'pending': pending,
      'cancelled': cancelled,
      'rejected': rejected,
      'total_spend_paise': totalSpendPaise,
      'total_spend_inr': formatInrFromPaise(totalSpendPaise),
      'recent_event_titles': recentEvents,
      'cancellation_or_rejection_reasons': reasons,
    };
  }

  @override
  Future<Result<StaffAiAskResponseDto, AppFailure>> ask({
    required String query,
    DateTime? date,
    String? month,
    String? venueId,
    String? bookingId,
    String? userId,
    List<Map<String, String>> history = const [],
  }) async {
    await _pause();
    final trimmed = query.trim();
    final nowIst = _clock.nowIst();

    final List<DateTime> daysIst;
    final DateTime rangeStartDay;
    if (date != null) {
      final parsedDate = formatIstDateParam(date).split('-').map(int.parse).toList();
      rangeStartDay = DateTime.utc(parsedDate[0], parsedDate[1], parsedDate[2]);
      daysIst = [rangeStartDay];
    } else if (month != null && RegExp(r'^\d{4}-\d{2}$').hasMatch(month.trim())) {
      final parts = month.trim().split('-').map(int.parse).toList();
      rangeStartDay = DateTime.utc(parts[0], parts[1]);
      final nextMonth = DateTime.utc(parts[0], parts[1] + 1);
      final nDays = nextMonth.difference(rangeStartDay).inDays;
      daysIst = [
        for (var i = 0; i < (nDays < 14 ? nDays : 14); i++)
          rangeStartDay.add(Duration(days: i)),
      ];
    } else {
      rangeStartDay = DateTime.utc(nowIst.year, nowIst.month, nowIst.day);
      daysIst = [for (var i = 0; i < 7; i++) rangeStartDay.add(Duration(days: i))];
    }

    var targetVenues = _venues;
    if (venueId != null && venueId.trim().isNotEmpty) {
      final filtered = _venues
          .where((v) => v.summary.id == venueId.trim() || v.summary.slug == venueId.trim())
          .toList(growable: false);
      if (filtered.isNotEmpty) targetVenues = filtered;
    } else {
      final lowerQ = trimmed.toLowerCase();
      final mentioned = _venues
          .where((v) => lowerQ.contains(v.summary.name.toLowerCase()))
          .toList(growable: false);
      if (mentioned.isNotEmpty) targetVenues = mentioned;
    }

    final freeWindows = _computeFakeFreeWindows(
      venues: targetVenues,
      daysIstWall: daysIst,
    );

    final matchedBooking = _resolveFakeTargetBooking(
      query: trimmed,
      bookingId: bookingId,
      venueId: venueId,
      userId: userId,
    );
    final targetUser = _resolveFakeTargetUser(
      query: trimmed,
      userId: userId,
      matchedBooking: matchedBooking,
    );
    final userTrackRecord =
        targetUser != null ? _buildFakeUserTrackRecord(targetUser) : null;

    Map<String, dynamic>? bookingFact;
    final actions = <StaffAiActionDto>[];
    if (matchedBooking != null) {
      final b = matchedBooking;
      final bDateIst = _formatDateIso(toIstWallClock(b.summary.startsAtUtc));
      bookingFact = <String, dynamic>{
        'id': b.summary.id,
        'reference': b.summary.referenceCode,
        'status': b.summary.status.wireValue,
        'venue_id': b.summary.venueId,
        'venue_name': b.summary.venueName,
        'starts_at_ist': formatDateTimeRangeIst(
          b.summary.startsAtUtc,
          b.summary.endsAtUtc,
        ),
        'date_ist': bDateIst,
        'attendees': b.summary.attendees,
        'total_paise': b.summary.totalPayablePaise,
        'total_inr': formatInrFromPaise(b.summary.totalPayablePaise),
        'needs_principal': b.summary.needsPrincipal,
        'renter_name': b.summary.renterName,
        'organisation': b.summary.organisationName,
        'event_details': <String, dynamic>{
          'title': b.summary.eventName,
          'purpose': b.purpose,
        },
        'automatic_checks': <Map<String, dynamic>>[
          for (final c in b.checks)
            <String, dynamic>{
              'status': c.passed ? 'pass' : (c.isWarning ? 'warn' : 'fail'),
              'title': c.label,
              'explanation': c.explanation,
            },
        ],
      };
      actions.addAll([
        StaffAiActionDto(
          label: 'Review ${b.summary.referenceCode}',
          route: '/requests/${b.summary.id}',
        ),
        StaffAiActionDto(
          label: 'Open ${b.summary.venueName} calendar',
          route: '/calendar?venue=${b.summary.venueId}&date=$bDateIst',
        ),
      ]);
    } else if (targetVenues.isNotEmpty) {
      final primaryV = targetVenues.first.summary;
      final startStr = _formatDateIso(daysIst.first);
      actions.addAll([
        StaffAiActionDto(
          label: 'Open ${primaryV.name} calendar',
          route: '/calendar?venue=${primaryV.id}&date=$startStr',
        ),
        StaffAiActionDto(
          label: 'Create internal event',
          route: '/calendar?venue=${primaryV.id}&date=$startStr&action=internal',
        ),
      ]);
    }

    final windowStart = _formatDateIso(daysIst.first);
    final windowEnd = _formatDateIso(daysIst.last);

    final verifiedFacts = <String, dynamic>{
      'window_start': windowStart,
      'window_end': windowEnd,
      'venues_checked': [for (final v in targetVenues) v.summary.name],
      'free_windows': freeWindows.take(20).toList(growable: false),
      'scheduled_bookings_count': _bookings.length,
      'active_blocks_count': 0,
      'booking': bookingFact,
      'user_track_record': userTrackRecord,
    };

    final summaryParts = <String>[];
    if (bookingFact != null) {
      summaryParts.add(
        'Booking **${bookingFact['reference']}** (**${matchedBooking!.summary.eventName}**) '
        'for **${bookingFact['venue_name']}** (${matchedBooking.purpose}) is currently '
        '**${matchedBooking.summary.status.wireValue.replaceAll('_', ' ')}** '
        '(${matchedBooking.summary.attendees} attendees · ${bookingFact['total_inr']}).',
      );
    }
    if (userTrackRecord != null) {
      summaryParts.add(
        'Requester **${userTrackRecord['name']}** '
        '(${userTrackRecord['organisation'] ?? 'External'}) has '
        '**${userTrackRecord['total_bookings']}** total booking(s): '
        '${userTrackRecord['completed']} completed, ${userTrackRecord['confirmed']} confirmed, '
        '${userTrackRecord['cancelled']} cancelled, ${userTrackRecord['rejected']} rejected '
        '(spend ${userTrackRecord['total_spend_inr']}).',
      );
    }
    if (freeWindows.isNotEmpty) {
      summaryParts.add(
        'Found **${freeWindows.length}** verified open slot window(s) between **$windowStart** and **$windowEnd**.',
      );
    }

    final mdLines = <String>[
      '### Summary',
      summaryParts.join(' '),
      if (freeWindows.isNotEmpty) ...[
        '',
        '### Available Free Windows',
        for (final w in freeWindows.take(8))
          '- **${w['venue_name']} (${w['date']}):** ${w['window']} (${w['hours']}h free)',
      ],
    ];

    final blocks = <Map<String, dynamic>>[
      <String, dynamic>{
        'kind': 'summary',
        'title': 'Summary',
        'body': summaryParts.join(' '),
        'items': const <Map<String, dynamic>>[],
        'badges': const <String>[],
      },
    ];
    if (bookingFact != null) {
      blocks.add(<String, dynamic>{
        'kind': 'metrics',
        'title': 'Live Verification Metrics',
        'items': <Map<String, dynamic>>[
          <String, dynamic>{
            'label': 'Reference',
            'value': bookingFact['reference'],
            'tone': 'navy',
          },
          <String, dynamic>{
            'label': 'Status',
            'value': matchedBooking!.summary.status.wireValue,
            'tone': 'amber',
          },
          <String, dynamic>{
            'label': 'Attendees',
            'value': '${matchedBooking.summary.attendees}',
            'tone': 'navy',
          },
          <String, dynamic>{
            'label': 'Total',
            'value': bookingFact['total_inr'],
            'tone': 'navy',
          },
        ],
        'badges': const <String>[],
      });
    } else if (userTrackRecord != null) {
      blocks.add(<String, dynamic>{
        'kind': 'metrics',
        'title': 'Live Verification Metrics',
        'items': <Map<String, dynamic>>[
          <String, dynamic>{
            'label': 'Total Bookings',
            'value': '${userTrackRecord['total_bookings']}',
            'tone': 'navy',
          },
          <String, dynamic>{
            'label': 'Completed',
            'value': '${userTrackRecord['completed']}',
            'tone': 'green',
          },
          <String, dynamic>{
            'label': 'Cancelled/Rejected',
            'value':
                '${(userTrackRecord['cancelled'] as int) + (userTrackRecord['rejected'] as int)}',
            'tone': 'amber',
          },
          <String, dynamic>{
            'label': 'Total Spend',
            'value': userTrackRecord['total_spend_inr'],
            'tone': 'navy',
          },
        ],
        'badges': const <String>[],
      });
    }
    if (userTrackRecord != null) {
      blocks.add(<String, dynamic>{
        'kind': 'profile_card',
        'title': 'Verified Requester Profile',
        'badges': <String>[
          if (userTrackRecord['is_verified'] == true) 'Verified' else 'Unverified',
        ],
        'items': <Map<String, dynamic>>[
          <String, dynamic>{
            'label': 'Requester',
            'value': userTrackRecord['name'],
            'tone': 'green',
          },
          if (userTrackRecord['organisation'] != null)
            <String, dynamic>{
              'label': 'Organisation',
              'value': userTrackRecord['organisation'],
              'tone': 'navy',
            },
          <String, dynamic>{
            'label': 'History',
            'value':
                '${userTrackRecord['completed']} completed · ${userTrackRecord['confirmed']} confirmed · ${userTrackRecord['pending']} pending',
            'detail':
                '${userTrackRecord['cancelled']} cancelled, ${userTrackRecord['rejected']} rejected · Spend ${userTrackRecord['total_spend_inr']}',
            'tone': 'navy',
          },
        ],
      });
    }
    if (freeWindows.isNotEmpty) {
      blocks.add(<String, dynamic>{
        'kind': 'slot_list',
        'title': 'Verified Free Time Windows (IST)',
        'items': <Map<String, dynamic>>[
          for (final w in freeWindows.take(10))
            <String, dynamic>{
              'label': w['venue_name'],
              'venue': w['venue_name'],
              'window': w['window'],
              'value': w['window'],
              'detail': '${w['date']} · ${w['hours']}h open · Cap ${w['capacity']}',
              'badge': 'Free',
              'tone': 'green',
            },
        ],
        'badges': const <String>[],
      });
    }
    if (actions.isNotEmpty) {
      blocks.add(<String, dynamic>{
        'kind': 'actions',
        'title': 'Recommended Actions',
        'items': <Map<String, dynamic>>[
          for (final a in actions)
            <String, dynamic>{'label': a.label, 'route': a.route, 'tone': 'navy'},
        ],
        'badges': const <String>[],
      });
    }

    return Result.ok(
      StaffAiAskResponseDto(
        query: query,
        formattedAnswer: mdLines.join('\n'),
        source: 'rules',
        blocks: blocks,
        actions: actions,
        verifiedFacts: verifiedFacts,
      ),
    );
  }

  @override
  Future<Result<StaffAiSummarizeResponseDto, AppFailure>> summarize({
    required String scope,
    DateTime? date,
    String? month,
    String? venueId,
  }) async {
    await _pause();
    final nowIst = _clock.nowIst();
    final List<DateTime> daysIst;
    final String periodLabel;

    if (scope == 'day') {
      final target = date != null
          ? formatIstDateParam(date).split('-').map(int.parse).toList()
          : [nowIst.year, nowIst.month, nowIst.day];
      final dayWall = DateTime.utc(target[0], target[1], target[2]);
      daysIst = [dayWall];
      periodLabel = _formatDateIso(dayWall);
    } else {
      final int yr;
      final int mo;
      if (month != null && RegExp(r'^\d{4}-\d{2}$').hasMatch(month.trim())) {
        final parts = month.trim().split('-').map(int.parse).toList();
        yr = parts[0];
        mo = parts[1];
      } else if (date != null) {
        final parts = formatIstDateParam(date).split('-').map(int.parse).toList();
        yr = parts[0];
        mo = parts[1];
      } else {
        yr = nowIst.year;
        mo = nowIst.month;
      }
      final firstDay = DateTime.utc(yr, mo);
      final nDays = DateTime.utc(yr, mo + 1).difference(firstDay).inDays;
      daysIst = [for (var i = 0; i < nDays; i++) firstDay.add(Duration(days: i))];
      periodLabel = '${yr.toString().padLeft(4, '0')}-${mo.toString().padLeft(2, '0')}';
    }

    final windowStart = daysIst.first;
    final windowEnd = daysIst.last;

    final filteredVenues = (venueId != null && venueId.trim().isNotEmpty)
        ? _venues.where((v) => v.summary.id == venueId.trim()).toList(growable: false)
        : _venues;

    final matchingBookings = _bookings.where((b) {
      if (venueId != null &&
          venueId.trim().isNotEmpty &&
          b.summary.venueId != venueId.trim()) {
        return false;
      }
      final sIst = toIstWallClock(b.summary.startsAtUtc);
      final eIst = toIstWallClock(b.summary.endsAtUtc);
      final sDay = DateTime.utc(sIst.year, sIst.month, sIst.day);
      final eDay = DateTime.utc(eIst.year, eIst.month, eIst.day);
      return !eDay.isBefore(windowStart) && !sDay.isAfter(windowEnd);
    }).toList(growable: false);

    final freeWindows = _computeFakeFreeWindows(
      venues: filteredVenues,
      daysIstWall: daysIst,
    );

    final confirmedCount = matchingBookings
        .where(
          (b) =>
              b.summary.status == BookingStatus.confirmed ||
              b.summary.status == BookingStatus.completed,
        )
        .length;
    final pendingCount = matchingBookings
        .where(
          (b) => const {
            BookingStatus.requested,
            BookingStatus.underReview,
            BookingStatus.needsChanges,
            BookingStatus.approved,
            BookingStatus.paymentPending,
          }.contains(b.summary.status),
        )
        .length;
    final totalAttendees = matchingBookings.fold<int>(
      0,
      (acc, b) => acc + b.summary.attendees,
    );
    final freeVenuesOrDays = scope == 'day'
        ? freeWindows.map((w) => w['venue_name']).toSet().length
        : freeWindows.map((w) => w['date']).toSet().length;

    final eventsSummary = matchingBookings
        .take(25)
        .map(
          (b) => <String, dynamic>{
            'booking_id': b.summary.id,
            'reference': b.summary.referenceCode,
            'title': b.summary.eventName,
            'venue_name': b.summary.venueName,
            'renter_name': b.summary.renterName,
            'status': b.summary.status.wireValue,
            'is_internal': false,
            'attendees': b.summary.attendees,
            'starts_at_ist': formatDateTimeRangeIst(
              b.summary.startsAtUtc,
              b.summary.endsAtUtc,
            ),
          },
        )
        .toList(growable: false);

    final dayHighlights = <String, dynamic>{
      'scope': scope,
      'period_label': periodLabel,
      'total_events': matchingBookings.length,
      'confirmed': confirmedCount,
      'pending': pendingCount,
      'internal': 0,
      'blocks': 0,
      'free_venues_or_days': freeVenuesOrDays,
      'total_attendees': totalAttendees,
      'events': eventsSummary,
      'block_items': const <Map<String, dynamic>>[],
      'free_windows_sample': freeWindows.take(15).toList(growable: false),
    };

    final summaryBody =
        'For **$periodLabel** ($scope summary), there are **${matchingBookings.length}** event(s) '
        '(**$confirmedCount** confirmed/completed, **$pendingCount** pending), '
        '**$totalAttendees** total attendees, and **$freeVenuesOrDays** '
        '${scope == 'day' ? 'venue(s) with open slots' : 'day(s) with open availability'}.';

    final actions = <StaffAiActionDto>[
      StaffAiActionDto(
        label: 'Open $scope calendar',
        route: scope == 'day'
            ? '/calendar?date=$periodLabel'
            : '/calendar?month=$periodLabel',
      ),
      if (pendingCount > 0)
        StaffAiActionDto(
          label: 'Review $pendingCount pending request(s)',
          route: '/requests',
        ),
    ];

    final blocks = <Map<String, dynamic>>[
      <String, dynamic>{
        'kind': 'summary',
        'title': 'Summary',
        'body': summaryBody,
        'items': const <Map<String, dynamic>>[],
        'badges': const <String>[],
      },
      <String, dynamic>{
        'kind': 'metrics',
        'title': '$periodLabel Operational Snapshot',
        'items': <Map<String, dynamic>>[
          <String, dynamic>{
            'label': 'Total Events',
            'value': '${matchingBookings.length}',
            'tone': 'navy',
          },
          <String, dynamic>{
            'label': 'Confirmed',
            'value': '$confirmedCount',
            'tone': 'green',
          },
          <String, dynamic>{
            'label': 'Pending',
            'value': '$pendingCount',
            'tone': pendingCount > 0 ? 'amber' : 'green',
          },
          <String, dynamic>{
            'label': scope == 'day' ? 'Free Venues' : 'Open Days',
            'value': '$freeVenuesOrDays',
            'tone': freeVenuesOrDays > 0 ? 'green' : 'red',
          },
          <String, dynamic>{
            'label': 'Attendees',
            'value': '$totalAttendees',
            'tone': 'navy',
          },
        ],
        'badges': const <String>[],
      },
      if (eventsSummary.isNotEmpty)
        <String, dynamic>{
          'kind': 'bullets',
          'title': 'Scheduled Events',
          'items': <Map<String, dynamic>>[
            for (final ev in eventsSummary.take(10))
              <String, dynamic>{
                'label': ev['title'],
                'badge': ev['reference'],
                'detail': '${ev['venue_name']} · ${ev['starts_at_ist']} · ${ev['attendees']} attendees',
                'tone': 'navy',
              },
          ],
          'badges': const <String>[],
        },
      if (freeWindows.isNotEmpty)
        <String, dynamic>{
          'kind': 'slot_list',
          'title': 'Open Availability Highlights (IST)',
          'items': <Map<String, dynamic>>[
            for (final w in freeWindows.take(10))
              <String, dynamic>{
                'label': w['venue_name'],
                'venue': w['venue_name'],
                'window': w['window'],
                'value': w['window'],
                'detail': '${w['date']} · ${w['hours']}h open',
                'badge': 'Free',
                'tone': 'green',
              },
          ],
          'badges': const <String>[],
        },
      <String, dynamic>{
        'kind': 'actions',
        'title': 'Actions',
        'items': <Map<String, dynamic>>[
          for (final a in actions)
            <String, dynamic>{'label': a.label, 'route': a.route, 'tone': 'navy'},
        ],
        'badges': const <String>[],
      },
    ];

    final mdLines = <String>[
      '### Summary',
      summaryBody,
      if (eventsSummary.isNotEmpty) ...[
        '',
        '### Scheduled Events',
        for (final ev in eventsSummary.take(10))
          '- **${ev['title']}** (${ev['reference']} · ${ev['venue_name']}) — ${ev['starts_at_ist']}',
      ],
    ];

    return Result.ok(
      StaffAiSummarizeResponseDto(
        scope: scope,
        periodLabel: periodLabel,
        formattedAnswer: mdLines.join('\n'),
        source: 'rules',
        blocks: blocks,
        dayHighlights: dayHighlights,
        actions: actions,
      ),
    );
  }

  // --- CustomiserRepository ---
  @override
  Future<Result<Map<String, dynamic>, AppFailure>> parseDescription(
    String description,
  ) async {
    await _pause();
    return const Result.ok({
      'event_type': 'conference',
      'occupancy': 450,
      'facilities': ['stage', 'projector', 'microphone'],
      'budget_paise': 4500000,
    });
  }

  @override
  Future<Result<List<CustomiserRecommendationDto>, AppFailure>> recommend(
    Map<String, dynamic> answers,
  ) async {
    await _pause();
    return Result.ok([
      CustomiserRecommendationDto(
        venue: _venues.first.summary,
        matchPercentage: 94,
        reasons: const [
          'Fits 600 guests comfortably inside the 1,000-seat hall.',
          'Includes full stage, wireless mics, and green rooms.',
          'Available on your preferred Saturday window.',
        ],
        estimatedTotalPaise: 4880800,
        suggestedAddonIds: const ['addon-chairs', 'addon-wireless-mic'],
        missingPreferencePrompt:
            'You did not mention dedicated generator backup. Include it?',
      ),
      CustomiserRecommendationDto(
        venue: _venues[2].summary,
        matchPercentage: 78,
        reasons: const [
          'Matches projection and sound setup inside budget.',
        ],
        estimatedTotalPaise: 1120000,
      ),
    ]);
  }

  List<Map<String, dynamic>> _buildConciergeBlocks({
    required String summaryBody,
    required List<CustomiserAskMatchDto> matches,
    required bool needsClarification,
    required List<ClarifyingQuestionDto> clarifyingQuestions,
  }) {
    final blocks = <Map<String, dynamic>>[];
    if (needsClarification && clarifyingQuestions.isNotEmpty) {
      blocks.add(<String, dynamic>{
        'kind': 'clarification',
        'title': 'Confirmation needed',
        'body': 'Confirm your activity setup and timing before locking in a venue:',
        'badges': const <String>['Needs confirmation'],
        'items': <Map<String, dynamic>>[
          for (final q in clarifyingQuestions)
            for (final opt in q.options)
              <String, dynamic>{
                'label': opt.label,
                'detail': q.question,
                'badge': opt.intent,
                'intent': opt.intent,
                'query_append': opt.queryAppend,
                'tone': 'amber',
              },
        ],
      });
    }
    blocks.add(<String, dynamic>{
      'kind': 'summary',
      'title': 'Summary',
      'body': summaryBody,
      'items': const <Map<String, dynamic>>[],
      'badges': const <String>[],
    });
    if (matches.isNotEmpty) {
      blocks.add(<String, dynamic>{
        'kind': 'bullets',
        'title': needsClarification ? 'Options & Venue Preview' : 'Why This Matches',
        'items': <Map<String, dynamic>>[
          for (final m in matches.take(3))
            <String, dynamic>{
              'label': m.venue.name,
              'badge': '${m.matchPercent}% match',
              'detail':
                  'Capacity ${m.venue.capacity} · Est. ${formatInrFromPaise(m.estimatedCostPaise)}'
                  '${m.reasons.isNotEmpty ? ' · ${m.reasons.first}' : ''}',
              'tone': m.matchPercent >= 80 ? 'green' : 'navy',
            },
        ],
        'badges': const <String>[],
      });
      final top = matches.first;
      blocks.add(<String, dynamic>{
        'kind': 'actions',
        'title': 'Recommended Actions',
        'items': <Map<String, dynamic>>[
          <String, dynamic>{
            'label': 'View ${top.redirectTarget.name}',
            'route': top.redirectTarget.detailPath,
            'tone': 'navy',
          },
          <String, dynamic>{
            'label': 'Book ${top.redirectTarget.name}',
            'route': top.redirectTarget.bookPath,
            'tone': 'green',
          },
        ],
        'badges': const <String>[],
      });
    }
    return blocks;
  }

  @override
  Future<Result<CustomiserAskResponseDto, AppFailure>> askConcierge(
    String query, {
    List<Map<String, String>> history = const [],
    String? confirmedIntent,
  }) async {
    await _pause();
    final trimmed = query.trim();
    final priorUserMsgs = history
        .where((m) => (m['role'] ?? '').trim().toLowerCase() == 'user')
        .map((m) => (m['content'] ?? '').trim())
        .where((c) => c.isNotEmpty)
        .toList(growable: false);
    final combined = <String>[...priorUserMsgs, trimmed].join(' ').trim();
    final lower = trimmed.toLowerCase();
    final combinedLower = combined.toLowerCase();

    final guestRe = RegExp(
      r'\b(\d{1,4})\s*(?:guests?|people|attendees?|participants?|players?|students?|seats?|seat|pax)?\b',
    );
    final guestMatch =
        guestRe.firstMatch(lower) ?? guestRe.firstMatch(combinedLower);
    final parsedGuests =
        guestMatch != null ? int.tryParse(guestMatch.group(1)!) : null;

    final budgetRe = RegExp(r'(?:rs\.?|₹|inr)\s*([\d,]+)');
    final budgetMatch =
        budgetRe.firstMatch(lower) ?? budgetRe.firstMatch(combinedLower);
    final parsedBudgetPaise = budgetMatch != null
        ? (int.tryParse(budgetMatch.group(1)!.replaceAll(',', '')) ?? 0) * 100
        : null;

    final hasDateOrDuration = RegExp(
      r'\b(?:today|tomorrow|saturday|sunday|monday|tuesday|wednesday|thursday|friday|'
      r'next\s+\w+|half[\s-]*day|full[\s-]*day|\d+\s*(?:hours?|hrs?)|'
      r'\d{1,2}\s*(?:am|pm)|morning|afternoon|evening|\d{4}-\d{2}-\d{2})\b',
    ).hasMatch(combinedLower);

    final durationHours = combinedLower.contains('full day') ||
            combinedLower.contains('full-day') ||
            (confirmedIntent ?? '').toLowerCase().contains('full_day')
        ? 8
        : (combinedLower.contains('half day') ||
                combinedLower.contains('half-day') ||
                combinedLower.contains('morning') ||
                combinedLower.contains('4 hour') ||
                (confirmedIntent ?? '').toLowerCase().contains('half_day')
            ? 4
            : null);

    VenueDetailDto bySlug(String slug) => _venues.firstWhere(
          (v) => v.summary.slug == slug,
          orElse: () => _venues.first,
        );

    VenueRedirectTargetDto redirectFor(VenueDetailDto d) =>
        VenueRedirectTargetDto(
          venueId: d.summary.id,
          slug: d.summary.slug,
          name: d.summary.name,
          detailPath: '/venues/${d.summary.slug}',
          bookPath: '/venues/${d.summary.slug}/book',
          category: d.summary.category,
          campusLocation: d.summary.campusLocation,
          capacity: d.summary.capacity,
          coverUrl: d.summary.coverMedia.cardUrl,
        );

    final intentLower = (confirmedIntent ?? '').trim().toLowerCase();
    final hasConfirmedIntent = intentLower.isNotEmpty;

    final isRulesQuestion = lower.contains('rule') ||
        lower.contains('footwear') ||
        lower.contains('shoe') ||
        lower.contains('food') ||
        lower.contains('limit') ||
        lower.contains('occupancy') ||
        lower.contains('policy');

    final sportsPattern = RegExp(
      r'\b(?:indoor\s+stadium|indor\s+stadium|badminton|table\s+tennis|tt|'
      'play|playing|game|games|sports?|tournament|match|matches|court|'
      r'athletics?|indoor\s+games?)\b',
    );
    final mentionsIndoorStadiumOrSports =
        sportsPattern.hasMatch(combinedLower);

    final isIndoorStadiumIntent = intentLower.contains('sports') ||
        intentLower.contains('stadium');
    final isSeminarIntent = intentLower.contains('seminar');
    final isAuditoriumIntent = intentLower.contains('auditorium');

    final isIndoorStadiumQuery = isIndoorStadiumIntent ||
        (!isSeminarIntent && !isAuditoriumIntent && mentionsIndoorStadiumOrSports);

    final isSeminarQuery = isSeminarIntent ||
        (!isIndoorStadiumQuery &&
            !isAuditoriumIntent &&
            (combinedLower.contains('cse') ||
                combinedLower.contains('csc') ||
                combinedLower.contains('seminar') ||
                combinedLower.contains('workshop') ||
                combinedLower.contains('tech') ||
                combinedLower.contains('120')));

    final isAuditoriumQuery = isAuditoriumIntent ||
        (!isIndoorStadiumQuery &&
            !isSeminarQuery &&
            (combinedLower.contains('auditorium') ||
                combinedLower.contains('900') ||
                combinedLower.contains('stage lighting') ||
                combinedLower.contains('green room') ||
                combinedLower.contains('cultural') ||
                (parsedGuests != null && parsedGuests >= 400)));

    if (isIndoorStadiumQuery &&
        isRulesQuestion &&
        !combinedLower.contains('tournament') &&
        !combinedLower.contains('play') &&
        !combinedLower.contains('game')) {
      final stadium = bySlug('indoor-stadium');
      final match = CustomiserAskMatchDto(
        venue: stadium.summary,
        matchPercent: 98,
        reasons: const [
          'Maximum spectator & participant capacity: 800 guests.',
          'Operating hours: Mon–Sat · 06:00 am to 08:00 pm IST.',
          'Hardwood championship court with tournament lighting & scoreboard.',
        ],
        estimatedCostPaise: stadium.summary.halfDayRatePaise,
        rulesNote:
            'Non-marking athletic footwear is mandatory on the hardwood court. No food or open beverages are permitted inside the court surface.',
        redirectTarget: redirectFor(stadium),
        prefillAttendees: parsedGuests ?? 120,
        prefillEventType: 'sports',
        prefillLayout: 'theatre',
      );
      const answer =
          'Here are the occupancy limits and campus rules for **Indoor Stadium**:\n'
          '• **Occupancy limit:** Up to 800 total participants and gallery spectators.\n'
          '• **Footwear policy:** Non-marking athletic footwear is strictly mandatory on the hardwood court surface.\n'
          '• **Food & beverages:** No food, snacks, or open beverages are allowed on the playing court; refreshments must stay in the spectator concourse.\n'
          '• **Operating hours:** Mon–Sat, 06:00 am to 08:00 pm IST (cleaning fee ₹1,800).';
      return Result.ok(
        CustomiserAskResponseDto(
          answer: answer,
          matches: [match],
          redirectTargets: [match.redirectTarget],
          source: 'rules',
          extractedFields: const {'venue_slug': 'indoor-stadium'},
          blocks: _buildConciergeBlocks(
            summaryBody:
                'Indoor Stadium holds up to 800 participants & spectators (Mon–Sat, 06:00 am–08:00 pm IST). Non-marking footwear is mandatory.',
            matches: [match],
            needsClarification: false,
            clarifyingQuestions: const [],
          ),
        ),
      );
    }

    final smallHeadcountTension = parsedGuests != null && parsedGuests <= 120;
    final missingCoreDetails = parsedGuests == null || !hasDateOrDuration;
    final shouldClarify = !hasConfirmedIntent &&
        priorUserMsgs.isEmpty &&
        !isRulesQuestion &&
        (isIndoorStadiumQuery || isAuditoriumQuery) &&
        (smallHeadcountTension || missingCoreDetails);

    final clarifyingQuestions = <ClarifyingQuestionDto>[];
    if (shouldClarify) {
      final occLabel = parsedGuests ?? (isIndoorStadiumQuery ? 60 : 100);
      if (isIndoorStadiumQuery) {
        clarifyingQuestions.add(
          ClarifyingQuestionDto(
            id: 'activity_venue_setup',
            question:
                'How many participants & what activity setup should I lock in?',
            options: [
              ClarifyingOptionDto(
                label:
                    '~$occLabel players for Indoor Sports / Badminton -> Indoor Stadium',
                queryAppend:
                    'Indoor sports or badminton at Indoor Stadium for $occLabel players',
                intent: 'sports_indoor_stadium',
              ),
              ClarifyingOptionDto(
                label:
                    '~$occLabel attendees for a Technical Seminar / Meeting -> CSC Seminar Hall/Department Seminar Hall',
                queryAppend:
                    'Technical seminar or meeting at CSC Seminar Hall for $occLabel attendees',
                intent: 'seminar_hall',
              ),
              const ClarifyingOptionDto(
                label: 'Keep open & add event date + hours',
                queryAppend: 'next Saturday from 9am to 1pm (4 hours)',
                intent: 'add_details',
              ),
            ],
          ),
        );
      } else {
        clarifyingQuestions.add(
          ClarifyingQuestionDto(
            id: 'activity_venue_setup',
            question:
                'How many participants & what activity setup should I lock in?',
            options: [
              ClarifyingOptionDto(
                label:
                    '~$occLabel guests for Stage / Cultural / Convocation -> Main Auditorium',
                queryAppend:
                    'Stage event at Main Auditorium for $occLabel guests',
                intent: 'auditorium',
              ),
              ClarifyingOptionDto(
                label:
                    '~$occLabel attendees for a Technical Seminar / Meeting -> CSC Seminar Hall/Department Seminar Hall',
                queryAppend:
                    'Technical seminar or meeting at CSC Seminar Hall for $occLabel attendees',
                intent: 'seminar_hall',
              ),
              const ClarifyingOptionDto(
                label: 'Keep open & add event date + hours',
                queryAppend: 'next Saturday from 9am to 1pm (4 hours)',
                intent: 'add_details',
              ),
            ],
          ),
        );
      }

      if (!hasDateOrDuration) {
        clarifyingQuestions.add(
          const ClarifyingQuestionDto(
            id: 'schedule_details',
            question: 'What date and time window do you need?',
            options: [
              ClarifyingOptionDto(
                label: 'Half-day morning (9:00 AM – 1:00 PM IST)',
                queryAppend: 'next Saturday morning 9am to 1pm (4 hours)',
                intent: 'schedule_half_day',
              ),
              ClarifyingOptionDto(
                label: 'Full-day (9:00 AM – 5:00 PM IST)',
                queryAppend: 'next Saturday full day 9am to 5pm (8 hours)',
                intent: 'schedule_full_day',
              ),
            ],
          ),
        );
      }
    }

    if (isIndoorStadiumQuery) {
      final stadium = bySlug('indoor-stadium');
      final deptHall = bySlug('department-seminar-hall');
      final attendees = parsedGuests ?? 60;
      final matches = [
        CustomiserAskMatchDto(
          venue: stadium.summary,
          matchPercent: 96,
          reasons: [
            'Purpose-built championship hardwood indoor court ideal for badminton, table tennis, and indoor games.',
            'Comfortably hosts $attendees players plus up to 800 spectators.',
            'Includes electronic scoreboard and tournament-grade overhead lighting.',
          ],
          estimatedCostPaise: durationHours == 8
              ? stadium.summary.fullDayRatePaise
              : stadium.summary.halfDayRatePaise,
          rulesNote:
              'Non-marking athletic footwear mandatory on court surface. No food or open drinks on the court.',
          redirectTarget: redirectFor(stadium),
          suggestedAddonIds: const ['addon-wireless-mic', 'addon-tables'],
          prefillAttendees: attendees,
          prefillEventType: 'sports',
          prefillLayout: 'theatre',
        ),
        CustomiserAskMatchDto(
          venue: deptHall.summary,
          matchPercent: 72,
          reasons: const [
            '60-seat instant-booking hall suitable for player briefings or indoor table-tennis side draws.',
          ],
          estimatedCostPaise: deptHall.summary.halfDayRatePaise,
          rulesNote:
              'Instant booking holds the slot for 15 minutes during checkout.',
          redirectTarget: redirectFor(deptHall),
          prefillAttendees: attendees.clamp(1, 60),
          prefillEventType: 'sports',
          prefillLayout: 'classroom',
        ),
      ];
      final summaryText = shouldClarify
          ? 'Your request for $attendees participants could match Indoor Stadium for sports/playing or a seminar hall. Please confirm your setup and schedule below.'
          : 'Indoor Stadium is the top campus fit for indoor sports/playing with $attendees participants.';
      final answer = shouldClarify
          ? '### Confirmation needed\n'
              'Your request for **$attendees people** could match multiple venue setups. '
              'Please confirm your activity type and schedule before locking in the final venue:\n\n'
              '1. **Indoor Stadium** (96% match · Capacity 800 · Est. ${formatInrFromPaise(matches.first.estimatedCostPaise)})\n'
              '2. **Department Seminar Hall** (72% match · Capacity 60 · Est. ${formatInrFromPaise(matches[1].estimatedCostPaise)})'
          : 'For indoor games or sports with **$attendees participants**, **Indoor Stadium** is the best campus fit:\n'
              '• **Court & equipment fit:** Hardwood indoor courts with tournament lighting and an electronic scoreboard.\n'
              '• **Capacity:** Handles $attendees active players easily with gallery seating for up to 800 spectators.\n'
              '• **Important rule:** All players must wear non-marking athletic footwear on the court surface.';
      return Result.ok(
        CustomiserAskResponseDto(
          answer: answer,
          matches: matches,
          redirectTargets: matches.map((m) => m.redirectTarget).toList(),
          source: 'rules',
          extractedFields: {
            'event_type': 'sports',
            'occupancy': attendees,
            if (durationHours != null) 'duration_hours': durationHours,
          },
          needsClarification: shouldClarify,
          clarifyingQuestions: clarifyingQuestions,
          blocks: _buildConciergeBlocks(
            summaryBody: summaryText,
            matches: matches,
            needsClarification: shouldClarify,
            clarifyingQuestions: clarifyingQuestions,
          ),
        ),
      );
    }

    if (isSeminarQuery) {
      final preferDept = intentLower.contains('dept') ||
          (parsedGuests != null && parsedGuests <= 60 && !combinedLower.contains('csc') && !combinedLower.contains('cse'));
      final csc = bySlug('csc-seminar-hall');
      final dept = bySlug('department-seminar-hall');
      final primary = preferDept ? dept : csc;
      final secondary = preferDept ? csc : dept;
      final attendees = parsedGuests ?? (preferDept ? 60 : 120);
      final matches = [
        CustomiserAskMatchDto(
          venue: primary.summary,
          matchPercent: 97,
          reasons: [
            '${primary.summary.capacity}-seat AC seminar hall at ${primary.summary.campusLocation}.',
            'Equipped with projection, podium mic, and campus Wi-Fi for technical workshops.',
            'Half-day rental ${formatInrFromPaise(primary.summary.halfDayRatePaise)} · Full-day ${formatInrFromPaise(primary.summary.fullDayRatePaise)}.',
          ],
          estimatedCostPaise: durationHours == 8
              ? primary.summary.fullDayRatePaise
              : primary.summary.halfDayRatePaise,
          rulesNote:
              'Technical AV setup check is available 45 minutes prior to start time.',
          redirectTarget: redirectFor(primary),
          suggestedAddonIds: const ['addon-wireless-mic', 'addon-podium'],
          prefillAttendees: attendees.clamp(1, primary.summary.capacity),
          prefillEventType: 'workshop',
          prefillLayout: 'classroom',
        ),
        CustomiserAskMatchDto(
          venue: secondary.summary,
          matchPercent: 84,
          reasons: [
            '${secondary.summary.capacity}-seat AC seminar hall (${secondary.summary.bookingMode.wireValue} booking).',
          ],
          estimatedCostPaise: secondary.summary.halfDayRatePaise,
          rulesNote: secondary.rules.isNotEmpty ? secondary.rules.first : null,
          redirectTarget: redirectFor(secondary),
          prefillAttendees: attendees.clamp(1, secondary.summary.capacity),
          prefillEventType: 'workshop',
          prefillLayout: 'classroom',
        ),
      ];
      return Result.ok(
        CustomiserAskResponseDto(
          answer:
              '**${primary.summary.name}** directly matches your tech workshop or seminar brief:\n'
              '• **Capacity & comfort:** ${primary.summary.capacity} seats with central air conditioning.\n'
              '• **AV & connectivity:** High-lumen projection, podium mic system, and Gigabit campus Wi-Fi.\n'
              '• **Pricing:** Half-day base rate ${formatInrFromPaise(primary.summary.halfDayRatePaise)} or full-day ${formatInrFromPaise(primary.summary.fullDayRatePaise)}.',
          matches: matches,
          redirectTargets: matches.map((m) => m.redirectTarget).toList(),
          source: 'rules',
          extractedFields: {
            'event_type': 'workshop',
            'occupancy': attendees,
            if (durationHours != null) 'duration_hours': durationHours,
          },
          blocks: _buildConciergeBlocks(
            summaryBody:
                '${primary.summary.name} (${primary.summary.capacity} seats) is the strongest match for $attendees attendees.',
            matches: matches,
            needsClarification: false,
            clarifyingQuestions: const [],
          ),
        ),
      );
    }

    if (isAuditoriumQuery) {
      final aud = bySlug('main-auditorium');
      final attendees = parsedGuests ?? 900;
      final halfDayCost = aud.summary.halfDayRatePaise + aud.cleaningFeePaise;
      final withinBudget =
          parsedBudgetPaise == null || halfDayCost <= parsedBudgetPaise;
      final match = CustomiserAskMatchDto(
        venue: aud.summary,
        matchPercent: withinBudget ? 95 : 88,
        reasons: [
          '1,000-seat flagship hall comfortably accommodates $attendees guests.',
          'Includes full proscenium stage, stage lighting, line-array sound, and 2 backstage green rooms.',
          'Half-day rental ₹30,000 fits well under a ₹50,000 ceiling; full-day base is ₹52,000.',
        ],
        estimatedCostPaise: durationHours == 8
            ? aud.summary.fullDayRatePaise
            : aud.summary.halfDayRatePaise,
        rulesNote:
            'Events over 500 guests require Principal approval. No food inside tiered seating; external AV rigs must be inspected 2 hours prior.',
        redirectTarget: redirectFor(aud),
        suggestedAddonIds: const ['addon-wireless-mic', 'addon-lighting'],
        prefillAttendees: attendees.clamp(1, 1000),
        prefillEventType: 'cultural',
        prefillLayout: 'theatre',
      );
      final summaryText = shouldClarify
          ? 'Main Auditorium fits up to 1,000 guests; please confirm whether you need a stage event or a smaller seminar hall and your schedule.'
          : 'Main Auditorium (1,000 seats) is the top campus match for $attendees guests with stage lighting and green rooms.';
      return Result.ok(
        CustomiserAskResponseDto(
          answer: shouldClarify
              ? '### Confirmation needed\n'
                  'Your request for **$attendees guests** could match **Main Auditorium** or a smaller seminar hall. Confirm your activity setup and schedule below.'
              : '**Main Auditorium** is the ideal campus venue for **$attendees students** with stage lighting and green rooms:\n'
                  '• **Seating & stage:** 1,000-seat acoustic auditorium with full proscenium stage and 2 backstage green rooms.\n'
                  '• **Budget guidance:** Half-day rental is ₹30,000 (+ ₹2,000 cleaning & GST, under ₹50,000); full-day base rental is ₹52,000.\n'
                  '• **Approval & rules:** Attendance above 500 triggers Principal review; no food or open drinks inside the tiered seating.',
          matches: [match],
          redirectTargets: [match.redirectTarget],
          source: 'rules',
          extractedFields: {
            'event_type': 'cultural',
            'occupancy': attendees,
            if (parsedBudgetPaise != null) 'budget_paise': parsedBudgetPaise,
            if (durationHours != null) 'duration_hours': durationHours,
          },
          needsClarification: shouldClarify,
          clarifyingQuestions: clarifyingQuestions,
          blocks: _buildConciergeBlocks(
            summaryBody: summaryText,
            matches: [match],
            needsClarification: shouldClarify,
            clarifyingQuestions: clarifyingQuestions,
          ),
        ),
      );
    }

    // General smart fallback across seeded venues
    final attendees = parsedGuests ?? 100;
    final candidates =
        _venues.where((v) => v.summary.capacity >= attendees).toList();
    final ordered = candidates.isNotEmpty
        ? (candidates
          ..sort((a, b) => a.summary.capacity.compareTo(b.summary.capacity)))
        : _venues;
    final top = ordered.take(2).toList();
    final matches = [
      for (var i = 0; i < top.length; i++)
        CustomiserAskMatchDto(
          venue: top[i].summary,
          matchPercent: i == 0 ? 92 : 84,
          reasons: [
            'Fits up to ${top[i].summary.capacity} guests at ${top[i].summary.campusLocation}.',
            'Operating hours: ${top[i].operatingHoursLabel}.',
          ],
          estimatedCostPaise: durationHours == 8
              ? top[i].summary.fullDayRatePaise
              : top[i].summary.halfDayRatePaise,
          rulesNote: top[i].rules.isNotEmpty ? top[i].rules.join(' ') : null,
          redirectTarget: redirectFor(top[i]),
          prefillAttendees: attendees.clamp(1, top[i].summary.capacity),
          prefillLayout: attendees <= 60 ? 'classroom' : 'theatre',
        ),
    ];

    return Result.ok(
      CustomiserAskResponseDto(
        answer:
            'Based on "$trimmed", here are the strongest campus venue matches for around **$attendees guests**:\n'
            '• **Top pick:** ${top.first.summary.name} (${top.first.summary.capacity} seats, ${top.first.summary.campusLocation}).\n'
            '• **Operating hours:** ${top.first.operatingHoursLabel}.\n'
            '• Open any venue below to inspect photos, rules, and live calendar slots.',
        matches: matches,
        redirectTargets: matches.map((m) => m.redirectTarget).toList(),
        source: 'rules',
        extractedFields: {'occupancy': attendees},
        blocks: _buildConciergeBlocks(
          summaryBody:
              '${top.first.summary.name} (${top.first.summary.capacity} seats) is the top campus match for ~$attendees guests.',
          matches: matches,
          needsClarification: false,
          clarifyingQuestions: const [],
        ),
      ),
    );
  }

  // --- FormsRepository ---
  @override
  Future<Result<FormDefinitionDto, AppFailure>> getPublishedForm(
    FormKey key,
  ) async {
    await _pause();
    if (key == FormKey.profile) {
      return const Result.ok(
        FormDefinitionDto(
          key: FormKey.profile,
          version: 1,
          title: 'Organisation & Billing Profile',
          sections: [
            FormSectionDto(
              id: 'sec-org',
              title: 'Organisation details',
              fields: [
                FormFieldDto(
                  key: 'organisation_name',
                  type: 'text',
                  label: 'Organisation or institution name',
                  required: true,
                  mapsTo: 'organisation_name',
                ),
                FormFieldDto(
                  key: 'gstin',
                  type: 'text',
                  label: 'GSTIN (optional)',
                  helpText: 'Provide for a GST tax invoice with input credit.',
                  mapsTo: 'gstin',
                ),
                FormFieldDto(
                  key: 'org_description',
                  type: 'long_text',
                  label: 'About your organisation',
                  mapsTo: 'org_description',
                ),
              ],
            ),
          ],
        ),
      );
    }

    return const Result.ok(
      FormDefinitionDto(
        key: FormKey.customiser,
        version: 1,
        title: 'Plan your event',
        sections: [
          FormSectionDto(
            id: 'sec-event',
            title: 'Event',
            description: 'What kind of gathering are you planning?',
            fields: [
              FormFieldDto(
                key: 'event_type',
                type: 'single_choice',
                label: 'Event format',
                required: true,
                options: [
                  FormOptionDto(
                    value: 'conference',
                    label: 'Conference or Symposium',
                    iconKey: 'conference',
                  ),
                  FormOptionDto(
                    value: 'cultural',
                    label: 'Cultural Showcase',
                    iconKey: 'auditorium',
                  ),
                  FormOptionDto(
                    value: 'workshop',
                    label: 'Technical Workshop',
                    iconKey: 'seminar_hall',
                  ),
                  FormOptionDto(
                    value: 'sports',
                    label: 'Sports Tournament',
                    iconKey: 'sports',
                  ),
                ],
              ),
            ],
          ),
          FormSectionDto(
            id: 'sec-audience',
            title: 'Audience',
            fields: [
              FormFieldDto(
                key: 'occupancy',
                type: 'slider',
                label: 'Expected attendance',
                required: true,
                min: 20,
                max: 1000,
                step: 10,
                unitLabel: 'guests',
              ),
            ],
          ),
          FormSectionDto(
            id: 'sec-tech',
            title: 'Stage & Tech',
            fields: [
              FormFieldDto(
                key: 'facilities',
                type: 'multi_choice',
                label: 'Facilities required',
                options: [
                  FormOptionDto(value: 'microphone', label: 'Microphones'),
                  FormOptionDto(value: 'projector', label: '4K Projector'),
                  FormOptionDto(value: 'live_streaming', label: 'Live Streaming'),
                  FormOptionDto(value: 'stage', label: 'Stage Rig'),
                ],
              ),
              FormFieldDto(
                key: 'needs_ac',
                type: 'toggle',
                label: 'Air conditioning required',
                helpText: 'Recommended for afternoon conferences.',
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --- StaffRepository ---
  @override
  Future<Result<StaffDashboardDto, AppFailure>> getDashboard() async {
    await _pause();
    final pending = _bookings
        .where(
          (b) =>
              b.summary.status == BookingStatus.requested ||
              b.summary.status == BookingStatus.underReview,
        )
        .map((b) => b.summary)
        .toList();
    final today = _bookings
        .where((b) => b.summary.status == BookingStatus.confirmed)
        .map((b) => b.summary)
        .toList();
    return Result.ok(
      StaffDashboardDto(
        kpis: const [
          KpiMetricDto(
            label: 'Awaiting decision',
            valueLabel: '4',
            deltaLabel: '2 flagged Needs Principal',
            deltaPositive: true,
            sparkline: [3, 5, 4, 6, 3, 5, 4],
          ),
          KpiMetricDto(
            label: 'Confirmed this month',
            valueLabel: '18',
            deltaLabel: '+22% vs last month',
            deltaPositive: true,
            sparkline: [8, 10, 12, 14, 15, 16, 18],
          ),
          KpiMetricDto(
            label: 'Gross revenue (MTD)',
            valueLabel: '₹4,82,500',
            deltaLabel: 'Excl. ₹90,000 refundable deposits',
            deltaPositive: true,
            sparkline: [12, 18, 25, 31, 38, 44, 48],
          ),
          KpiMetricDto(
            label: 'Median response',
            valueLabel: '6.4 hrs',
            deltaLabel: 'Well inside 48 hr SLA',
            deltaPositive: true,
            sparkline: [14, 12, 10, 9, 8, 7, 6.4],
          ),
        ],
        pendingQueue: pending,
        todaySchedule: today,
        executiveSummary:
            'Four requests await review, led by Rotary Club of Kengeri requesting the Main Auditorium for 600 guests.',
      ),
    );
  }

  @override
  Future<Result<CursorPage<BookingSummaryDto>, AppFailure>> listStaffQueue({
    BookingStatus? status,
    bool? needsPrincipal,
  }) async {
    await _pause();
    final items = _bookings
        .map((b) => b.summary)
        .where((s) {
          if (status != null && s.status != status) return false;
          if (needsPrincipal != null && s.needsPrincipal != needsPrincipal) {
            return false;
          }
          return true;
        })
        .toList();
    return Result.ok(CursorPage(items: items, totalCount: items.length));
  }

  @override
  Future<Result<BookingDetailDto, AppFailure>> decideBooking({
    required String bookingId,
    required ApprovalDecision decision,
    String? note,
    String? conditions,
    String? reason,
  }) async {
    await _pause();
    final idx = _bookings.indexWhere((b) => b.summary.id == bookingId);
    if (idx < 0) {
      return const Result.err(NotFoundFailure(message: 'Booking not found.'));
    }
    final existing = _bookings[idx];
    final nextStatus = switch (decision) {
      ApprovalDecision.approve ||
      ApprovalDecision.approveWithConditions =>
        BookingStatus.approved,
      ApprovalDecision.requestChanges => BookingStatus.needsChanges,
      ApprovalDecision.reject => BookingStatus.rejected,
      ApprovalDecision.forward => BookingStatus.underReview,
    };

    final updated = BookingDetailDto(
      summary: BookingSummaryDto(
        id: existing.summary.id,
        referenceCode: existing.summary.referenceCode,
        venueId: existing.summary.venueId,
        venueName: existing.summary.venueName,
        eventName: existing.summary.eventName,
        renterName: existing.summary.renterName,
        organisationName: existing.summary.organisationName,
        startsAtUtc: existing.summary.startsAtUtc,
        endsAtUtc: existing.summary.endsAtUtc,
        attendees: existing.summary.attendees,
        totalPayablePaise: existing.summary.totalPayablePaise,
        status: nextStatus,
        needsPrincipal:
            decision == ApprovalDecision.forward || existing.summary.needsPrincipal,
        createdAtUtc: existing.summary.createdAtUtc,
        venueThumbUrl: existing.summary.venueThumbUrl,
      ),
      purpose: existing.purpose,
      quote: existing.quote,
      checks: existing.checks,
      events: existing.events,
      conditionsText: conditions,
      rejectionReason: reason,
    );
    _bookings[idx] = updated;
    return Result.ok(updated);
  }

  // --- MediaRepository ---
  @override
  Future<Result<MediaUploadTicketDto, AppFailure>> createUploadTicket({
    required String fileName,
    required String contentType,
    required int byteSize,
    required bool isPrivateDocument,
    String? purpose,
  }) async {
    await _pause();
    final resolvedPurpose =
        (purpose != null && purpose.trim().isNotEmpty)
            ? purpose.trim()
            : (isPrivateDocument ? 'profile_photo' : 'venue_photo');
    return Result.ok(
      MediaUploadTicketDto(
        uploadId: 'upl-$resolvedPurpose-${_clock.nowUtc().millisecondsSinceEpoch}',
        presignedPutUrl: 'http://localhost:9000/public-media/uploads/$fileName',
        publicUrl: 'http://localhost:9000/public-media/uploads/$fileName',
        headers: {'Content-Type': contentType},
      ),
    );
  }

  @override
  Future<Result<UploadedUserMediaDto, AppFailure>> uploadAdminMediaMultipart({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    String purpose = 'venue_photo',
    void Function(double progress)? onProgress,
  }) async {
    await _pause();
    onProgress?.call(1);
    return Result.ok(
      UploadedUserMediaDto(
        storageKey:
            'admin/$purpose/${_clock.nowUtc().millisecondsSinceEpoch}-$fileName',
        publicUrl: 'http://localhost:9000/public-media/uploads/$fileName',
        purpose: purpose,
        mime: contentType,
        byteSize: bytes.length,
      ),
    );
  }

  // --- ProfileRepository ---
  @override
  Future<Result<UserProfileDto, AppFailure>> getProfile() async {
    await _pause();
    return Result.ok(_currentProfile);
  }

  @override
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
  }) async {
    await _pause();
    final updatedProfile = UserProfileDto(
      id: _currentProfile.id,
      name: name ?? _currentProfile.name,
      email: email ?? _currentProfile.email,
      phone: phone ?? _currentProfile.phone,
      renterType: renterType ?? _currentProfile.renterType,
      organisationName: organisationName ?? _currentProfile.organisationName,
      profession: profession ?? _currentProfile.profession,
      organisationDescription:
          organisationDescription ?? _currentProfile.organisationDescription,
      gstin: gstin ?? _currentProfile.gstin,
      billingStateCode: billingStateCode ?? _currentProfile.billingStateCode,
      billingStateName: billingStateName ?? _currentProfile.billingStateName,
      billingAddress: billingAddress ?? _currentProfile.billingAddress,
      photoUrl: photoUrl ?? _currentProfile.photoUrl,
      bannerUrl: bannerUrl ?? _currentProfile.bannerUrl,
      locale: locale ?? _currentProfile.locale,
      isVerified: _currentProfile.isVerified,
      extra: extra ?? _currentProfile.extra,
    );
    _renterProfiles[_currentRenterId] = updatedProfile;
    _renterUsers[_currentRenterId] = AuthUserDto(
      id: _currentRenter.id,
      name: updatedProfile.name,
      email: updatedProfile.email,
      phone: updatedProfile.phone,
      roleType: _currentRenter.roleType,
      renterType: updatedProfile.renterType,
      isVerified: updatedProfile.isVerified,
      locale: updatedProfile.locale,
      organisationName: updatedProfile.organisationName,
      profession: updatedProfile.profession,
      gstin: updatedProfile.gstin,
      billingStateCode: updatedProfile.billingStateCode,
    );
    return Result.ok(updatedProfile);
  }

  @override
  Future<Result<UploadedUserMediaDto, AppFailure>> uploadProfileMedia({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    String purpose = 'profile_photo',
    void Function(double progress)? onProgress,
  }) async {
    await _pause();
    onProgress?.call(1);
    final url = 'http://localhost:8000/api/v1/me/media/fake/$fileName';
    return Result.ok(
      UploadedUserMediaDto(
        storageKey: 'me/${_currentProfile.id}/$purpose/$fileName',
        publicUrl: url,
        purpose: purpose,
        mime: contentType,
        byteSize: bytes.length,
      ),
    );
  }

  @override
  Future<Result<DocumentRecordDto, AppFailure>> uploadDocument({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
    DocumentKind kind = DocumentKind.other,
    String? bookingId,
    void Function(double progress)? onProgress,
  }) async {
    await _pause();
    onProgress?.call(1);
    final docId = 'vault-doc-${_clock.nowUtc().millisecondsSinceEpoch}';
    final record = DocumentRecordDto(
      id: docId,
      kind: kind,
      fileName: fileName,
      contentType: contentType,
      byteSize: bytes.length,
      status: DocumentStatus.pending,
      createdAtUtc: _clock.nowUtc(),
      storageKey: 'private-docs/${_currentProfile.id}/$fileName',
      downloadUrl: documentDownloadUrl(docId),
      bookingId: bookingId,
    );
    _documents.insert(0, record);
    return Result.ok(record);
  }

  @override
  Future<Result<List<DocumentRecordDto>, AppFailure>> listDocuments() async {
    await _pause();
    return Result.ok(List<DocumentRecordDto>.unmodifiable(_documents));
  }

  @override
  Future<Result<void, AppFailure>> deleteDocument(String documentId) async {
    await _pause();
    final idx = _documents.indexWhere((d) => d.id == documentId);
    if (idx < 0) {
      return const Result.err(NotFoundFailure(message: 'Document not found.'));
    }
    _documents.removeAt(idx);
    return const Result.ok(null);
  }

  @override
  String documentDownloadUrl(String documentId) =>
      'http://localhost:8000/api/v1/me/documents/${Uri.encodeComponent(documentId)}/download';

  @override
  String bookingInvoicePdfUrl(String bookingId, {String? kind}) {
    final base =
        'http://localhost:8000/api/v1/bookings/${Uri.encodeComponent(bookingId)}/invoice/pdf';
    if (kind != null && kind.trim().isNotEmpty) {
      return '$base?kind=${Uri.encodeQueryComponent(kind.trim())}';
    }
    return base;
  }

  @override
  Future<Result<Uint8List, AppFailure>> downloadDocumentBytes(
    String documentId,
  ) async {
    await _pause();
    return Result.ok(
      Uint8List.fromList(utf8.encode('%PDF-1.4 Fake Document $documentId')),
    );
  }

  @override
  Future<Result<Uint8List, AppFailure>> downloadBookingInvoicePdf(
    String bookingId, {
    String? kind,
  }) async {
    await _pause();
    return Result.ok(
      Uint8List.fromList(utf8.encode('%PDF-1.4 Fake Invoice $bookingId')),
    );
  }

  // --- AdminApi ---
  @override
  Future<Result<AdminVenueRecordDto, AppFailure>> createVenue(
    AdminVenueCreateDto request,
  ) async {
    await _pause();
    final trimmedName = request.name.trim();
    if (trimmedName.length < 2) {
      return const Result.err(
        ValidationFailure(message: 'Venue name must be at least 2 characters.'),
      );
    }

    final explicitSlug = request.slug?.trim();
    final slug = (explicitSlug != null && explicitSlug.isNotEmpty)
        ? explicitSlug
        : _nextUniqueFakeSlug(trimmedName);
    if (_venues.any((v) => v.summary.slug == slug)) {
      return Result.err(
        ConflictFailure(
          code: ErrorCode.conflict,
          message: "Venue slug '$slug' already exists.",
        ),
      );
    }

    final seq = _venueSeq++;
    final id = 'ven-$slug-$seq';
    final wireCat = AdminVenueCreateDto.normalizeWireCategory(request.category);
    final displayCat = _displayCategoryForWire(wireCat);

    final hourly = _resolveFakeHourlyRate(request);
    final halfDay = request.halfDayPaise ?? hourly * 4;
    final fullDay = request.fullDayPaise ?? hourly * 7;

    final cover = fallbackCoverMediaForSlug(slug, caption: trimmedName);
    final selectedFacilities = request.facilityIds.isEmpty
        ? _catalogFacilities.take(4).toList(growable: false)
        : [
            for (final f in _catalogFacilities)
              if (request.facilityIds.contains(f.id)) f,
          ];
    final selectedAddons = request.addonIds.isEmpty
        ? _catalogAddons.take(4).toList(growable: false)
        : [
            for (final a in _catalogAddons)
              if (request.addonIds.contains(a.id)) a,
          ];

    final effectiveStatus =
        request.publishImmediately ? request.status : VenueStatus.hidden;

    final summary = VenueSummaryDto(
      id: id,
      slug: slug,
      name: trimmedName,
      category: displayCat,
      campusLocation: request.locationText.trim(),
      capacity: request.capacity,
      hourlyRatePaise: hourly,
      halfDayRatePaise: halfDay,
      fullDayRatePaise: fullDay,
      bookingMode: request.bookingMode,
      status: effectiveStatus,
      rating: 0,
      reviewCount: 0,
      availableOnSelectedDate: true,
      coverMedia: cover,
      tags: request.tags,
    );

    final ruleLines = (request.rulesText ?? '')
        .split(RegExp(r'\r?\n'))
        .map((line) => line.replaceAll(RegExp('<[^>]+>'), '').trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);

    final detail = VenueDetailDto(
      summary: summary,
      description: request.description.trim(),
      rules: ruleLines,
      operatingHoursLabel: _fakeOperatingHoursLabel(request.hours),
      cleaningFeePaise: request.cleaningFeePaise,
      weekendSurchargePercent: 10,
      media: [cover],
      facilities: selectedFacilities,
      addons: selectedAddons,
    );

    _venues.add(detail);

    int scaleIndividual(int value) =>
        value <= 0 ? 0 : ((value * 0.9 / 1000).round() * 1000);

    final rawRateCards = [
      <String, dynamic>{
        'id': 'rc-$id-org',
        'venue_id': id,
        'venue_name': trimmedName,
        'renter_category': 'external_organisation',
        'hourly_paise': hourly,
        'half_day_paise': halfDay,
        'full_day_paise': fullDay,
        'half_day_hours': request.halfDayHours,
        'full_day_hours': request.fullDayHours,
        'cleaning_fee_paise': request.cleaningFeePaise,
        'is_active': true,
      },
      <String, dynamic>{
        'id': 'rc-$id-ind',
        'venue_id': id,
        'venue_name': trimmedName,
        'renter_category': 'external_individual',
        'hourly_paise': scaleIndividual(hourly),
        'half_day_paise': scaleIndividual(halfDay),
        'full_day_paise': scaleIndividual(fullDay),
        'half_day_hours': request.halfDayHours,
        'full_day_hours': request.fullDayHours,
        'cleaning_fee_paise': request.cleaningFeePaise,
        'is_active': true,
      },
    ];

    final rawJson = <String, dynamic>{
      'id': id,
      'slug': slug,
      'name': trimmedName,
      'category': wireCat,
      'description': request.description.trim(),
      'capacity': request.capacity,
      'location_text': request.locationText.trim(),
      'booking_mode': request.bookingMode.wireValue,
      'approval_policy_id': request.approvalPolicyId,
      'status': effectiveStatus.wireValue,
      'buffer_minutes': request.bufferMinutes,
      'min_lead_hours': request.minLeadHours,
      'max_advance_days': request.maxAdvanceDays,
      'max_duration_hours': request.maxDurationHours,
      'hours': request.hours ?? const <String, dynamic>{},
      'tags': request.tags,
      'rules_text': request.rulesText,
      'cleaning_fee_paise': request.cleaningFeePaise,
      'sort_order': request.sortOrder ?? seq,
      'seating_layouts': request.seatingLayouts,
      'video_url': request.videoUrl,
      'tour_360_url': request.tour360Url,
      'department_code': request.departmentCode,
      'hod_name': request.hodName,
      'hod_phone': request.hodPhone,
      'hod_email': request.hodEmail,
      'rate_cards': rawRateCards,
      'facilities': [
        for (final f in selectedFacilities)
          {
            'id': f.id,
            'name': f.name,
            'icon': f.iconKey,
            'description': f.description,
          },
      ],
      'addons': [
        for (final a in selectedAddons)
          {
            'id': a.id,
            'slug': a.slug,
            'name': a.name,
            'unit': a.unit.wireValue,
            'price_paise': a.unitPricePaise,
            'max_qty': a.maxQuantity,
            'min_qty': a.minQty,
            'icon': a.iconKey,
          },
      ],
      'media': const <Map<String, dynamic>>[],
      'published_version': 1,
      'has_pending_draft': !request.publishImmediately,
    };

    return Result.ok(AdminVenueRecordDto(detail: detail, rawJson: rawJson));
  }

  /// Syncs fake venue edits/media from Staff Console fake stores back into [FakeApi].
  void upsertFakeVenue(VenueDetailDto detail) {
    final idx = _venues.indexWhere((v) => v.summary.id == detail.summary.id);
    if (idx >= 0) {
      _venues[idx] = detail;
    } else {
      _venues.add(detail);
    }
  }

  /// Updates the cover image & gallery for a fake venue when media changes in fake mode.
  void updateFakeVenueCoverMedia(
    String venueId, {
    required VenueMediaDto coverMedia,
    List<VenueMediaDto>? mediaList,
  }) {
    final idx = _venues.indexWhere((v) => v.summary.id == venueId);
    if (idx < 0) return;
    final current = _venues[idx];
    final nextSummary = VenueSummaryDto(
      id: current.summary.id,
      slug: current.summary.slug,
      name: current.summary.name,
      category: current.summary.category,
      campusLocation: current.summary.campusLocation,
      capacity: current.summary.capacity,
      hourlyRatePaise: current.summary.hourlyRatePaise,
      halfDayRatePaise: current.summary.halfDayRatePaise,
      fullDayRatePaise: current.summary.fullDayRatePaise,
      bookingMode: current.summary.bookingMode,
      status: current.summary.status,
      rating: current.summary.rating,
      reviewCount: current.summary.reviewCount,
      availableOnSelectedDate: current.summary.availableOnSelectedDate,
      coverMedia: coverMedia,
      tags: current.summary.tags,
    );
    _venues[idx] = VenueDetailDto(
      summary: nextSummary,
      description: current.description,
      rules: current.rules,
      operatingHoursLabel: current.operatingHoursLabel,
      cleaningFeePaise: current.cleaningFeePaise,
      weekendSurchargePercent: current.weekendSurchargePercent,
      media: mediaList ?? current.media,
      facilities: current.facilities,
      addons: current.addons,
      needsPrincipalAlways: current.needsPrincipalAlways,
    );
  }

  String _nextUniqueFakeSlug(String name) {
    var base = name
        .trim()
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (base.isEmpty) base = 'venue';
    if (!_venues.any((v) => v.summary.slug == base)) return base;
    var suffix = 2;
    while (_venues.any((v) => v.summary.slug == '$base-$suffix')) {
      suffix++;
    }
    return '$base-$suffix';
  }

  static String _displayCategoryForWire(String wire) => switch (wire) {
        'auditorium' => 'Auditorium',
        'seminar_hall' => 'Seminar hall',
        'gallery' => 'Gallery',
        'sports' => 'Sports',
        'conference' => 'Conference',
        'outdoor' => 'Outdoor',
        _ => 'Seminar hall',
      };

  static int _resolveFakeHourlyRate(AdminVenueCreateDto request) {
    if (request.hourlyPaise != null) return request.hourlyPaise!;
    if (request.halfDayPaise != null) {
      return request.halfDayPaise! == 0
          ? 0
          : (request.halfDayPaise! ~/ request.halfDayHours).clamp(100, 100000000);
    }
    if (request.fullDayPaise != null) {
      return request.fullDayPaise! == 0
          ? 0
          : (request.fullDayPaise! ~/ request.fullDayHours).clamp(100, 100000000);
    }
    return 200000;
  }

  static String _fakeOperatingHoursLabel(Map<String, dynamic>? hours) {
    if (hours == null || hours.isEmpty) {
      return 'Mon–Sat · 08:00 am to 08:00 pm IST';
    }
    final mon = hours['mon'];
    if (mon is Map && mon['closed'] != true) {
      final open = (mon['open'] ?? '08:00').toString();
      final close = (mon['close'] ?? '20:00').toString();
      return 'Configured schedule · $open to $close IST';
    }
    return 'Configured weekly hours (IST)';
  }
}
