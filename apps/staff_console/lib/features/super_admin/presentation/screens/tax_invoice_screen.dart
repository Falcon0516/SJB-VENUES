import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/bootstrap/app_bootstrap.dart';
import 'package:staff_console/features/admin/presentation/widgets/admin_shared_widgets.dart';
import 'package:staff_console/features/super_admin/domain/super_admin_models.dart';
import 'package:staff_console/features/super_admin/presentation/screens/invoice_template_designer_screen.dart';
import 'package:staff_console/features/super_admin/presentation/super_admin_providers.dart';

/// Super Admin — GST Tax Settings, Numbering & Invoice Template Designer (prompt 14 §3.5).
class TaxInvoiceScreen extends ConsumerStatefulWidget {
  const TaxInvoiceScreen({
    this.initialTabIndex = 0,
    super.key,
  });

  final int initialTabIndex;

  @override
  ConsumerState<TaxInvoiceScreen> createState() => _TaxInvoiceScreenState();
}

class _TaxInvoiceScreenState extends ConsumerState<TaxInvoiceScreen> {
  late int _tabIndex;
  TaxSettingsConfig? _draft;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTabIndex;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    return AdminPermissionGate(
      viewPermission: PermissionCode.configTaxInvoice,
      editPermission: PermissionCode.configTaxInvoice,
      builder: (context, {required canEdit}) => ListView(
        padding: EdgeInsets.all(s.lg),
        children: [
          const PageHeader(
            title: 'Tax & Invoices',
            description:
                'Configure GST rates, SAC codes, invoice numbering, and design the PDF tax invoice.',
          ),
          AppTabs(
            tabs: const ['Invoice template designer', 'GST & numbering rules'],
            selectedIndex: _tabIndex,
            onSelected: (i) => setState(() => _tabIndex = i),
          ),
          SizedBox(height: s.lg),
          if (_tabIndex == 0)
            InvoiceTemplateDesignerScreen(canEdit: canEdit)
          else
            _buildTaxTab(context, canEdit: canEdit),
        ],
      ),
    );
  }

  Widget _buildTaxTab(BuildContext context, {required bool canEdit}) {
    final asyncTax = ref.watch(taxSettingsProvider);
    final s = context.space;
    final c = context.colors;

    return StaffAsyncView<TaxSettingsConfig>(
      value: asyncTax,
      onRetry: () => ref.invalidate(taxSettingsProvider),
      data: (cfg) {
        _draft ??= cfg;
        final d = _draft!;
        final gstinErr = d.gstin.trim().isEmpty
            ? null
            : Validators.gstin(d.gstin);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: EdgeInsets.all(s.md),
              decoration: BoxDecoration(
                color: c.warningSoft,
                borderRadius: context.radii.mdBorder,
                border: Border.all(color: c.warning),
              ),
              child: Row(
                children: [
                  AppIcon(AppIcons.alert, size: 18, color: c.warning),
                  SizedBox(width: s.sm),
                  Expanded(
                    child: Text(
                      'Defaults are placeholders. Confirm GSTIN, SAC codes, and tax treatment with the college accounts office.',
                      style: context.text.body.semibold,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: s.md),
            LinenCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ToggleWithDescription(
                    title: 'Enable GST on venue bookings',
                    description:
                        'Computes intra-state CGST + SGST or inter-state IGST in integer paise.',
                    value: d.gstEnabled,
                    enabled: canEdit,
                    onChanged: (v) =>
                        setState(() => _draft = d.copyWith(gstEnabled: v)),
                  ),
                  SizedBox(height: s.sm),
                  ResponsiveGrid(
                    expandedColumns: 2,
                    children: [
                      AppTextField(
                        label: 'Institution legal name',
                        enabled: canEdit,
                        controller: TextEditingController(text: d.legalName),
                        onChanged: (v) => _draft = d.copyWith(legalName: v),
                      ),
                      AppTextField(
                        label: 'College GSTIN',
                        hintText: 'Leave blank if pending ("GSTIN: to be added")',
                        enabled: canEdit,
                        errorText: gstinErr,
                        controller: TextEditingController(text: d.gstin),
                        onChanged: (v) =>
                            setState(() => _draft = d.copyWith(gstin: v)),
                      ),
                      AppTextField(
                        label: 'Institute state',
                        enabled: canEdit,
                        controller: TextEditingController(
                          text: '${d.stateCode} — ${d.stateName}',
                        ),
                      ),
                      AppDropdown<String>(
                        label: 'Price entry mode',
                        items: const ['exclusive', 'inclusive'],
                        value: d.priceEntryMode,
                        enabled: canEdit,
                        itemLabel: (m) => m == 'exclusive'
                            ? 'Tax-exclusive (GST added on top)'
                            : 'Tax-inclusive (GST extracted)',
                        onChanged: (v) {
                          if (v != null) {
                            setState(() => _draft = d.copyWith(priceEntryMode: v));
                          }
                        },
                      ),
                    ],
                  ),
                  SizedBox(height: s.md),
                  ToggleWithDescription(
                    title: 'Security deposit is taxable',
                    description:
                        'Off by default: refundable deposits are held untaxed.',
                    value: d.depositTaxable,
                    enabled: canEdit,
                    onChanged: (v) =>
                        setState(() => _draft = d.copyWith(depositTaxable: v)),
                  ),
                  ToggleWithDescription(
                    title: 'Split CGST + SGST for Karnataka bookings',
                    description:
                        'Uses IGST automatically when the renter billing state differs.',
                    value: d.splitCgstSgstWhenSameState,
                    enabled: canEdit,
                    onChanged: (v) => setState(
                      () => _draft = d.copyWith(splitCgstSgstWhenSameState: v),
                    ),
                  ),
                  SizedBox(height: s.md),
                  Text('Line categories & SAC codes', style: context.text.h3),
                  SizedBox(height: s.sm),
                  for (var i = 0; i < d.lines.length; i++)
                    Padding(
                      padding: EdgeInsets.only(bottom: s.xs),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: Text(
                              d.lines[i].label,
                              style: context.text.body.semibold,
                            ),
                          ),
                          SizedBox(width: s.md),
                          Expanded(
                            child: AppTextField(
                              label: 'SAC',
                              enabled: canEdit,
                              controller: TextEditingController(
                                text: d.lines[i].sac,
                              ),
                              onChanged: (v) {
                                final next = [...d.lines];
                                next[i] = next[i].copyWith(sac: v);
                                _draft = d.copyWith(lines: next);
                              },
                            ),
                          ),
                          SizedBox(width: s.sm),
                          Expanded(
                            child: AppDropdown<int>(
                              label: 'GST %',
                              items: const [0, 5, 12, 18, 28],
                              value: d.lines[i].ratePercent,
                              enabled: canEdit,
                              itemLabel: (r) => '$r%',
                              onChanged: (r) {
                                if (r != null) {
                                  final next = [...d.lines];
                                  next[i] = next[i].copyWith(ratePercent: r);
                                  setState(
                                    () => _draft = d.copyWith(lines: next),
                                  );
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  SizedBox(height: s.md),
                  ResponsiveGrid(
                    expandedColumns: 2,
                    children: [
                      AppTextField(
                        label: 'Invoice numbering pattern',
                        enabled: canEdit,
                        helperText:
                            'Next invoice: ${d.previewNextNumber(d.invoicePattern)}',
                        controller:
                            TextEditingController(text: d.invoicePattern),
                        onChanged: (v) => setState(
                          () => _draft = d.copyWith(invoicePattern: v),
                        ),
                      ),
                      AppTextField(
                        label: 'Credit note numbering pattern',
                        enabled: canEdit,
                        helperText:
                            'Next credit note: ${d.previewNextNumber(d.creditNotePattern, seq: 2)}',
                        controller:
                            TextEditingController(text: d.creditNotePattern),
                        onChanged: (v) => setState(
                          () => _draft = d.copyWith(creditNotePattern: v),
                        ),
                      ),
                    ],
                  ),
                  if (canEdit) ...[
                    SizedBox(height: s.md),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: AppPrimaryButton(
                        label: 'Save tax & numbering rules',
                        leadingIcon: AppIcons.check,
                        onPressed: gstinErr != null
                            ? null
                            : () async {
                                final res = await ref
                                    .read(superAdminRepositoryProvider)
                                    .saveTaxSettings(_draft!);
                                if (!context.mounted) return;
                                res.fold(
                                  ok: (saved) {
                                    setState(() => _draft = saved);
                                    ref.invalidate(taxSettingsProvider);
                                    AppToast.show(
                                      context,
                                      message: 'Tax configuration saved.',
                                      tone: AppToastTone.success,
                                    );
                                  },
                                  err: (f) => AppToast.show(
                                    context,
                                    message: f.message,
                                    tone: AppToastTone.danger,
                                  ),
                                );
                              },
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
