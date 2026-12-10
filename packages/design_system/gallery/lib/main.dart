import 'package:design_system/design_system.dart';
import 'package:design_system_gallery/sections/components_motion_section.dart';
import 'package:design_system_gallery/sections/tokens_brand_section.dart';
import 'package:flutter/material.dart';

void main() {
  runApp(const DesignSystemGalleryApp());
}

enum GallerySection {
  tokensMaterials('Tokens & Materials', AppIcons.branding),
  brandIcons('Brand & 155 Icons', AppIcons.gallery),
  buttonsChips('Buttons & Chips', AppIcons.sliders),
  inputsForms('Inputs & Rules', AppIcons.edit),
  bookingCalendar('Calendar & Timeline', AppIcons.calendar),
  cardsFeedback('Cards & States', AppIcons.dashboard),
  staffLayouts('Staff & Layouts', AppIcons.queue),
  motionSplash('Motion & Splash', AppIcons.timeline);

  const GallerySection(this.title, this.icon);
  final String title;
  final AppIcons icon;
}

class DesignSystemGalleryApp extends StatefulWidget {
  const DesignSystemGalleryApp({super.key});

  @override
  State<DesignSystemGalleryApp> createState() => _DesignSystemGalleryAppState();
}

class _DesignSystemGalleryAppState extends State<DesignSystemGalleryApp> {
  ThemeMode _themeMode = ThemeMode.light;
  double _textScale = 1;
  bool _reduceMotion = false;
  TextDirection _direction = TextDirection.ltr;
  DeviceFramePreset? _framePreset;
  GallerySection _section = GallerySection.tokensMaterials;

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final effectiveWidth = _framePreset == null
        ? screenW
        : switch (_framePreset!) {
            DeviceFramePreset.phone => 390.0,
            DeviceFramePreset.tablet => 768.0,
            DeviceFramePreset.desktop => 1280.0,
          };
    final isDesktop = effectiveWidth >= 1024;

    return MotionPreferencesScope(
      preferences: MotionPreferences(reduceMotion: _reduceMotion),
      child: MaterialApp(
        title: 'SJB Venue Hub — Design System Gallery',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(isDesktop: isDesktop),
        darkTheme: AppTheme.dark(isDesktop: isDesktop),
        themeMode: _themeMode,
        builder: (context, child) {
          return Directionality(
            textDirection: _direction,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(_textScale),
              ),
              child: child ?? const SizedBox.shrink(),
            ),
          );
        },
        home: _GalleryShell(
          section: _section,
          onSelectSection: (s) => setState(() => _section = s),
          themeMode: _themeMode,
          onToggleTheme: () => setState(
            () => _themeMode = _themeMode == ThemeMode.light
                ? ThemeMode.dark
                : ThemeMode.light,
          ),
          textScale: _textScale,
          onTextScaleChanged: (v) => setState(() => _textScale = v),
          reduceMotion: _reduceMotion,
          onToggleReduceMotion: () =>
              setState(() => _reduceMotion = !_reduceMotion),
          direction: _direction,
          onToggleDirection: () => setState(
            () => _direction = _direction == TextDirection.ltr
                ? TextDirection.rtl
                : TextDirection.ltr,
          ),
          framePreset: _framePreset,
          onFramePresetChanged: (p) => setState(() => _framePreset = p),
        ),
      ),
    );
  }
}

class _GalleryShell extends StatelessWidget {
  const _GalleryShell({
    required this.section,
    required this.onSelectSection,
    required this.themeMode,
    required this.onToggleTheme,
    required this.textScale,
    required this.onTextScaleChanged,
    required this.reduceMotion,
    required this.onToggleReduceMotion,
    required this.direction,
    required this.onToggleDirection,
    required this.framePreset,
    required this.onFramePresetChanged,
  });

  final GallerySection section;
  final ValueChanged<GallerySection> onSelectSection;
  final ThemeMode themeMode;
  final VoidCallback onToggleTheme;
  final double textScale;
  final ValueChanged<double> onTextScaleChanged;
  final bool reduceMotion;
  final VoidCallback onToggleReduceMotion;
  final TextDirection direction;
  final VoidCallback onToggleDirection;
  final DeviceFramePreset? framePreset;
  final ValueChanged<DeviceFramePreset?> onFramePresetChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;

    final content = _buildSectionContent(context);
    final framedContent = framePreset == null
        ? content
        : SingleChildScrollView(
            padding: EdgeInsets.all(s.lg),
            child: Center(
              child: DeviceFrame(
                preset: framePreset!,
                label: framePreset!.name.toUpperCase(),
                child: content,
              ),
            ),
          );

    return Scaffold(
      backgroundColor: c.ivory50,
      body: Column(
        children: [
          // Control bar
          Container(
            padding: EdgeInsets.symmetric(horizontal: s.lg, vertical: s.sm),
            decoration: BoxDecoration(
              color: c.navy900,
              border: Border(bottom: BorderSide(color: c.lineOnDark)),
            ),
            child: SafeArea(
              bottom: false,
              child: Wrap(
                spacing: s.md,
                runSpacing: s.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const BrandWordmark(
                    size: BrandWordmarkSize.compact,
                    onDark: true,
                    showMark: true,
                    showRule: false,
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: s.sm,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: c.brass500,
                      borderRadius: context.radii.fullBorder,
                    ),
                    child: Text(
                      'Gallery',
                      style: t.caption.semibold.withColor(c.navy950),
                    ),
                  ),
                  // Theme toggle
                  _BarButton(
                    icon: themeMode == ThemeMode.light
                        ? AppIcons.moon
                        : AppIcons.sun,
                    label: themeMode == ThemeMode.light ? 'Light' : 'Dark',
                    onTap: onToggleTheme,
                  ),
                  // Text scale selector
                  _BarButton(
                    icon: AppIcons.sliders,
                    label: 'Text ${textScale.toStringAsFixed(1)}×',
                    onTap: () {
                      final next = textScale == 1.0
                          ? 1.5
                          : (textScale == 1.5 ? 2.0 : 1.0);
                      onTextScaleChanged(next);
                    },
                  ),
                  // Reduce motion toggle
                  _BarButton(
                    icon: AppIcons.timeline,
                    label: reduceMotion ? 'Motion: Reduced' : 'Motion: Full',
                    active: reduceMotion,
                    onTap: onToggleReduceMotion,
                  ),
                  // Direction toggle
                  _BarButton(
                    icon: AppIcons.forward,
                    label: direction == TextDirection.ltr ? 'LTR' : 'RTL',
                    onTap: onToggleDirection,
                  ),
                  // Viewport frame toggle
                  _BarButton(
                    icon: framePreset == DeviceFramePreset.phone
                        ? AppIcons.mobile
                        : AppIcons.desktop,
                    label: framePreset == null
                        ? 'Viewport: Live'
                        : 'Frame: ${framePreset!.name}',
                    active: framePreset != null,
                    onTap: () {
                      final next = switch (framePreset) {
                        null => DeviceFramePreset.phone,
                        DeviceFramePreset.phone => DeviceFramePreset.tablet,
                        DeviceFramePreset.tablet => DeviceFramePreset.desktop,
                        DeviceFramePreset.desktop => null,
                      };
                      onFramePresetChanged(next);
                    },
                  ),
                ],
              ),
            ),
          ),

          // Navigation + Body
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 820;
                if (narrow) {
                  return Column(
                    children: [
                      Material(
                        color: c.surface,
                        child: SizedBox(
                          height: 52,
                          child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: EdgeInsets.symmetric(horizontal: s.sm),
                          children: [
                            for (final item in GallerySection.values)
                              Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: s.xxs,
                                  vertical: s.xs,
                                ),
                                child: CategoryChip(
                                  label: item.title,
                                  icon: item.icon,
                                  selected: item == section,
                                  onTap: () => onSelectSection(item),
                                ),
                              ),
                          ],
                        ),
                        ),
                      ),
                      Divider(color: c.line, height: 1),
                      Expanded(child: framedContent),
                    ],
                  );
                }

                return Row(
                  children: [
                    Material(
                      color: c.surface,
                      child: SizedBox(
                        width: 240,
                        child: ListView(
                        padding: EdgeInsets.all(s.sm),
                        children: [
                          for (final item in GallerySection.values)
                            Padding(
                              padding: EdgeInsets.only(bottom: s.xxs),
                              child: ListTile(
                                selected: item == section,
                                selectedTileColor: c.navy900,
                                shape: RoundedRectangleBorder(
                                  borderRadius: context.radii.smBorder,
                                ),
                                leading: AppIcon(
                                  item.icon,
                                  size: 18,
                                  color: item == section
                                      ? c.brass500
                                      : c.inkMuted,
                                ),
                                title: Text(
                                  item.title,
                                  style: t.body.medium.withColor(
                                    item == section ? c.onNavy : c.ink,
                                  ),
                                ),
                                onTap: () => onSelectSection(item),
                              ),
                            ),
                        ],
                        ),
                      ),
                    ),
                    VerticalDivider(color: c.line, width: 1),
                    Expanded(child: framedContent),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionContent(BuildContext context) {
    return switch (section) {
      GallerySection.tokensMaterials => const TokensMaterialsSection(),
      GallerySection.brandIcons => const BrandIconsSection(),
      GallerySection.buttonsChips => const ButtonsChipsSection(),
      GallerySection.inputsForms => const InputsFormsSection(),
      GallerySection.bookingCalendar => const BookingCalendarSection(),
      GallerySection.cardsFeedback => const CardsFeedbackSection(),
      GallerySection.staffLayouts => const StaffLayoutsSection(),
      GallerySection.motionSplash => const MotionSplashSection(),
    };
  }
}

class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final AppIcons icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    return InkWell(
      onTap: onTap,
      borderRadius: context.radii.smBorder,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: s.sm, vertical: s.xs),
        decoration: BoxDecoration(
          color: active ? c.navy700 : c.navy950,
          borderRadius: context.radii.smBorder,
          border: Border.all(
            color: active ? c.brass500 : c.lineOnDark,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(icon, size: 15, color: c.brass500),
            SizedBox(width: s.xs),
            Text(
              label,
              style: context.text.caption.semibold.withColor(c.onNavy),
            ),
          ],
        ),
      ),
    );
  }
}
