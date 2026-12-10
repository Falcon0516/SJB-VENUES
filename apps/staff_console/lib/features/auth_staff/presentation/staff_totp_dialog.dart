import 'package:api_client/api_client.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:staff_console/features/shell/data/staff_console_repository.dart';

/// Two-factor TOTP enrollment & verification dialog reachable from the avatar menu.
class StaffTotpDialog extends ConsumerStatefulWidget {
  const StaffTotpDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const StaffTotpDialog(),
    );
  }

  @override
  ConsumerState<StaffTotpDialog> createState() => _StaffTotpDialogState();
}

class _StaffTotpDialogState extends ConsumerState<StaffTotpDialog> {
  String? _totpUri;
  String? _error;
  bool _loading = false;
  bool _confirmed = false;

  @override
  void initState() {
    super.initState();
    _loadEnrollment();
  }

  Future<void> _loadEnrollment() async {
    setState(() => _loading = true);
    final res = await ref.read(staffConsoleRepositoryProvider).enrollTotp();
    if (!mounted) return;
    res.fold(
      ok: (uri) => setState(() {
        _totpUri = uri;
        _loading = false;
      }),
      err: (err) => setState(() {
        _error = err.message;
        _loading = false;
      }),
    );
  }

  Future<void> _confirmCode(String code) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final res =
        await ref.read(staffConsoleRepositoryProvider).confirmTotp(code);
    if (!mounted) return;
    res.fold(
      ok: (_) => setState(() {
        _confirmed = true;
        _loading = false;
      }),
      err: (err) => setState(() {
        _error = err.message;
        _loading = false;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final s = context.space;
    final env = ref.watch(appEnvProvider);

    return AppDialog(
      title: 'Two-factor authentication',
      icon: AppIcons.shieldCheck,
      body: _confirmed
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const StatusPill(
                  label: 'Authenticator active',
                  tone: StatusTone.success,
                  icon: AppIcons.checkCircle,
                ),
                SizedBox(height: s.sm),
                Text(
                  'Your staff account is protected with two-factor authentication.',
                  style: t.body,
                ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Scan or copy this setup key in your authenticator app, then enter the 6-digit code to confirm.',
                  style: t.body,
                ),
                SizedBox(height: s.md),
                if (_loading && _totpUri == null)
                  const AppSkeletonLine(widthFraction: 0.9, height: 36)
                else if (_totpUri != null)
                  Container(
                    padding: EdgeInsets.all(s.sm),
                    decoration: BoxDecoration(
                      color: c.ivory100,
                      borderRadius: context.radii.smBorder,
                      border: Border.all(color: c.line),
                    ),
                    child: SelectableText(
                      _totpUri!,
                      style: t.caption.tabular,
                    ),
                  ),
                SizedBox(height: s.md),
                AppOtpInput(
                  errorText: _error,
                  onCompleted: _confirmCode,
                ),
                if (env.isLocal) ...[
                  SizedBox(height: s.sm),
                  Text(
                    'Local mode: enter any 6 digits (e.g. 000000) to confirm.',
                    style: t.caption,
                  ),
                ],
              ],
            ),
      actions: [
        AppPrimaryButton(
          label: _confirmed ? 'Done' : 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
