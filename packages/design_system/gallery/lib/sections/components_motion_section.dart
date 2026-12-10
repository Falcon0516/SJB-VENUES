import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';

class ButtonsChipsSection extends StatefulWidget {
  const ButtonsChipsSection({super.key});

  @override
  State<ButtonsChipsSection> createState() => _ButtonsChipsSectionState();
}

class _ButtonsChipsSectionState extends State<ButtonsChipsSection> {
  int _selectedCategory = 0;
  int _selectedTab = 0;
  String _segment = 'guided';
  bool _filterSelected = true;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    return ListView(
      padding: EdgeInsets.all(s.lg),
      children: [
        const PageHeader(
          title: 'Buttons, Chips & Navigation Controls',
          description:
              'Every state (default, hover, pressed, disabled, loading) with 48 px minimum targets.',
        ),
        OpenSection(
          title: 'Button Variants',
          showTopRule: false,
          child: Wrap(
            spacing: s.md,
            runSpacing: s.sm,
            children: [
              AppPrimaryButton(
                label: 'Approve request',
                leadingIcon: AppIcons.check,
                onPressed: () {},
              ),
              const AppPrimaryButton(
                label: 'Saving',
                isLoading: true,
                onPressed: null,
              ),
              const AppPrimaryButton(
                label: 'Disabled',
                onPressed: null,
              ),
              AppSecondaryButton(
                label: 'Request changes',
                leadingIcon: AppIcons.requestChanges,
                onPressed: () {},
              ),
              AppDestructiveButton(
                label: 'Reject',
                leadingIcon: AppIcons.close,
                onPressed: () {},
              ),
              AppTextButton(
                label: 'See all venues',
                trailingIcon: AppIcons.forward,
                onPressed: () {},
              ),
              AppIconButton(
                icon: AppIcons.bell,
                tooltip: 'Notifications',
                badgeCount: 3,
                onPressed: () {},
              ),
            ],
          ),
        ),
        SizedBox(height: s.xl),
        OpenSection(
          title: 'Category, Filter & Status Chips',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: s.xs,
                runSpacing: s.xs,
                children: [
                  CategoryChip(
                    label: 'All venues',
                    icon: AppIcons.building,
                    selected: _selectedCategory == 0,
                    onTap: () => setState(() => _selectedCategory = 0),
                  ),
                  CategoryChip(
                    label: 'Auditorium',
                    icon: AppIcons.auditorium,
                    selected: _selectedCategory == 1,
                    onTap: () => setState(() => _selectedCategory = 1),
                  ),
                  CategoryChip(
                    label: 'Seminar hall',
                    icon: AppIcons.seminarHall,
                    selected: _selectedCategory == 2,
                    onTap: () => setState(() => _selectedCategory = 2),
                  ),
                  CategoryChip(
                    label: 'Gallery',
                    icon: AppIcons.gallery,
                    selected: _selectedCategory == 3,
                    onTap: () => setState(() => _selectedCategory = 3),
                  ),
                  CategoryChip(
                    label: 'Sports',
                    icon: AppIcons.sports,
                    selected: _selectedCategory == 4,
                    onTap: () => setState(() => _selectedCategory = 4),
                  ),
                ],
              ),
              SizedBox(height: s.md),
              Wrap(
                spacing: s.xs,
                runSpacing: s.xs,
                children: [
                  AppFilterChip(
                    label: 'Instant book only',
                    leadingIcon: AppIcons.powerBackup,
                    selected: _filterSelected,
                    onSelected: (v) => setState(() => _filterSelected = v),
                  ),
                  AppInputChip(
                    label: '600 guests',
                    icon: AppIcons.users,
                    onDeleted: () {},
                  ),
                  AppInputChip(
                    label: 'Stage lighting',
                    icon: AppIcons.lighting,
                    onDeleted: () {},
                  ),
                ],
              ),
              SizedBox(height: s.md),
              Wrap(
                spacing: s.xs,
                runSpacing: s.xs,
                children: [
                  for (final status in BookingStatus.values)
                    BookingStatusPill(status: status),
                ],
              ),
            ],
          ),
        ),
        SizedBox(height: s.xl),
        OpenSection(
          title: 'Tabs & Segmented Control',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 320,
                child: AppSegmentedControl<String>(
                  segments: const {'guided': 'Guided', 'describe': 'Describe'},
                  selected: _segment,
                  onChanged: (v) => setState(() => _segment = v),
                ),
              ),
              SizedBox(height: s.md),
              AppTabs(
                tabs: const [
                  'Overview',
                  'Facilities',
                  'Add-ons',
                  'Rules',
                  'Reviews',
                ],
                selectedIndex: _selectedTab,
                onSelected: (i) => setState(() => _selectedTab = i),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class InputsFormsSection extends StatefulWidget {
  const InputsFormsSection({super.key});

  @override
  State<InputsFormsSection> createState() => _InputsFormsSectionState();
}

class _InputsFormsSectionState extends State<InputsFormsSection> {
  String _selectedType = 'Cultural festival';
  String? _otpError;
  bool _instantBooking = true;
  DateTime _date = DateTime(2026, 2, 14);
  TimeOfDay _time = const TimeOfDay(hour: 9, minute: 0);

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    return ListView(
      padding: EdgeInsets.all(s.lg),
      children: [
        const PageHeader(
          title: 'Inputs, OTP & Rule Builder',
          description:
              '52 px fields with 2 px navy focus ring, +91 phone, GSTIN, OTP shake, and plain-language rules.',
        ),
        ResponsiveGrid(
          expandedColumns: 2,
          children: [
            const AppTextField(
              label: 'Organisation name',
              hintText: 'Rotary Club of Kengeri',
              prefixIcon: AppIcons.building,
              requiredField: true,
            ),
            const AppTextField(
              label: 'GSTIN (optional)',
              hintText: '29AAACB1234F1Z5',
              errorText: 'GSTIN checksum is invalid. Please double-check.',
            ),
            const AppPhoneField(requiredField: true),
            const AppPasswordField(requiredField: true),
            AppDropdown<String>(
              label: 'Event category',
              items: const [
                'Cultural festival',
                'Academic conference',
                'Corporate workshop',
                'Sports meet',
              ],
              value: _selectedType,
              itemLabel: (v) => v,
              onChanged: (v) {
                if (v != null) setState(() => _selectedType = v);
              },
            ),
            AppCurrencyField(
              label: 'Budget ceiling',
              initialPaise: 4500000,
              helperText: 'Stored in integer paise on wire',
              onChangedPaise: (_) {},
            ),
            AppDateField(
              label: 'Event date',
              value: _date,
              onChanged: (d) => setState(() => _date = d),
            ),
            AppTimeField(
              label: 'Start time',
              value: _time,
              onChanged: (t) => setState(() => _time = t),
            ),
          ],
        ),
        SizedBox(height: s.lg),
        const AppTextArea(
          label: 'Describe your event',
          hintText: 'Tell us who is coming, seating preference, and audio-visual needs.',
        ),
        SizedBox(height: s.lg),
        LinenCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('OTP Verification (shake on error)', style: context.text.h3),
              SizedBox(height: s.sm),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: AppOtpInput(
                  errorText: _otpError,
                  onResend: () {},
                  onCompleted: (code) {
                    setState(() {
                      _otpError = code == '123456'
                          ? null
                          : 'That code does not match. Try 123456.';
                    });
                  },
                ),
              ),
              SizedBox(height: s.sm),
              ToggleWithDescription(
                title: 'Instant booking',
                description:
                    'Renters can pay immediately without waiting for Principal or Administration approval.',
                value: _instantBooking,
                onChanged: (v) => setState(() => _instantBooking = v),
              ),
              SizedBox(height: s.sm),
              RuleBuilderRow(
                fieldLabel: 'Attendees',
                operatorLabel: 'greater than',
                valueLabel: '500 guests',
                onRemove: () {},
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class BookingCalendarSection extends StatefulWidget {
  const BookingCalendarSection({super.key});

  @override
  State<BookingCalendarSection> createState() => _BookingCalendarSectionState();
}

class _BookingCalendarSectionState extends State<BookingCalendarSection> {
  DateTime _selectedDate = DateTime(2026, 2, 14);
  double _startHour = 9;
  double _endHour = 15;
  int _chairs = 25;
  int _stepIndex = 1;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    const rentalPaise = 3000000;
    const surchargePaise = 450000;
    final chairsPaise = _chairs * 2500;
    const cleaningPaise = 200000;
    final subtotalPaise =
        rentalPaise + surchargePaise + chairsPaise + cleaningPaise;
    final gstPaise = ((subtotalPaise * 18) / 100).round();
    final totalPaise = subtotalPaise + gstPaise;

    return ListView(
      padding: EdgeInsets.all(s.lg),
      children: [
        const PageHeader(
          title: 'Calendar, Timeline Slot Picker & Stepper',
          description:
              'Filled-circle selection, 30-min snapping timeline, add-on flip counter, and worked INR breakdown.',
        ),
        BookingStepper(
          currentIndex: _stepIndex,
          onStepTap: (i) => setState(() => _stepIndex = i),
          steps: const [
            BookingStepItem(title: 'Slot'),
            BookingStepItem(title: 'Add-ons'),
            BookingStepItem(title: 'Details'),
            BookingStepItem(title: 'Review'),
          ],
        ),
        SizedBox(height: s.lg),
        ResponsiveGrid(
          expandedColumns: 2,
          children: [
            MonthCalendar(
              selectedDate: _selectedDate,
              onDateSelected: (d) => setState(() => _selectedDate = d),
              availabilityByDay: {
                DateTime(2026, 2, 14): DayAvailabilityKind.available,
                DateTime(2026, 2, 15): DayAvailabilityKind.limited,
                DateTime(2026, 2, 16): DayAvailabilityKind.unavailable,
                DateTime(2026, 2, 18): DayAvailabilityKind.available,
              },
            ),
            SummaryCard(
              overline: 'Day timeline',
              title: 'Choose hours (08:00 to 20:00 IST)',
              child: DayTimelineSlotPicker(
                startHour: _startHour,
                endHour: _endHour,
                currentHourIndicator: 11.5,
                bookedRanges: const [
                  BookedSlotRange(
                    startHour: 16,
                    endHour: 19,
                    label: 'Evening rehearsal',
                  ),
                ],
                onRangeChanged: (start, end) => setState(() {
                  _startHour = start;
                  _endHour = end;
                }),
              ),
            ),
          ],
        ),
        SizedBox(height: s.lg),
        AddonRow(
          title: 'Additional banquet chairs',
          description: 'Cushioned stacking chairs arranged per floorplan.',
          unitPricePaise: 2500,
          unitLabel: 'chair',
          quantity: _chairs,
          onQuantityChanged: (v) => setState(() => _chairs = v),
        ),
        SizedBox(height: s.lg),
        LinenCard(
          child: PriceBreakdown(
            items: [
              const PriceLineItemData(
                label: 'Main Auditorium (Half-day)',
                subtitle: 'Saturday 6 hours · External organisation',
                amountPaise: 3000000,
              ),
              const PriceLineItemData(
                label: 'Weekend surcharge (15%)',
                amountPaise: 450000,
              ),
              PriceLineItemData(
                label: '$_chairs × Extra chairs',
                amountPaise: chairsPaise,
              ),
              const PriceLineItemData(
                label: 'Cleaning charges',
                amountPaise: 200000,
              ),
              PriceLineItemData(
                label: 'GST (18% CGST + SGST)',
                amountPaise: gstPaise,
              ),
            ],
            depositPaise: 500000,
            totalPaise: totalPaise,
            taxNote:
                'Default GST/SAC configuration — to be confirmed with the college accounts office.',
          ),
        ),
      ],
    );
  }
}

class CardsFeedbackSection extends StatelessWidget {
  const CardsFeedbackSection({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    return ListView(
      padding: EdgeInsets.all(s.lg),
      children: [
        const PageHeader(
          title: 'Cards, Feedback & States',
          description:
              'Venue cards, KPI sparklines, Principal approval cards, loading skeletons, and empty/error states.',
        ),
        ResponsiveGrid(
          children: [
            VenueCard(
              name: 'Main Auditorium',
              campusLocation: 'Academic Block A',
              capacity: 1000,
              hourlyRatePaise: 650000,
              rating: 4.9,
              availableOnSelectedDate: true,
              image: Image(
                image: AppDecorAssets.archLightOnWall.cardImage(),
                fit: BoxFit.cover,
              ),
              onTap: () {},
            ),
            const VenueCardSkeleton(),
            const KpiTile(
              label: 'Awaiting Principal',
              value: '4',
              numericValue: 4,
              deltaLabel: '+2 since yesterday',
              sparklineValues: [2, 3, 2, 5, 4, 6, 4],
              icon: AppIcons.shieldCheck,
            ),
          ],
        ),
        SizedBox(height: s.lg),
        const BookingPassQrCard(
          referenceCode: 'VH-2026-0413',
          qrPayload: 'SJB-PASS:VH-2026-0413:bk-002',
          venueName: 'SJBIT Gallery',
          eventName: 'IEEE Southern Region Architecture Expo',
          dateRangeLabel: 'Sat, 14 Feb · 9:00 am to 5:00 pm IST',
          guestsLabel: '130 guests',
        ),
        SizedBox(height: s.lg),
        UpcomingEventCard(
          venueName: 'SJBIT Gallery',
          eventTitle: 'Annual Architecture Exhibition',
          dateRangeLabel: 'Sat, 14 Feb · 9:00 am to 5:00 pm IST',
          countdownLabel: 'In 4 days',
          status: BookingStatus.confirmed,
          onTap: () {},
        ),
        SizedBox(height: s.lg),
        ApprovalCard(
          summarySentence:
              'Rotary Club of Kengeri requests the Main Auditorium on Sat, 14 Feb, 9:00 am to 3:00 pm IST, for 600 guests.',
          dateTimeLabel: 'Sat, 14 Feb · 6 hours',
          guestsLabel: '600 guests',
          amountLabel: formatInrFromPaise(4380800),
          waitingLabel: 'Waiting 2 days',
          needsPrincipal: true,
          escalationReason: 'Needs Principal because: Attendance above 500.',
          onApprove: () async {
            final confirmed = await ConfirmationSheet.show(
              context,
              title: 'Approve this request?',
              consequenceText:
                  'The renter will be asked to pay ₹43,808 within 24 hours.',
              confirmLabel: 'Confirm approval',
            );
            if (confirmed && context.mounted) {
              AppToast.show(
                context,
                message: 'Approved. Payment link sent to Rotary Club.',
                tone: AppToastTone.success,
                actionLabel: 'Undo',
                onAction: () {},
              );
            }
          },
          onRequestChanges: () => AppToast.show(
            context,
            message: 'Changes requested from organiser.',
          ),
          onReject: () => ConfirmationSheet.show(
            context,
            title: 'Reject this request?',
            consequenceText:
                'The slot will be released immediately and the organiser will receive your reason.',
            confirmLabel: 'Reject request',
            destructive: true,
          ),
        ),
        SizedBox(height: s.lg),
        ResponsiveGrid(
          expandedColumns: 2,
          children: [
            const StatusTimeline(
              steps: [
                TimelineStepData(
                  title: 'Request submitted',
                  subtitle: 'Rotary Club of Kengeri',
                  timestamp: '10 Feb',
                  status: TimelineStepStatus.completed,
                ),
                TimelineStepData(
                  title: 'Principal approval',
                  subtitle: 'Awaiting Principal review',
                  timestamp: 'Now',
                  status: TimelineStepStatus.active,
                ),
                TimelineStepData(
                  title: 'Payment & QR pass',
                  subtitle: '24-hour window after approval',
                  status: TimelineStepStatus.upcoming,
                ),
              ],
            ),
            Column(
              children: [
                const OfflineBanner(),
                SizedBox(height: s.sm),
                const EmptyStateView(
                  title: 'You are all caught up',
                  message:
                      'Every pending hall request has been reviewed and answered.',
                  icon: AppIcons.checkCircle,
                ),
                SizedBox(height: s.sm),
                const ForbiddenStateView(),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

/// Alias wrapper exposing [TimelineProgress] cleanly inside the gallery.
class StatusTimeline extends StatelessWidget {
  const StatusTimeline({required this.steps, super.key});
  final List<TimelineStepData> steps;

  @override
  Widget build(BuildContext context) => TimelineProgress(steps: steps);
}

class StaffLayoutsSection extends StatefulWidget {
  const StaffLayoutsSection({super.key});

  @override
  State<StaffLayoutsSection> createState() => _StaffLayoutsSectionState();
}

class _StaffLayoutsSectionState extends State<StaffLayoutsSection> {
  final Set<int> _selectedRows = {0};
  int _navIndex = 0;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    final sampleRows = [
      ('VH-2026-0412', 'Rotary Club of Kengeri', 'Main Auditorium', 4380800),
      ('VH-2026-0413', 'IEEE Bangalore Section', 'SJBIT Gallery', 1840000),
      ('VH-2026-0414', 'Dr. Asha Rao', 'Board Room', 420000),
    ];

    return ListView(
      padding: EdgeInsets.all(s.lg),
      children: [
        PageHeader(
          title: 'Staff Data Table, Diffs & Floating Pill',
          description:
              'J/K keyboard table navigation, command palette, publish diff viewer, and mobile pills.',
          breadcrumbs: [
            BreadcrumbItem(label: 'Staff Console', onTap: () {}),
            const BreadcrumbItem(label: 'Requests'),
          ],
          primaryAction: AppPrimaryButton(
            label: 'Command Palette (⌘K)',
            leadingIcon: AppIcons.search,
            onPressed: () => CommandPalette.show(
              context,
              items: [
                CommandPaletteItem(
                  title: 'VH-2026-0412 · Main Auditorium',
                  category: 'Booking',
                  icon: AppIcons.bookings,
                  onSelected: () {},
                ),
                CommandPaletteItem(
                  title: 'Pricing & Weekend Surcharges',
                  category: 'Setup',
                  icon: AppIcons.pricingAdmin,
                  onSelected: () {},
                ),
              ],
            ),
          ),
        ),
        StaffDataTable<(String, String, String, int)>(
          rows: sampleRows,
          selectedIndices: _selectedRows,
          onSelectionChanged: (idx, {required selected}) {
            setState(() {
              if (selected) {
                _selectedRows.add(idx);
              } else {
                _selectedRows.remove(idx);
              }
            });
          },
          onRowOpen: (row) => AppToast.show(context, message: 'Opened ${row.$1}'),
          columns: [
            StaffTableColumn(
              label: 'Ref',
              cellBuilder: (context, row) => Text(
                row.$1,
                style: context.text.body.semibold.tabular,
              ),
            ),
            StaffTableColumn(
              label: 'Organiser',
              flex: 2,
              cellBuilder: (context, row) => Text(row.$2),
            ),
            StaffTableColumn(
              label: 'Venue',
              flex: 2,
              cellBuilder: (context, row) => Text(row.$3),
            ),
            StaffTableColumn(
              label: 'Amount',
              numeric: true,
              cellBuilder: (context, row) => Text(
                formatInrFromPaise(row.$4),
                style: context.text.body.semibold.tabular,
              ),
            ),
          ],
          footer: const PaginationFooter(
            showingLabel: 'Showing 1–3 of 18 requests',
            hasNext: true,
          ),
        ),
        SizedBox(height: s.lg),
        ResponsiveGrid(
          expandedColumns: 2,
          children: [
            const DiffViewer(
              entries: [
                DiffEntry(
                  field: 'Department Seminar Hall · Booking Mode',
                  before: 'Request approval',
                  after: 'Instant booking',
                ),
                DiffEntry(
                  field: 'Weekend Surcharge',
                  before: '10%',
                  after: '15%',
                ),
              ],
            ),
            SizedBox(
              height: 150,
              child: Row(
                children: [
                  Expanded(
                    child: MediaTile(
                      isCover: true,
                      showDragHandle: true,
                      thumbnail: Image(
                        image: AppDecorAssets.archLightOnWall.cardImage(),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  SizedBox(width: s.sm),
                  Expanded(
                    child: MediaTile(
                      uploadProgress: 0.68,
                      thumbnail: Image(
                        image: AppDecorAssets.stoneWallNavy.cardImage(),
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: s.lg),
        FloatingNavPill(
          currentIndex: _navIndex,
          onSelected: (i) => setState(() => _navIndex = i),
          items: const [
            FloatingNavItem(icon: AppIcons.explore, label: 'Explore'),
            FloatingNavItem(icon: AppIcons.customise, label: 'Customise'),
            FloatingNavItem(
              icon: AppIcons.bookings,
              label: 'Bookings',
              badgeCount: 1,
            ),
            FloatingNavItem(icon: AppIcons.profile, label: 'Profile'),
          ],
        ),
        StickyPriceBar(
          dateLabel: 'Sat, 14 Feb · 9:00 am – 3:00 pm IST',
          totalPaise: 4380800,
          ctaLabel: 'Book now',
          onCtaPressed: () {},
        ),
      ],
    );
  }
}

class MotionSplashSection extends StatefulWidget {
  const MotionSplashSection({super.key});

  @override
  State<MotionSplashSection> createState() => _MotionSplashSectionState();
}

class _MotionSplashSectionState extends State<MotionSplashSection> {
  int _qty = 25;
  int _countTarget = 3712500;

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    return ListView(
      padding: EdgeInsets.all(s.lg),
      children: [
        PageHeader(
          title: 'Motion Widgets & Splash Sequence',
          description:
              'CustomPainter rings, tabular count-ups, Ken Burns drift, and 6.2 s keyframe splash.',
          primaryAction: AppPrimaryButton(
            label: 'Preview Full Splash',
            leadingIcon: AppIcons.video,
            onPressed: () {
              showDialog<void>(
                context: context,
                useSafeArea: false,
                builder: (ctx) => Dialog.fullscreen(
                  child: SplashSequence(
                    onComplete: () {
                      if (Navigator.of(ctx).canPop()) {
                        Navigator.of(ctx).pop();
                      }
                    },
                  ),
                ),
              );
            },
          ),
        ),
        ResponsiveGrid(
          children: [
            const SummaryCard(
              title: 'Confirmation Ring & Check',
              child: Center(child: AnimatedCheck(size: 84)),
            ),
            const SummaryCard(
              title: 'Match Gauge (94%)',
              child: Center(child: CircularGauge(percentage: 94, size: 72)),
            ),
            SummaryCard(
              title: 'CountUp & FlipCounter',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CountUp(
                    value: _countTarget,
                    formatter: formatInrFromPaise,
                  ),
                  SizedBox(height: s.md),
                  QuantityFlipStepper(
                    value: _qty,
                    onChanged: (v) => setState(() {
                      _qty = v;
                      _countTarget = 3650000 + v * 2500;
                    }),
                  ),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: s.lg),
        SizedBox(
          height: 220,
          child: ClipRRect(
            borderRadius: context.radii.lgBorder,
            child: KenBurns(
              child: Image(
                image: AppDecorAssets.archLightOnWall.fullImage(),
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
