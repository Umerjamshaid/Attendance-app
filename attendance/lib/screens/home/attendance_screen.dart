import 'package:attendance/widgets/app_toast.dart';
import 'package:attendance/widgets/home/today_clocks.dart';
import 'package:attendance/config/ui_tokens.dart';
import 'package:attendance/config/app_icons.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:attendance/config/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:attendance/models/employees_model.dart';
import 'package:attendance/providers/attendance_history_provider.dart';
import 'package:attendance/providers/attendance_provider.dart';
import 'package:attendance/services/attendance_submission_service_factory.dart';
import 'package:attendance/services/location_service.dart';
import 'package:attendance/services/network_status.dart';
import 'package:attendance/widgets/home/attendance_button.dart';
import 'package:attendance/widgets/home/check_in_progress.dart';
import 'package:attendance/widgets/demo_mode_notice.dart';
import 'package:attendance/widgets/office/office_selector_header.dart';
import 'package:attendance/widgets/home/attendance_summary_card.dart';
import 'package:attendance/widgets/home/check_in_status_card.dart';
import 'package:attendance/widgets/in_app_notification.dart';
import 'package:attendance/widgets/user-profile/profile_section_card.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

class AttendanceScreen extends StatefulWidget {
  final Employee employee;

  const AttendanceScreen({super.key, required this.employee});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen>
    with SingleTickerProviderStateMixin {
  bool _isCheckedIn = false;
  String _checkInTime = '';
  CheckInStage? _stage;
  int _confirmedCheckIns = 0;
  late AnimationController _successController;
  late Animation<double> _scaleAnimation;

  // Scroll-driven app bar divider. Only the divider rebuilds.
  final ScrollController _scroll = ScrollController();
  final ValueNotifier<bool> _scrolled = ValueNotifier(false);
  Timer? _officeMidnightTimer;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);

    _isCheckedIn = widget.employee.isPresentToday;
    _checkInTime = widget.employee.checkInTime ?? '';

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<AttendanceProvider>().initialize();
      context.read<AttendanceHistoryProvider>().loadHistory(widget.employee.id);
      _scheduleOfficeMidnightRefresh();
    });

    _successController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );

    _scaleAnimation = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _successController, curve: Curves.easeOutBack),
    );

    if (_isCheckedIn) {
      _successController.forward();
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    _scrolled.value = _scroll.offset > 4;
  }

  void _handleCheckIn() async {
    final attendanceProvider = context.read<AttendanceProvider>();
    final historyProvider = context.read<AttendanceHistoryProvider>();
    if (_stage != null ||
        attendanceProvider.isLoading ||
        attendanceProvider.isPreview) {
      return;
    }
    XFile? image;
    setState(() => _stage = CheckInStage.camera);
    try {
      // 1. Check Camera Permission (shows the system prompt if not yet granted)
      var cameraStatus = await Permission.camera.status;
      if (!cameraStatus.isGranted) {
        cameraStatus = await Permission.camera.request();
      }

      if (!cameraStatus.isGranted) {
        if (!mounted) return;

        // If the user permanently denied it, guide them to app settings.
        if (cameraStatus.isPermanentlyDenied) {
          AppToast.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '✗ Camera permission is blocked. Enable it in Settings.',
                style: AppTypography.style(fontWeight: FontWeight.w600),
              ),
              behavior: SnackBarBehavior.floating,
              action: SnackBarAction(
                label: 'Settings',
                onPressed: openAppSettings,
              ),
            ),
            kind: ToastKind.error,
          );
        } else {
          AppToast.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '✗ Camera permission is required to check in.',
                style: AppTypography.style(fontWeight: FontWeight.w600),
              ),
              behavior: SnackBarBehavior.floating,
            ),
            kind: ToastKind.error,
          );
        }
        return;
      }

      // 2. Open front camera and take a photo
      if (!mounted) return;
      final ImagePicker picker = ImagePicker();
      try {
        image = await picker.pickImage(
          source: ImageSource.camera,
          preferredCameraDevice: CameraDevice.front,
          maxWidth: 600,
          maxHeight: 600,
          imageQuality: 80,
        );
      } catch (e) {
        if (!mounted) return;
        AppToast.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✗ Failed to open camera: $e',
              style: AppTypography.style(fontWeight: FontWeight.w600),
            ),
            behavior: SnackBarBehavior.floating,
          ),
          kind: ToastKind.error,
        );
        return;
      }

      if (image == null) return; // User cancelled
      if (!mounted) return;
      final capturedAt = DateTime.now();

      setState(() => _stage = CheckInStage.photo);

      try {
        // 3. Convert image to base64
        final bytes = await image.readAsBytes();
        if (!mounted) return;
        final base64Image = base64Encode(bytes);

        // 4. Fetch verified GPS location
        setState(() => _stage = CheckInStage.location);
        final position = await LocationService().getVerifiedLocation();
        if (!mounted) return;
        attendanceProvider.backend?.validateContext();
        setState(() => _stage = CheckInStage.saving);

        if (attendanceProvider.isCompanyMode) {
          final record = await attendanceProvider.submitPhoto(
            requestId: attendanceProvider.newRequestId(),
            base64Image: base64Image,
            latitude: position.latitude,
            longitude: position.longitude,
            accuracy: position.accuracy,
            capturedAt: capturedAt,
          );
          if (!mounted) return;
          historyProvider.acceptSubmittedRecord(record);
          setState(() {
            _isCheckedIn = true;
            _checkInTime = attendanceProvider.checkInTime;
            _confirmedCheckIns++;
          });
          _successController.forward();
          if (!InAppNotification.show(
            context,
            const InAppNotification(
              title: 'Check-in saved.',
              kind: InAppNotificationKind.success,
            ),
          )) {
            AppToast.of(context).showSnackBar(
              const SnackBar(content: Text('Check-in saved.')),
              kind: ToastKind.success,
            );
          }
          return;
        }

        // 5. Submit through the configured attendance service.
        await attendanceSubmissionService.submit(
          employeeId: widget.employee.id,
          latitude: position.latitude,
          longitude: position.longitude,
          base64Image: base64Image,
          attendanceDateTime: DateTime.now(),
        );

        // 6. Run the local location validation and update check-in state.
        final canCheckIn = await attendanceProvider.attemptCheckIn(
          widget.employee.id,
        );

        if (!mounted) return;

        if (!canCheckIn) {
          throw Exception(
            attendanceProvider.error ?? 'Location validation failed.',
          );
        }

        // 7. Successful validation and submission - update local state.
        setState(() {
          _isCheckedIn = true;
          _checkInTime = attendanceProvider.checkInTime;
        });
        _successController.forward();

        // 8. Mark attendance in history (Persists to backend)
        final success = await historyProvider.markAttendanceNow(
          userId: widget.employee.id,
          isPresent: true,
          device: attendanceProvider.deviceModel,
        );

        if (!mounted) return;

        if (success) {
          setState(() => _confirmedCheckIns++);
          AppToast.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '✓ Attendance marked successfully!',
                style: AppTypography.style(fontWeight: FontWeight.w600),
              ),
              duration: const Duration(seconds: 2),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            kind: ToastKind.success,
          );
        } else {
          throw Exception(
            historyProvider.error ?? 'Connection failed. Try again.',
          );
        }
      } catch (e) {
        if (!mounted) return;

        // Revert states
        setState(() {
          _isCheckedIn = false;
          _checkInTime = '';
        });
        _successController.reverse();

        AppToast.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✗ ${e.toString().replaceAll('Exception: ', '')}',
              style: AppTypography.style(fontWeight: FontWeight.w600),
            ),
            duration: const Duration(seconds: 4),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          kind: ToastKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _stage = null);
      if (attendanceProvider.isCompanyMode && image != null) {
        try {
          await File(image.path).delete();
        } catch (_) {
          /* The platform may have already cleared its temporary capture. */
        }
      }
    }
  }

  Duration _officeMidnightDelay(DateTime now) {
    final elapsed =
        now.hour * Duration.microsecondsPerHour +
        now.minute * Duration.microsecondsPerMinute +
        now.second * Duration.microsecondsPerSecond +
        now.millisecond * Duration.microsecondsPerMillisecond +
        now.microsecond;
    final remaining = Duration(days: 1).inMicroseconds - elapsed;
    return Duration(microseconds: remaining > 0 ? remaining : 1);
  }

  void _scheduleOfficeMidnightRefresh() {
    _officeMidnightTimer?.cancel();
    if (!mounted) return;
    final history = context.read<AttendanceHistoryProvider>();
    final now = context.read<AttendanceProvider>().backend?.companyNow ??
        DateTime.now();
    final officeDay = history.today;
    _officeMidnightTimer = Timer(_officeMidnightDelay(now), () {
      if (!mounted) return;
      final history = context.read<AttendanceHistoryProvider>();
      final dayChanged = history.today != officeDay;
      setState(() {
        if (dayChanged) {
          _isCheckedIn = false;
          _checkInTime = '';
        }
      });
      unawaited(history.loadHistory(widget.employee.id, force: true));
      _scheduleOfficeMidnightRefresh();
    });
  }

  @override
  void didUpdateWidget(covariant AttendanceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.employee.id != widget.employee.id) {
      setState(() {
        _isCheckedIn = widget.employee.isPresentToday;
        _checkInTime = widget.employee.checkInTime ?? '';
      });
      if (_isCheckedIn) {
        _successController.forward();
      } else {
        _successController.reverse();
      }
      context.read<AttendanceHistoryProvider>().loadHistory(widget.employee.id);
    }
  }

  @override
  void dispose() {
    _officeMidnightTimer?.cancel();
    _successController.dispose();
    _scroll
      ..removeListener(_onScroll)
      ..dispose();
    _scrolled.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final attendanceProvider = context.watch<AttendanceProvider>();
    final historyProvider = context.watch<AttendanceHistoryProvider>();
    final submissionService = attendanceSubmissionService;
    final offline =
        !attendanceProvider.isPreview &&
        context.select((NetworkStatus? status) => status?.offline ?? false);
    final canUpload =
        !offline &&
        attendanceProvider.isUploadEnabled &&
        (attendanceProvider.isCompanyMode
            ? !attendanceProvider.isPreview
            : submissionService.isAvailable);

    bool isCheckedIn;
    if (attendanceProvider.isCompanyMode) {
      isCheckedIn = historyProvider.isPresentToday;
    } else if (historyProvider.records.isNotEmpty) {
      isCheckedIn = historyProvider.isPresentToday || _isCheckedIn;
    } else {
      isCheckedIn = _isCheckedIn;
    }
    final historyLoading =
        historyProvider.isLoading && historyProvider.records.isEmpty;

    return Scaffold(
      body: RefreshIndicator(
        color: context.colors.primary,
        backgroundColor: context.colors.surfaceContainerLow,
        // Start the spinner below the pinned app bar.
        edgeOffset: MediaQuery.paddingOf(context).top + kToolbarHeight,
        onRefresh: () async {
          if (offline) return;
          HapticFeedback.lightImpact();
          await Future.wait([
            context.read<AttendanceProvider>().initialize(),
            context.read<AttendanceHistoryProvider>().loadHistory(
              widget.employee.id,
              force: true,
            ),
          ]);
        },
        child: CustomScrollView(
          controller: _scroll,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            _buildSliverAppBar(),
            SliverToBoxAdapter(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const OfficeSelectorHeader(),
                      if (attendanceProvider.isPreview) const DemoModeNotice(),
                      const SizedBox(height: 24),
                      _LiveClockHero(isCheckedIn: isCheckedIn, stage: _stage),
                      const SizedBox(height: 16),
                      Center(
                        child: AttendanceButton(
                          isLoading:
                              _stage != null || attendanceProvider.isLoading,
                          onTap: _handleCheckIn,
                          confirmedCheckIns: _confirmedCheckIns,
                          pulseEnabled: !isCheckedIn,
                          isUploadEnabled: canUpload,
                          uploadLabel: canUpload
                              ? 'Check in'
                              : offline
                              ? 'Offline'
                              : attendanceProvider.isPreview
                              ? 'Read-only preview'
                              : (attendanceProvider.isCompanyMode ||
                                    submissionService.isAvailable)
                              ? attendanceProvider.uploadButtonLabel
                              : submissionService.unavailableMessage,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TodayClocks(
                        records: historyProvider.records,
                        today: historyProvider.today,
                        unavailable: historyLoading || historyProvider.error != null,
                      ),
                      CheckInStatusCard(
                        isCheckedIn: isCheckedIn,
                        checkInTime: attendanceProvider.checkInTime.isNotEmpty
                            ? attendanceProvider.checkInTime
                            : _checkInTime,
                        scaleAnimation: _scaleAnimation,
                      ),
                      AttendanceSummaryCard(
                        isCheckedIn: isCheckedIn,
                        monthlyRate: historyProvider.monthlyRate,
                        streak: historyProvider.currentStreak,
                        isLoading: historyLoading,
                      ),
                      const _LocationNote(),
                      SizedBox(
                        height: 32 + MediaQuery.paddingOf(context).bottom,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSliverAppBar() {
    return SliverAppBar(
      pinned: true,
      automaticallyImplyLeading: false,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: true,
      title: Text(
        'Attendance',
        style: ProfileUi.body(context, weight: FontWeight.w600),
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: ValueListenableBuilder<bool>(
          valueListenable: _scrolled,
          builder: (_, scrolled, _) => AnimatedOpacity(
            opacity: scrolled ? 1 : 0,
            duration: const Duration(milliseconds: 150),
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

/// Reassurance under the summary: location is not tracked in the background.
class _LocationNote extends StatelessWidget {
  const _LocationNote();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        ProfileUi.gutter + 4,
        4,
        ProfileUi.gutter,
        0,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(AppIcons.mapPin, size: 16),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Your location is captured only when you submit.',
              style: ProfileUi.caption(context),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Live Clock Hero ──────────────────────────────────────────────────
class _LiveClockHero extends StatefulWidget {
  final bool isCheckedIn;
  final CheckInStage? stage;
  const _LiveClockHero({required this.isCheckedIn, required this.stage});

  @override
  State<_LiveClockHero> createState() => _LiveClockHeroState();
}

class _LiveClockHeroState extends State<_LiveClockHero> {
  late DateTime _currentTime;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _currentTime = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final now = DateTime.now();
      if (now.second != _currentTime.second) {
        setState(() {
          _currentTime = now;
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _getWeekday(int day) {
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return days[day - 1];
  }

  String _getMonth(int month) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return months[month - 1];
  }

  @override
  Widget build(BuildContext context) {
    final now = _currentTime;
    final dateStr =
        '${_getWeekday(now.weekday)}, ${_getMonth(now.month)} ${now.day}, ${now.year}';
    final hour12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final timeStr =
        '${hour12.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')} ${now.hour >= 12 ? 'PM' : 'AM'}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: ProfileUi.gutter),
      child: Column(
        children: [
          Text(
            dateStr,
            style: ProfileUi.small(context, weight: FontWeight.w500),
          ),
          const SizedBox(height: 6),
          // The time changes every second, so it is kept out of the
          // accessibility tree and repainted in isolation.
          ExcludeSemantics(
            child: RepaintBoundary(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  timeStr,
                  maxLines: 1,
                  style: AppTypography.style(
                    fontSize: 44,
                    height: 1.15,
                    letterSpacing: 0,
                    fontWeight: FontWeight.w600,
                    color: context.colors.onSurface,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (widget.stage case final stage?)
            CheckInProgress(stage)
          else
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Text(
                widget.isCheckedIn
                    ? 'You’re checked in for today'
                    : 'Tap below to mark attendance',
                key: ValueKey(widget.isCheckedIn),
                textAlign: TextAlign.center,
                style: ProfileUi.small(
                  context,
                  weight: FontWeight.w500,
                  color: widget.isCheckedIn
                      ? context.attendancePresent
                      : context.colors.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
