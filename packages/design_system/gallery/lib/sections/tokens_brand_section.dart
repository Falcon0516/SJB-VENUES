import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';

class TokensMaterialsSection extends StatelessWidget {
  const TokensMaterialsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;

    final swatches = [
      ('ink', c.ink),
      ('ink-muted', c.inkMuted),
      ('navy-900', c.navy900),
      ('navy-700', c.navy700),
      ('brass-500', c.brass500),
      ('brass-100', c.brass100),
      ('ivory-50', c.ivory50),
      ('surface', c.surface),
      ('line', c.line),
      ('success', c.success),
      ('warning', c.warning),
      ('danger', c.danger),
      ('info', c.info),
    ];

    return ListView(
      padding: EdgeInsets.all(s.lg),
      children: [
        const PageHeader(
          title: 'The Quiet Atrium',
          description:
              'Navy, brass, and ivory tokens with Fraunces display typography and tactile materials.',
        ),
        OpenSection(
          title: 'Colour Palette',
          subtitle: 'Strict semantic palette — brass reserved as a single thread.',
          showTopRule: false,
          child: Wrap(
            spacing: s.sm,
            runSpacing: s.sm,
            children: [
              for (final sw in swatches)
                Container(
                  width: 128,
                  padding: EdgeInsets.all(s.sm),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: context.radii.mdBorder,
                    border: Border.all(color: c.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 44,
                        decoration: BoxDecoration(
                          color: sw.$2,
                          borderRadius: context.radii.smBorder,
                          border: Border.all(color: c.line),
                        ),
                      ),
                      SizedBox(height: s.xs),
                      Text(sw.$1, style: t.caption.semibold),
                    ],
                  ),
                ),
            ],
          ),
        ),
        SizedBox(height: s.xl),
        OpenSection(
          title: 'Typography & Tabular Figures',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Display — SJB Main Auditorium', style: t.display),
              SizedBox(height: s.xs),
              Text('H1 — Spaces for every occasion', style: t.h1),
              SizedBox(height: s.xs),
              Text('H2 — Composed. Warm. Precise.', style: t.h2),
              SizedBox(height: s.xs),
              Text('H3 — Inter Semibold Subheading', style: t.h3),
              SizedBox(height: s.xs),
              Text(
                'Body Large — Calm institutional copy set in bundled Inter.',
                style: t.bodyLarge,
              ),
              SizedBox(height: s.xs),
              Text(
                'Body Tabular — ${formatInrFromPaise(3712500)} · ${formatInrFromPaise(123456750)} · Sat, 14 Feb 09:00–17:00 IST',
                style: t.body.tabular,
              ),
              SizedBox(height: s.xs),
              Text('OVERLINE LABEL · 8% TRACKING', style: t.overline),
            ],
          ),
        ),
        SizedBox(height: s.xl),
        OpenSection(
          title: 'Materials Instead of Boxes',
          subtitle: 'Photo bleed, navy plaster, ivory linen, and daylight overlay.',
          child: ResponsiveGrid(
            expandedColumns: 2,
            children: [
              PhotoBleedCard(
                title: 'Main Auditorium',
                subtitle: '1,000 seats · Academic Block A',
                availableOnSelectedDate: true,
                image: Image(
                  image: AppDecorAssets.archLightOnWall.cardImage(),
                  fit: BoxFit.cover,
                ),
              ),
              ArchFrame(
                aspectRatio: 3 / 2,
                showBrassBorder: true,
                child: Image(
                  image: AppDecorAssets.stoneWallNavy.cardImage(),
                  fit: BoxFit.cover,
                ),
              ),
              PlasterCard(
                showWindowLight: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PLASTER CARD',
                      style: t.overline.withColor(c.brass500),
                    ),
                    SizedBox(height: s.xs),
                    Text(
                      'Featured Summary Surface',
                      style: t.h2.withColor(c.onNavy),
                    ),
                    SizedBox(height: s.xs),
                    Text(
                      'Uses decor/surfaces/navy_plaster with optional soft window arch daylight.',
                      style: t.body.withColor(c.onNavyMuted),
                    ),
                  ],
                ),
              ),
              LinenCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('LINEN CARD', style: t.overline),
                    SizedBox(height: s.xs),
                    Text('Forms & Details Surface', style: t.h2),
                    SizedBox(height: s.xs),
                    Text(
                      'Uses decor/surfaces/linen_ivory for booking details and approval checklists.',
                      style: t.body.withColor(c.inkMuted),
                    ),
                  ],
                ),
              ),
              WindowLightOverlay(
                gridLight: true,
                child: Container(
                  padding: EdgeInsets.all(s.lg),
                  decoration: BoxDecoration(
                    color: c.ivory100,
                    borderRadius: context.radii.mdBorder,
                    border: Border.all(color: c.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('WINDOW LIGHT OVERLAY', style: t.overline),
                      SizedBox(height: s.xs),
                      Text('Daylight Atrium Accent', style: t.h3),
                      SizedBox(height: s.xs),
                      Text(
                        'Used at most once per screen at 14–22% opacity.',
                        style: t.body.withColor(c.inkMuted),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class BrandIconsSection extends StatefulWidget {
  const BrandIconsSection({super.key});

  @override
  State<BrandIconsSection> createState() => _BrandIconsSectionState();
}

class _BrandIconsSectionState extends State<BrandIconsSection> {
  final TextEditingController _search = TextEditingController();
  double _iconSize = 24;
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final q = _query.trim().toLowerCase();
    final filtered = AppIcons.values
        .where(
          (i) =>
              q.isEmpty ||
              i.name.toLowerCase().contains(q) ||
              i.group.toLowerCase().contains(q),
        )
        .toList();

    return ListView(
      padding: EdgeInsets.all(s.lg),
      children: [
        const PageHeader(
          title: 'Brand Mark & Outline Iconography',
          description:
              'Hand-authored arch mark, Fraunces wordmark, and 155 custom 1.5 px SVG outline icons.',
        ),
        const ResponsiveGrid(
          expandedColumns: 2,
          children: [
            LinenCard(
              child: BrandWordmark(
                showMark: true,
                animateRule: true,
                tagline: 'Spaces for every occasion',
              ),
            ),
            PlasterCard(
              child: BrandWordmark(
                onDark: true,
                showMark: true,
                animateRule: true,
                tagline: 'Staff & Principal Console',
              ),
            ),
          ],
        ),
        SizedBox(height: s.lg),
        Row(
          children: [
            Expanded(
              child: AppSearchField(
                controller: _search,
                hintText: 'Filter ${AppIcons.values.length} icons...',
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            SizedBox(width: s.md),
            SizedBox(
              width: 240,
              child: AppSegmentedControl<int>(
                segments: const {
                  16: '16px',
                  20: '20px',
                  24: '24px',
                  32: '32px',
                },
                selected: _iconSize.toInt(),
                onChanged: (v) => setState(() => _iconSize = v.toDouble()),
              ),
            ),
          ],
        ),
        SizedBox(height: s.lg),
        Wrap(
          spacing: s.sm,
          runSpacing: s.sm,
          children: [
            for (final icon in filtered)
              Container(
                width: 118,
                padding: EdgeInsets.all(s.sm),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: context.radii.smBorder,
                  border: Border.all(color: c.line),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppIcon(icon, size: _iconSize, color: c.ink),
                    SizedBox(height: s.xs),
                    Text(
                      icon.name,
                      style: t.caption.copyWith(fontSize: 10),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
