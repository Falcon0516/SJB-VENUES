import 'dart:async';

import 'package:api_client/api_client.dart';
import 'package:core/core.dart';
import 'package:design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

@immutable
class _AiSuggestionSpec {
  const _AiSuggestionSpec({
    required this.label,
    required this.icon,
    this.summarizeScope,
  });

  final String label;
  final AppIcons icon;
  final String? summarizeScope;
}

@immutable
class _AiConversationTurn {
  const _AiConversationTurn({
    required this.userQuery,
    this.source = 'rules',
    this.formattedAnswer = '',
    this.blocks = const <AiBlockSection>[],
    this.errorMessage,
  });

  final String userQuery;
  final String source;
  final String formattedAnswer;
  final List<AiBlockSection> blocks;
  final String? errorMessage;
}

/// Interactive Principal AI Advisor panel backed by [staffAiRepositoryProvider].
///
/// Supports natural-language queries (`ask`), one-tap daily/monthly briefings
/// (`summarize`), structured [AiStructuredResponseView] rendering, and smooth
/// GoRouter navigation from AI action chips.
class PrincipalAiPanel extends ConsumerStatefulWidget {
  const PrincipalAiPanel({
    this.initialQuery,
    this.initialScope,
    this.bookingId,
    this.userId,
    this.date,
    this.month,
    this.onNavigate,
    this.compact = false,
    super.key,
  });

  final String? initialQuery;
  final String? initialScope;
  final String? bookingId;
  final String? userId;
  final DateTime? date;
  final String? month;
  final ValueChanged<String>? onNavigate;
  final bool compact;

  @override
  ConsumerState<PrincipalAiPanel> createState() => _PrincipalAiPanelState();
}

class _PrincipalAiPanelState extends ConsumerState<PrincipalAiPanel> {
  static const List<_AiSuggestionSpec> _suggestions = [
    _AiSuggestionSpec(
      label: 'Free slots for internal event this week',
      icon: AppIcons.calendarCheck,
    ),
    _AiSuggestionSpec(
      label: "Summarize today's events",
      icon: AppIcons.calendar,
      summarizeScope: 'day',
    ),
    _AiSuggestionSpec(
      label: 'Summarize this month',
      icon: AppIcons.reports,
      summarizeScope: 'month',
    ),
    _AiSuggestionSpec(
      label: 'Audit pending Principal requests',
      icon: AppIcons.shieldCheck,
    ),
  ];

  final TextEditingController _queryController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<_AiConversationTurn> _turns = <_AiConversationTurn>[];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    final scope = widget.initialScope?.trim();
    final query = widget.initialQuery?.trim();
    if (scope != null && scope.isNotEmpty) {
      unawaited(
        Future<void>.microtask(
          () => _runSummarize(
            scope: scope,
            label: scope == 'day'
                ? "Summarize today's events"
                : 'Summarize this month',
            date: widget.date,
            month: widget.month,
          ),
        ),
      );
    } else if (query != null && query.isNotEmpty) {
      unawaited(
        Future<void>.microtask(() => _submitQuery(query)),
      );
    }
  }

  @override
  void dispose() {
    _queryController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String _currentMonthParam() {
    final nowIst = toIstWallClock(DateTime.now().toUtc());
    final m = nowIst.month.toString().padLeft(2, '0');
    return '${nowIst.year}-$m';
  }

  List<Map<String, String>> _buildHistory() {
    final history = <Map<String, String>>[];
    for (final turn in _turns) {
      history.add({'role': 'user', 'content': turn.userQuery});
      if (turn.formattedAnswer.isNotEmpty) {
        history.add({'role': 'assistant', 'content': turn.formattedAnswer});
      }
    }
    return history;
  }

  List<AiBlockSection> _resolveBlocks(
    List<Map<String, dynamic>> rawBlocks,
    List<StaffAiActionDto> actions,
  ) {
    final parsed = rawBlocks.map(AiBlockSection.fromJson).toList();
    if (!parsed.any((b) => b.kind == 'actions') && actions.isNotEmpty) {
      parsed.add(
        AiBlockSection(
          kind: 'actions',
          title: 'Recommended Actions',
          items: [
            for (final action in actions)
              AiBlockItem(
                label: action.label,
                route: action.route,
                tone: AiBlockTone.navy,
              ),
          ],
        ),
      );
    }
    return parsed;
  }

  Future<void> _submitQuery(String rawQuery) async {
    final query = rawQuery.trim();
    if (query.isEmpty || _isLoading) return;

    setState(() {
      _isLoading = true;
      _queryController.clear();
    });

    final repo = ref.read(staffAiRepositoryProvider);
    final res = await repo.ask(
      query: query,
      date: widget.date,
      month: widget.month,
      bookingId: widget.bookingId,
      userId: widget.userId,
      history: _buildHistory(),
    );

    if (!mounted) return;
    res.fold(
      ok: (data) {
        setState(() {
          _isLoading = false;
          _turns.add(
            _AiConversationTurn(
              userQuery: query,
              source: data.source,
              formattedAnswer: data.formattedAnswer,
              blocks: _resolveBlocks(data.blocks, data.actions),
            ),
          );
        });
      },
      err: (failure) {
        setState(() {
          _isLoading = false;
          _turns.add(
            _AiConversationTurn(
              userQuery: query,
              errorMessage: failure.message,
            ),
          );
        });
      },
    );
    _scrollToLatest();
  }

  Future<void> _runSummarize({
    required String scope,
    required String label,
    DateTime? date,
    String? month,
  }) async {
    if (_isLoading) return;
    setState(() => _isLoading = true);

    final effectiveDate =
        scope == 'day' ? (date ?? DateTime.now().toUtc()) : date;
    final effectiveMonth =
        scope == 'month' ? (month ?? _currentMonthParam()) : month;

    final repo = ref.read(staffAiRepositoryProvider);
    final res = await repo.summarize(
      scope: scope,
      date: effectiveDate,
      month: effectiveMonth,
    );

    if (!mounted) return;
    res.fold(
      ok: (data) {
        setState(() {
          _isLoading = false;
          _turns.add(
            _AiConversationTurn(
              userQuery: label,
              source: data.source,
              formattedAnswer: data.formattedAnswer,
              blocks: _resolveBlocks(data.blocks, data.actions),
            ),
          );
        });
      },
      err: (failure) {
        setState(() {
          _isLoading = false;
          _turns.add(
            _AiConversationTurn(
              userQuery: label,
              errorMessage: failure.message,
            ),
          );
        });
      },
    );
    _scrollToLatest();
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: context.motion.base,
        curve: context.motion.curveStandard,
      );
    });
  }

  void _handleSuggestionTap(_AiSuggestionSpec spec) {
    if (spec.summarizeScope != null) {
      unawaited(
        _runSummarize(
          scope: spec.summarizeScope!,
          label: spec.label,
        ),
      );
    } else {
      unawaited(_submitQuery(spec.label));
    }
  }

  void _handleAction(AiBlockItem action) {
    final route = action.route?.trim();
    if (route == null || route.isEmpty) return;
    if (widget.onNavigate != null) {
      widget.onNavigate!(route);
      return;
    }
    GoRouter.maybeOf(context)?.go(route);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = context.space;
    final t = context.text;
    final r = context.radii;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Suggestion chips
        Padding(
          padding: EdgeInsets.fromLTRB(
            widget.compact ? s.md : s.lg,
            s.sm,
            widget.compact ? s.md : s.lg,
            s.sm,
          ),
          child: Wrap(
            spacing: s.xs,
            runSpacing: s.xs,
            children: [
              for (final spec in _suggestions)
                AppFilterChip(
                  label: spec.label,
                  leadingIcon: spec.icon,
                  secondaryBrass: true,
                  selected: false,
                  onSelected: (_) => _handleSuggestionTap(spec),
                ),
            ],
          ),
        ),
        Divider(color: c.line, height: 1),

        // Conversation feed
        Expanded(
          child: _turns.isEmpty && !_isLoading
              ? Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(s.lg),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: LinenCard(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: c.brass100,
                                borderRadius: r.mdBorder,
                                border: Border.all(color: c.brass500),
                              ),
                              child: Center(
                                child: AppIcon(
                                  AppIcons.customise,
                                  color: c.brassInk,
                                ),
                              ),
                            ),
                            SizedBox(height: s.md),
                            Text(
                              'Ask about free slots, events, or requesters',
                              style: t.h3,
                              textAlign: TextAlign.center,
                            ),
                            SizedBox(height: s.xs),
                            Text(
                              'Every reply is grounded in live bookings, calendar blocks, and verified organiser history.',
                              style: t.body.withColor(c.inkMuted),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              : ListView.separated(
                  controller: _scrollController,
                  padding: EdgeInsets.all(widget.compact ? s.md : s.lg),
                  itemCount: _turns.length + (_isLoading ? 1 : 0),
                  separatorBuilder: (_, __) => SizedBox(height: s.md),
                  itemBuilder: (context, index) {
                    if (index >= _turns.length) {
                      return const _AiLoadingBubble();
                    }
                    final turn = _turns[index];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.centerRight,
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 600),
                            padding: EdgeInsets.symmetric(
                              horizontal: s.md,
                              vertical: s.sm,
                            ),
                            decoration: BoxDecoration(
                              color: c.navy900,
                              borderRadius: r.mdBorder,
                            ),
                            child: Text(
                              turn.userQuery,
                              style: t.body.semibold.withColor(c.onNavy),
                            ),
                          ),
                        ),
                        SizedBox(height: s.sm),
                        if (turn.errorMessage != null)
                          ErrorStateView(
                            message: turn.errorMessage,
                            onRetry: () => _submitQuery(turn.userQuery),
                          )
                        else
                          LinenCard(
                            padding: EdgeInsets.all(s.md),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    AppIcon(
                                      AppIcons.customise,
                                      size: 16,
                                      color: c.brassInk,
                                    ),
                                    SizedBox(width: s.xs),
                                    Text(
                                      'Principal AI Advisor',
                                      style: t.caption.semibold
                                          .withColor(c.brassInk),
                                    ),
                                    const Spacer(),
                                    StatusPill(
                                      label: turn.source.toUpperCase(),
                                      tone: StatusTone.neutral,
                                    ),
                                  ],
                                ),
                                SizedBox(height: s.sm),
                                AiStructuredResponseView(
                                  blocks: turn.blocks,
                                  fallbackMarkdown: turn.formattedAnswer,
                                  onClarificationSelected: (option) {
                                    final next = option.queryAppend?.trim();
                                    unawaited(
                                      _submitQuery(
                                        (next != null && next.isNotEmpty)
                                            ? next
                                            : option.label,
                                      ),
                                    );
                                  },
                                  onActionSelected: _handleAction,
                                ),
                              ],
                            ),
                          ),
                      ],
                    );
                  },
                ),
        ),

        // Input composer bar
        Divider(color: c.line, height: 1),
        Padding(
          padding: EdgeInsets.all(widget.compact ? s.sm : s.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: AppTextField(
                  controller: _queryController,
                  label: 'Ask Principal AI',
                  hintText:
                      'e.g. Check Main Auditorium slots on Friday or verify VH-2026-0412...',
                  prefixIcon: AppIcons.customise,
                  onSubmitted: _submitQuery,
                ),
              ),
              SizedBox(width: s.sm),
              AppPrimaryButton(
                label: 'Ask',
                leadingIcon: AppIcons.send,
                isLoading: _isLoading,
                onPressed: _isLoading
                    ? null
                    : () => _submitQuery(_queryController.text),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AiLoadingBubble extends StatelessWidget {
  const _AiLoadingBubble();

  @override
  Widget build(BuildContext context) {
    final s = context.space;
    return LinenCard(
      padding: EdgeInsets.all(s.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Verifying live campus schedule & records...',
            style: context.text.caption.semibold
                .withColor(context.colors.inkMuted),
          ),
          SizedBox(height: s.xs),
          const AppSkeletonLine(height: 16),
          SizedBox(height: s.xs),
          const SizedBox(width: 220, child: AppSkeletonLine(height: 16)),
        ],
      ),
    );
  }
}

/// Modal helper so any staff screen can open [PrincipalAiPanel] contextually.
abstract final class PrincipalAiDialog {
  static Future<void> show(
    BuildContext context, {
    String? initialQuery,
    String? initialScope,
    String? bookingId,
    String? userId,
    DateTime? date,
    String? month,
    ValueChanged<String>? onNavigate,
  }) {
    final router = GoRouter.maybeOf(context);
    return showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        final c = dialogCtx.colors;
        final s = dialogCtx.space;
        final t = dialogCtx.text;
        return Dialog(
          backgroundColor: c.ivory50,
          shape: RoundedRectangleBorder(
            borderRadius: dialogCtx.radii.lgBorder,
            side: BorderSide(color: c.line),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920, maxHeight: 740),
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(s.lg, s.md, s.md, s.sm),
                  child: Row(
                    children: [
                      Container(
                        padding: EdgeInsets.all(s.xs),
                        decoration: BoxDecoration(
                          color: c.brass100,
                          borderRadius: dialogCtx.radii.smBorder,
                          border: Border.all(color: c.brass500),
                        ),
                        child: AppIcon(
                          AppIcons.customise,
                          size: 18,
                          color: c.brassInk,
                        ),
                      ),
                      SizedBox(width: s.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Principal AI Advisor', style: t.h3),
                            Text(
                              'Live verified campus intelligence',
                              style: t.caption.withColor(c.inkMuted),
                            ),
                          ],
                        ),
                      ),
                      AppIconButton(
                        icon: AppIcons.close,
                        tooltip: 'Close AI Advisor',
                        onPressed: () => Navigator.of(dialogCtx).pop(),
                      ),
                    ],
                  ),
                ),
                Divider(color: c.line, height: 1),
                Expanded(
                  child: PrincipalAiPanel(
                    initialQuery: initialQuery,
                    initialScope: initialScope,
                    bookingId: bookingId,
                    userId: userId,
                    date: date,
                    month: month,
                    compact: true,
                    onNavigate: (route) {
                      Navigator.of(dialogCtx).pop();
                      if (onNavigate != null) {
                        onNavigate(route);
                      } else {
                        router?.go(route);
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
