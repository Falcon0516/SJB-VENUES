import 'package:design_system/design_system.dart';

/// Maps backend facility, category, and add-on icon keys onto the custom 24 px outline [AppIcons] set.
AppIcons resolveVenueIconKey(String? key) {
  final normalized = (key ?? '').trim().toLowerCase();
  for (final icon in AppIcons.values) {
    if (icon.name == normalized) return icon;
  }
  return switch (normalized) {
    'ac' || 'hvac' => AppIcons.airConditioning,
    'mic' || 'audio' => AppIcons.microphone,
    'sound' => AppIcons.speakers,
    'ramp' || 'accessibility' => AppIcons.wheelchairAccess,
    'power' || 'dg' || 'ups' => AppIcons.powerBackup,
    'chairs' => AppIcons.chair,
    'tables' => AppIcons.table,
    'stream' || 'streaming' => AppIcons.liveStreaming,
    'light' => AppIcons.lighting,
    'projection' => AppIcons.projector,
    _ => AppIcons.checkCircle,
  };
}
