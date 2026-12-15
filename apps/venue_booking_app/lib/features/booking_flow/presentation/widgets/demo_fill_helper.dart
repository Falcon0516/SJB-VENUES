import 'dart:async';
import 'dart:math' as math;

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:venue_booking_app/features/auth/data/demo_fill_cycler.dart';
import 'package:venue_booking_app/features/booking_flow/controllers/booking_draft_controller.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';

const String kDemoBookingCycleIndexKey = 'sjb_demo_booking_cycle_index';

int _fallbackBookingCycleIndex = 0;
int _fallbackDocCycleIndex = 0;

const List<String> _orgLetterAssetPaths = <String>[
  'assets/decor/objects/envelope_seal@card.webp',
  'assets/decor/objects/wax_brass_seal@card.webp',
  'assets/decor/objects/stamp_seal@card.webp',
  'assets/decor/objects/folder_ribbon@card.webp',
];

const List<String> _idProofAssetPaths = <String>[
  'assets/decor/objects/pass_card@card.webp',
  'assets/decor/objects/leather_notebook@card.webp',
  'assets/decor/objects/brass_key@card.webp',
];

// Minimal valid 1x1 transparent PNG used only if asset loading fails in minimal headless tests.
const List<int> _fallbackPngBytes = <int>[
  137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1,
  0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 11, 73, 68, 65, 84,
  120, 156, 99, 96, 0, 2, 0, 0, 5, 0, 1, 122, 94, 171, 63, 0, 0, 0, 0, 73,
  69, 78, 68, 174, 66, 96, 130,
];

@immutable
class _DemoEventPreset {
  const _DemoEventPreset({
    required this.eventName,
    required this.eventType,
    required this.purpose,
    required this.organiserNotes,
    required this.billingName,
    required this.gstinPrefix14,
  });

  final String eventName;
  final BookingEventKind eventType;
  final String purpose;
  final String organiserNotes;
  final String billingName;
  final String gstinPrefix14;
}

const List<_DemoEventPreset> _demoPresets = <_DemoEventPreset>[
  _DemoEventPreset(
    eventName: 'SJB National AI & Embedded Systems Conclave',
    eventType: BookingEventKind.conference,
    purpose:
        'Full-day national technical symposium featuring industry keynote talks, faculty paper tracks, and live student hardware demonstrations.',
    organiserNotes:
        'Require podium mic check at 8:30 am, stage riser access for demo benches, and 4 reserved VIP parking bays near Block A.',
    billingName: 'SJBIT IEEE Student Branch',
    gstinPrefix14: '29AABCS1429B1Z',
  ),
  _DemoEventPreset(
    eventName: 'Samskriti Classical Music & Theatre Evening',
    eventType: BookingEventKind.cultural,
    purpose:
        'Curated evening showcase of Carnatic vocal ensembles, classical dance recitals, and Kannada theatre performances curated by Kengeri Fine Arts Collective.',
    organiserNotes:
        'Green rooms open from 2:00 pm for acoustic soundcheck; stage monitors and warm amber stage wash lighting needed by 5:00 pm.',
    billingName: 'Kengeri Fine Arts Collective',
    gstinPrefix14: '29AAACB7612D1Z',
  ),
  _DemoEventPreset(
    eventName: 'Bengaluru Cloud & Research Workshop',
    eventType: BookingEventKind.workshop,
    purpose:
        'Hands-on full-day distributed systems and applied AI research workshop organised with industry practitioners and faculty mentors.',
    organiserNotes:
        'Need power extension strips along cluster tables, dual projector feed, and tea counter setup outside the foyer at 11:00 am.',
    billingName: 'CSE Research & Dev Forum',
    gstinPrefix14: '29AABCC2233D1Z',
  ),
  _DemoEventPreset(
    eventName: 'Inter-Club Indoor Badminton Championship',
    eventType: BookingEventKind.sports,
    purpose:
        'Regional knockout badminton and table tennis tournament featuring 60 active players, umpire tables, and spectator gallery seating.',
    organiserNotes:
        'Enforce non-marking athletic footwear on hardwood courts; keep scoreboard desk powered from 7:30 am.',
    billingName: 'Bengaluru District Sports Academy',
    gstinPrefix14: '29AABCD3344E1Z',
  ),
  _DemoEventPreset(
    eventName: 'Kengeri Civic Leadership & Service Conclave',
    eventType: BookingEventKind.ceremony,
    purpose:
        'Annual community felicitation ceremony recognising civic volunteers, meritorious scholars, and local institutional partners.',
    organiserNotes:
        'Arrange ceremonial brass lamp on stage left, backdrop check by 9:00 am, and front-row reserved seating for guests of honour.',
    billingName: 'Rotary Club of Kengeri',
    gstinPrefix14: '29AABCR1234F1Z',
  ),
];

/// Realistic pitch-demo form values generated for Step 3 ([BookingDraft]).
@immutable
class DemoFillValues {
  const DemoFillValues({
    required this.eventName,
    required this.eventType,
    required this.attendees,
    required this.purpose,
    required this.organiserNotes,
    required this.billingName,
    required this.billingGstin,
    required this.billingStateCode,
  });

  final String eventName;
  final BookingEventKind eventType;
  final int attendees;
  final String purpose;
  final String organiserNotes;
  final String billingName;
  final String billingGstin;
  final String billingStateCode;
}

/// Builds an ordered set of valid Step 3 event and GST billing values
/// calibrated to [draft]'s seating layout capacity and aligned with
/// [kDemoRenterPersonas].
///
/// Pass [random] or [cycleIndex] to pin deterministic selection in tests.
DemoFillValues buildDemoFillValues(
  BookingDraft draft, {
  math.Random? random,
  int? cycleIndex,
  SharedPreferences? prefs,
  String? currentUserEmail,
  bool alignToCurrentUser = false,
}) {
  final int idx;
  if (cycleIndex != null) {
    idx = ((cycleIndex % _demoPresets.length) + _demoPresets.length) %
        _demoPresets.length;
  } else if (random != null) {
    idx = random.nextInt(_demoPresets.length);
  } else if (prefs != null) {
    final matchedPersona =
        alignToCurrentUser ? DemoFillCycler.personaForEmail(currentUserEmail) : null;
    final matchedIdx = matchedPersona == null
        ? -1
        : kDemoRenterPersonas.indexWhere((p) => p.id == matchedPersona.id);
    if (matchedIdx >= 0) {
      idx = matchedIdx % _demoPresets.length;
    } else {
      final raw = prefs.getInt(kDemoBookingCycleIndexKey) ?? 0;
      idx = ((raw % _demoPresets.length) + _demoPresets.length) %
          _demoPresets.length;
    }
    unawaited(
      prefs.setInt(
        kDemoBookingCycleIndexKey,
        (idx + 1) % _demoPresets.length,
      ),
    );
  } else {
    idx = _fallbackBookingCycleIndex % _demoPresets.length;
    _fallbackBookingCycleIndex =
        (_fallbackBookingCycleIndex + 1) % _demoPresets.length;
  }

  final preset = _demoPresets[idx];
  final layoutCap = draft.effectiveLayoutCapacity;
  final attendees = (layoutCap * 0.6).round().clamp(1, layoutCap);
  final checkChar = Validators.computeGstinCheckChar(preset.gstinPrefix14);

  return DemoFillValues(
    eventName: preset.eventName,
    eventType: preset.eventType,
    attendees: attendees,
    purpose: preset.purpose,
    organiserNotes: preset.organiserNotes,
    billingName: preset.billingName,
    billingGstin: '${preset.gstinPrefix14}$checkChar',
    billingStateCode: IndianBillingState.instituteStateCode,
  );
}

@immutable
class _DemoAssetPayload {
  const _DemoAssetPayload({
    required this.fileName,
    required this.contentType,
    required this.bytes,
  });

  final String fileName;
  final String contentType;
  final Uint8List bytes;
}

Future<_DemoAssetPayload> _loadDemoImagePayload({
  required String assetPath,
  required String baseFileName,
}) async {
  try {
    final data = await rootBundle.load(assetPath);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    if (bytes.isNotEmpty) {
      final stem = assetPath
          .split('/')
          .last
          .replaceAll('@card.webp', '')
          .replaceAll('.webp', '');
      return _DemoAssetPayload(
        fileName: '${baseFileName}_$stem.webp',
        contentType: 'image/webp',
        bytes: bytes,
      );
    }
  } catch (_) {
    // Asset bundle unavailable in minimal headless tests; use 1x1 PNG fallback.
  }

  return _DemoAssetPayload(
    fileName: '$baseFileName.png',
    contentType: 'image/png',
    bytes: Uint8List.fromList(_fallbackPngBytes),
  );
}

/// Sequentially attaches bundled demo images for `orgLetter` and `idProof`.
Future<void> attachDemoDocuments(
  BookingDraftController controller, {
  math.Random? random,
  int? cycleIndex,
}) async {
  final int idx;
  if (random != null) {
    idx = random.nextInt(_orgLetterAssetPaths.length);
  } else if (cycleIndex != null) {
    idx = cycleIndex;
  } else {
    idx = _fallbackDocCycleIndex;
    _fallbackDocCycleIndex += 1;
  }
  final orgLetterPath =
      _orgLetterAssetPaths[idx % _orgLetterAssetPaths.length];
  final idProofPath = _idProofAssetPaths[idx % _idProofAssetPaths.length];

  // Upload sequentially so BookingDraftController's millisecond-based
  // temporary upload IDs never collide across concurrent calls.
  final orgLetter = await _loadDemoImagePayload(
    assetPath: orgLetterPath,
    baseFileName: 'demo_org_letter',
  );
  await controller.uploadDocument(
    kind: DocumentKind.orgLetter,
    fileName: orgLetter.fileName,
    contentType: orgLetter.contentType,
    bytes: orgLetter.bytes,
  );

  final idProof = await _loadDemoImagePayload(
    assetPath: idProofPath,
    baseFileName: 'demo_id_proof',
  );
  await controller.uploadDocument(
    kind: DocumentKind.idProof,
    fileName: idProof.fileName,
    contentType: idProof.contentType,
    bytes: idProof.bytes,
  );
}

/// Non-production pitch-demo action button placed in Step 3's header.
class DemoFillActionButton extends StatelessWidget {
  const DemoFillActionButton({
    required this.isLoading,
    required this.onPressed,
    super.key,
  });

  final bool isLoading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return AppSecondaryButton(
      label: isLoading ? 'Filling...' : 'Demo fill',
      leadingIcon: AppIcons.edit,
      isLoading: isLoading,
      onPressed: isLoading ? null : onPressed,
    );
  }
}
