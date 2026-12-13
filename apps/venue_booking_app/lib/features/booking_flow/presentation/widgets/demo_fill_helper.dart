import 'dart:math' as math;

import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:venue_booking_app/features/booking_flow/controllers/booking_draft_controller.dart';
import 'package:venue_booking_app/features/booking_flow/models/booking_draft.dart';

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
    billingName: 'IEEE SJB Student Branch',
    gstinPrefix14: '29AABCS1429B1Z',
  ),
  _DemoEventPreset(
    eventName: 'Bengaluru Design & Prototyping Bootcamp',
    eventType: BookingEventKind.workshop,
    purpose:
        'Hands-on full-day product engineering and rapid prototyping workshop for undergraduate teams with faculty and mentor critiques.',
    organiserNotes:
        'Need power extension strips along cluster tables, dual projector feed, and tea counter setup outside the foyer at 11:00 am.',
    billingName: 'Kengeri Innovation Foundation',
    gstinPrefix14: '29AAACB7612D1Z',
  ),
  _DemoEventPreset(
    eventName: 'Annual Meritorious Scholars Honours Ceremony',
    eventType: BookingEventKind.ceremony,
    purpose:
        'Formal academic felicitation ceremony recognising graduating rank holders, research fellows, and distinguished alumni guests.',
    organiserNotes:
        'Arrange ceremonial brass lamp on stage left, backdrop check by 9:00 am, and front-row reserved seating for trustees.',
    billingName: 'SJB Alumni & Endowment Trust',
    gstinPrefix14: '29AADCK8491N1Z',
  ),
  _DemoEventPreset(
    eventName: 'Samskriti Classical Music & Theatre Evening',
    eventType: BookingEventKind.cultural,
    purpose:
        'Curated evening showcase of Carnatic vocal ensembles, classical dance recitals, and Kannada theatre performances by campus clubs.',
    organiserNotes:
        'Green rooms open from 2:00 pm for acoustic soundcheck; stage monitors and warm amber stage wash lighting needed by 5:00 pm.',
    billingName: 'Kala Sangama Cultural Society',
    gstinPrefix14: '29AAECK4108M1Z',
  ),
  _DemoEventPreset(
    eventName: 'Karnataka Smart Campus & CleanTech Expo',
    eventType: BookingEventKind.exhibition,
    purpose:
        'Inter-collegiate project showcase presenting student solar microgrids, autonomous campus rovers, and sustainable architecture models.',
    organiserNotes:
        'Load-in via service ramp between 7:30 am and 8:45 am; keep central walkway clear for fire-safety inspection before doors open.',
    billingName: 'Deccan CleanTech Consortium',
    gstinPrefix14: '29AAFCD9053H1Z',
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

/// Builds a randomized set of valid Step 3 event and GST billing values
/// calibrated to [draft]'s seating layout capacity.
DemoFillValues buildDemoFillValues(
  BookingDraft draft, {
  math.Random? random,
}) {
  final rng = random ?? math.Random();
  final preset = _demoPresets[rng.nextInt(_demoPresets.length)];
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

/// Sequentially attaches randomized bundled demo images for `orgLetter` and `idProof`.
Future<void> attachDemoDocuments(
  BookingDraftController controller, {
  math.Random? random,
}) async {
  final rng = random ?? math.Random();
  final orgLetterPath =
      _orgLetterAssetPaths[rng.nextInt(_orgLetterAssetPaths.length)];
  final idProofPath =
      _idProofAssetPaths[rng.nextInt(_idProofAssetPaths.length)];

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
