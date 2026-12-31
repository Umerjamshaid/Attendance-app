import 'package:attendance/config/ui_tokens.dart';
import 'package:attendance/config/app_icons.dart';

import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:attendance/widgets/history/history_date_strip.dart';

import 'package:attendance/config/app_theme.dart';
import 'package:attendance/providers/attendance_history_provider.dart';
import 'package:attendance/providers/auth_provider.dart';
import 'package:attendance/widgets/user-profile/profile_section_card.dart';
import 'package:attendance/widgets/demo_mode_notice.dart';
import 'package:attendance/screens/profile/settings_sheets.dart';
import 'package:attendance/widgets/history/weekly_check_ins.dart';
import 'package:attendance/widgets/history/attendance_card.dart';
import 'package:attendance/widgets/history/check_in_replay.dart';
import 'package:attendance/widgets/history/history_calendar.dart';
import 'package:attendance/widgets/history/history_header.dart';
import 'package:attendance/widgets/history/history_subgroups.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  static const double _contentMaxWidth = 560;

  // Scroll-driven app bar divider. Only the divider rebuilds.
  final ScrollController _scroll = ScrollController();
  final ValueNotifier<bool> _scrolled = ValueNotifier(false);

  DateTime? _selectedDay;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final userId = context.read<AuthProvider>().currentUser?.id;
      final historyProvider = context.read<AttendanceHistoryProvider>();

      if (userId != null && historyProvider.records.isEmpty) {
        historyProvider.loadHistory(userId);
      }
    });
  }

  @override
  void dispose() {
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    _scrolled.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    _scrolled.value = _scroll.offset > 4;
  }

  Future<void> _onRefresh() async {
    HapticFeedback.lightImpact();
    final userId = context.read<AuthProvider>().currentUser?.id;
    if (userId != null) {
      await context.read<AttendanceHistoryProvider>().loadHistory(
        userId,
        force: true,
      );
    }
  }

  Future<void> _openCalendar(AttendanceHistoryProvider history) async {
    final day = await showHistoryCalendar(
      context,
      today: history.today,
      recordedDays: {for (final group in history.groups) group.day},
      selectedDay: _selectedDay,
    );
    if (mounted && day != null) _filterByDay(day);
  }

  void _filterByDay(DateTime? day) {
    if (_selectedDay == day) return;
    setState(() => _selectedDay = day);
    if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.minScrollExtent);
  }

  Future<void> _statistics(AttendanceHistoryProvider history) async {
    final replay = await showSettingsSheet<bool>(
      context,
      (sheet) => ListenableBuilder(
        listenable: history,
        builder: (context, _) => Material(
          color: sheet.colors.surface,
        borderRadius: BorderRadius.circular(ProfileUi.sheetRadius),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 20, end: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          'Statistics',
                          style: Theme.of(sheet).textTheme.headlineSmall,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Check-in replay',
                      icon: const Icon(AppIcons.history),
                      onPressed: () => Navigator.pop(sheet, true),
                    ),
                    IconButton(
                      tooltip: 'Close statistics',
                      icon: const Icon(AppIcons.x),
                      onPressed: () => Navigator.pop(sheet),
                    ),
                  ],
                ),
              ),
              WeeklyCheckIns(
                groups: history.groups,
                today: history.today,
                selected: _selectedDay,
              ),
              HistoryHeader(
                title: 'Your attendance',
                present: history.presentCount,
                absent: history.absentCount,
              ),
              _HistoryOverview(
                present: history.presentCount,
                absent: history.absentCount,
                total: history.presentCount + history.absentCount,
                streak: history.currentStreak,
                monthlyRate: history.monthlyRate,
                isLoading: false,
              ),
            ],
          ),
        ),
      ),
      ),
    );
    if (mounted && replay == true) {
      await showCheckInReplay(context, history.records);
    }
  }

  @override
  Widget build(BuildContext context) {
    final historyProvider = context.watch<AttendanceHistoryProvider>();
    final allGroups = historyProvider.groups;
    final selectedDay = _selectedDay;
    final groups = selectedDay == null
        ? allGroups
        : allGroups.where((group) => group.day == selectedDay).toList();
    final historyReady =
        !historyProvider.isLoading && historyProvider.error == null;

    final width = MediaQuery.sizeOf(context).width;
    final sidePad = width > _contentMaxWidth
        ? (width - _contentMaxWidth) / 2
        : 0.0;

    final canvas = context.colors.surfaceContainerLow;
    return Theme(
      data: Theme.of(context).copyWith(scaffoldBackgroundColor: canvas),
      child: Scaffold(
        body: RefreshIndicator(
          color: context.colors.primary,
          backgroundColor: context.colors.surfaceContainerLow,
          // Start the spinner below the pinned app bar.
          edgeOffset: MediaQuery.paddingOf(context).top + kToolbarHeight,
          onRefresh: _onRefresh,
          child: HistorySubgroups(
            controller: _scroll,
            groups: historyProvider.isLoading || historyProvider.error != null
                ? const []
                : groups,
            sidePadding: sidePad + ProfileUi.gutter,
            pinnedTop: MediaQuery.paddingOf(context).top + kToolbarHeight + 1,
            bottomPadding: 40 + MediaQuery.paddingOf(context).bottom,
            today: historyProvider.today,
            itemBuilder: (context, record) => CompactAttendanceCard(
              key: ValueKey('attendance-card:${record.id}'),
              record: record,
            ),
            leadingSlivers: [
              _buildSliverAppBar(
                month: selectedDay ?? historyProvider.today,
                syncing: historyProvider.isLoading,
                openStatistics: historyReady && allGroups.isNotEmpty
                    ? () => _statistics(historyProvider)
                    : null,
                openCalendar: historyReady && allGroups.isNotEmpty
                    ? () => _openCalendar(historyProvider)
                    : null,
              ),
              if (historyProvider.isDemoMode)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    sidePad + ProfileUi.gutter,
                    12,
                    sidePad + ProfileUi.gutter,
                    0,
                  ),
                  sliver: const SliverToBoxAdapter(child: DemoModeNotice()),
                ),
              if (historyReady && allGroups.isNotEmpty)
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(sidePad, 12, sidePad, 0),
                  sliver: SliverToBoxAdapter(
                    child: HistoryDateStrip(
                      today: historyProvider.today,
                      selected: selectedDay,
                      groups: allGroups,
                      onFilter: _filterByDay,
                    ),
                  ),
                ),
              if (selectedDay != null)
                SliverToBoxAdapter(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Padding(
                      padding: EdgeInsetsDirectional.only(start: sidePad + 8),
                      child: Tooltip(
                        message: 'Clear date filter',
                        child: TextButton.icon(
                          onPressed: () => _filterByDay(null),
                          icon: const Icon(AppIcons.chevronLeft, size: 17),
                          label: const Text('All dates'),
                        ),
                      ),
                    ),
                  ),
                ),
              if (historyProvider.isLoading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      semanticsLabel: 'Loading history',
                    ),
                  ),
                )
              else if (historyProvider.error != null)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptyState(
                    icon: AppIcons.alertCircle,
                    title: 'Something went wrong',
                    subtitle: 'Could not load your history. Check your connection and try again.',
                    isError: true,
                    onRefresh: _onRefresh,
                  ),
                )
              else if (groups.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptyState(
                    icon: AppIcons.history,
                    title: selectedDay == null
                        ? 'No history yet'
                        : 'No records on this date',
                    subtitle: selectedDay == null
                        ? 'Your attendance activity will show up here.'
                        : 'Clear the date filter to see all history.',
                    onRefresh: _onRefresh,
                  ),
                )
              else
                const SliverToBoxAdapter(child: SizedBox(height: 8)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSliverAppBar({
    required DateTime month,
    required bool syncing,
    required VoidCallback? openStatistics,
    required VoidCallback? openCalendar,
  }) {
    return SliverAppBar(
      pinned: true,
      backgroundColor: context.colors.surfaceContainerLow,
      automaticallyImplyLeading: false,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: false,
      titleSpacing: ProfileUi.gutter,
      title: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          'History',
          style: ProfileUi.body(
            context,
            weight: FontWeight.w600,
          ).copyWith(fontSize: 30),
        ),
      ),
      actions: [
        if (syncing)
          Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox.square(
              dimension: AppLayout.compactIconSize,
              child: CircularProgressIndicator(
                semanticsLabel: 'Syncing history',
                strokeWidth: 2,
                value: MediaQuery.disableAnimationsOf(context) ? 1 : null,
              ),
            ),
          ),
        if (openCalendar != null)
          if (MediaQuery.textScalerOf(context).scale(14) > 18 ||
              MediaQuery.sizeOf(context).width < 360)
            IconButton.filledTonal(
              tooltip: 'Filter by date',
              onPressed: openCalendar,
              icon: const Icon(AppIcons.calendar),
            )
          else
            Tooltip(
              message: 'Filter by date',
              child: FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: context.colors.surface,
                  foregroundColor: context.colors.onSurface,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  minimumSize: const Size(48, 44),
                ),
                onPressed: openCalendar,
                icon: const Icon(AppIcons.calendar, size: 17),
                label: Text(DateFormat.yMMM().format(month)),
              ),
            ),
        if (openStatistics != null)
          IconButton.filled(
            tooltip: 'Statistics',
            style: IconButton.styleFrom(
              backgroundColor: context.colors.onSurface,
              foregroundColor: context.colors.surface,
              minimumSize: const Size.square(44),
            ),
            onPressed: openStatistics,
            icon: Icon(
              AppIcons.statistics,
              color: context.colors.surface,
              size: AppLayout.compactIconSize,
            ),
          ),
        const SizedBox(width: 12),
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: ValueListenableBuilder<bool>(
          valueListenable: _scrolled,
          builder: (_, scrolled, _) => AnimatedOpacity(
            opacity: scrolled ? 1 : 0,
            duration: AppMotion.duration(context, AppMotion.fast),
            child: Divider(
              height: 1,
              thickness: 1,
              color: context.colors.outlineVariant,
            ),
          ),
        ),
      ),
    );
  }
}

// --- Overview ---
class _HistoryOverview extends StatelessWidget {
  final int present;
  final int absent;
  final int total;
  final int streak;
  final double monthlyRate;
  final bool isLoading;

  const _HistoryOverview({
    required this.present,
    required this.absent,
    required this.total,
    required this.streak,
    required this.monthlyRate,
    required this.isLoading,
  });

  String _days(int n) => n == 1 ? '1 day' : '$n days';

  @override
  Widget build(BuildContext context) {
    final int rate = total > 0 ? ((present / total) * 100).round() : 0;

    return ProfileSectionCard(
      label: 'Overview',
      // Full-width separators: this card has no leading icon column.
      dividerIndent: ProfileUi.rowInset,
      children: [
        Padding(
          padding: const EdgeInsets.all(20),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final scale = math.max(
                1.0,
                MediaQuery.textScalerOf(context).scale(18) / 18,
              );
              final ringSize = math.min(constraints.maxWidth, 84 * scale);
              final ring = _MonthRing(
                progress: monthlyRate,
                isLoading: isLoading,
                dimension: ringSize,
              );
              final streakFact = _Fact(
                value: isLoading ? null : _days(streak),
                label: 'Current streak',
                color: context.attendanceWarning,
              );
              final rateFact = _Fact(
                value: isLoading ? null : '$rate%',
                label: 'Overall rate',
                color: context.colors.primary,
              );
              if (constraints.maxWidth < ringSize + 20 + 120 * scale) {
                return Column(
                  children: [
                    ring,
                    const SizedBox(height: 20),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: streakFact),
                        const SizedBox(width: 20),
                        Expanded(child: rateFact),
                      ],
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  ring,
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        streakFact,
                        const SizedBox(height: 14),
                        rateFact,
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Dot + label under a value, left aligned. A null [value] shows a dash.
class _Fact extends StatelessWidget {
  final String? value;
  final String label;
  final Color color;

  const _Fact({required this.value, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label: ${value ?? 'loading'}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value ?? '—',
              style: AppTypography.style(
                fontSize: 20,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: context.colors.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  style: ProfileUi.caption(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Progress ring for the current month. Animates to its value.
class _MonthRing extends StatelessWidget {
  final double progress;
  final bool isLoading;
  final double dimension;

  const _MonthRing({
    required this.progress,
    required this.isLoading,
    required this.dimension,
  });

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final target = isLoading ? 0.0 : progress.clamp(0.0, 1.0).toDouble();

    return Semantics(
      label:
          'This month: ${isLoading ? 'loading' : '${(target * 100).round()} percent'}',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: dimension,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: target),
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
          builder: (_, value, _) => Stack(
            fit: StackFit.expand,
            children: [
              PieChart(
                PieChartData(
                  pieTouchData: PieTouchData(enabled: false),
                  centerSpaceRadius: dimension / 2 - 7,
                  startDegreeOffset: -90,
                  sectionsSpace: 0,
                  sections: [
                    if (value > 0)
                      PieChartSectionData(
                        value: value,
                        radius: 7,
                        showTitle: false,
                        color: context.colors.tertiary,
                      ),
                    if (value < 1)
                      PieChartSectionData(
                        value: 1 - value,
                        radius: 7,
                        showTitle: false,
                        color: context.colors.onSurface.withValues(alpha: .12),
                      ),
                  ],
                ),
                duration: Duration.zero,
              ),
              Padding(
                padding: const EdgeInsets.all(8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isLoading ? '—' : '${(value * 100).round()}%',
                        style: AppTypography.style(
                          fontSize: 18,
                          height: 1.2,
                          fontWeight: FontWeight.w600,
                          color: context.colors.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        'This month',
                        style: ProfileUi.caption(context)
                            .copyWith(fontSize: 10.5),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isError;
  final VoidCallback? onRefresh;

  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.isError = false,
    this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        ProfileUi.gutter + 4,
        ProfileUi.gutter + 4,
        ProfileUi.gutter + 4,
        ProfileUi.gutter + 4 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: context.colors.surfaceContainerLow,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 24),
          ),
          const SizedBox(height: 20),
          Semantics(
            header: true,
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: AppTypography.style(
                fontSize: 18,
                height: 1.3,
                fontWeight: FontWeight.w600,
                color: context.colors.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Semantics(
            liveRegion: isError,
            child: Text(
              subtitle,
              textAlign: TextAlign.center,
              style: ProfileUi.small(context).copyWith(height: 1.45),
            ),
          ),
          if (onRefresh != null) ...[
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onRefresh,
              icon: const Icon(AppIcons.refresh, size: 24),
              label: const Text('Refresh'),
              style: FilledButton.styleFrom(
                backgroundColor: context.colors.surfaceContainerLow,
                foregroundColor: context.colors.onSurface,
                elevation: 0,
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 20),
                shape: const StadiumBorder(),
                textStyle: AppTypography.style(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
