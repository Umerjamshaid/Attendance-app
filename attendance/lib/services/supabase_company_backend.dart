import 'dart:typed_data';
import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:uuid/uuid.dart';

import '../config/backend_config.dart';
import '../models/attendance_record_model.dart';
import '../models/attendance_report.dart';
import '../models/employees_model.dart';
import '../models/office_admin_event.dart';
import '../models/office_check_in_activity.dart';
import '../models/office_model.dart';
import '../models/office_plan_usage.dart';
import 'company_backend.dart';
import 'network_status.dart';
import 'office_work_service.dart';
import 'profile_media.dart';

const _officePlanErrors = {
  'office_subscription_inactive':
      'Check-ins are paused for this office. Contact your office owner.',
  'office_plan_unavailable':
      'The office plan is temporarily unavailable. Try again later.',
  'first_office_unavailable':
      'First-office setup is unavailable. Check your office access.',
};

void _throwOfficePlanError(Object? code) {
  final limit = switch (code) {
    'office_employee_limit' => OfficePlanLimit.employees,
    'office_admin_limit' => OfficePlanLimit.admins,
    'office_count_limit' => OfficePlanLimit.offices,
    _ => null,
  };
  if (limit != null) throw OfficePlanLimitException(limit);
  final message = _officePlanErrors[code];
  if (message != null) throw CompanyException(message);
}

class _OfficeSession {
  _OfficeSession(this.preferences, this.connection)
    : passwordRecoverySession = preferences?.getString(_recoveryKey);

  static const _recoveryKey = 'attendance.pending_password_recovery';
  final SharedPreferences? preferences;
  final NetworkStatus? connection;
  String? officeId;
  int generation = 0;
  bool switching = false;
  bool recoveryRequired = false;
  String? passwordRecoverySession;
  Session? recoveryWithoutId;

  // This is a UI gate only. Membership and API authorization are unchanged.
  bool needsRecovery(Session? session) {
    if (session == null) return false;
    final id = _sessionId(session);
    return id != null
        ? id == passwordRecoverySession
        : identical(session, recoveryWithoutId);
  }

  Future<void> setRecovery(Session? session) async {
    final id = session == null ? null : _sessionId(session);
    passwordRecoverySession = id;
    recoveryWithoutId = id == null ? session : null;
    final prefs = preferences;
    if (prefs == null) return;
    if (id == null) {
      await prefs.remove(_recoveryKey);
    } else {
      await prefs.setString(_recoveryKey, id);
    }
  }

  static String? _sessionId(Session session) {
    try {
      final id = decodeJwt(session.accessToken).payload.claims['session_id'];
      return id is String ? id : null;
    } on AuthException {
      return null;
    }
  }
}

class SupabaseCompanyBackend extends CompanyBackend {
  SupabaseCompanyBackend(
    this.client, {
    SharedPreferences? preferences,
    NetworkStatus? connection,
    Uri? ownerSignupPage,
  }) : _session = _OfficeSession(preferences, connection),
       _userId = null,
       _officeId = null,
       _generation = null,
       _accountEmployee = null,
       ownerSignupPage = ownerSignupPage ?? BackendConfig.ownerSignupPage;
  SupabaseCompanyBackend._scoped(
    this.client,
    this._session,
    this._userId,
    this._officeId, [
    this._accountEmployee,
  ]) : _generation = _session.generation,
       ownerSignupPage = null;
  final SupabaseClient client;
  final _OfficeSession _session;
  final String? _userId;
  final String? _officeId;
  final int? _generation;
  final Employee? _accountEmployee;
  @override
  final Uri? ownerSignupPage;
  AttendancePolicy _policy = const AttendancePolicy();
  bool _hasPolicy = false;
  Future<AttendancePolicy>? _policyRequest;
  Future<List<OfficeCheckInActivity>>? _activityRequest;
  final _imageRefreshes = <String, Completer<String?>>{};
  final _queuedImagePaths = <String>{};
  Timer? _imageRefreshTimer;

  @override
  NetworkStatus? get connectionStatus => _session.connection;
  @override
  bool get supportsOffices => true;
  @override
  bool get supportsOfficeGeofence => _officeId != null;

  @override
  Future<OfficeGeofence?> officeGeofence() => _guard(() async {
    final row = await _rpc('office_geofence', params: {'p_office': _office});
    if (row == null) return null;
    return (
      latitude: (row['latitude'] as num).toDouble(),
      longitude: (row['longitude'] as num).toDouble(),
      radius: row['radius_meters'] as int,
    );
  });

  @override
  Future<void> saveOfficeGeofence(OfficeGeofence? fence) => _guard(() async {
    await _rpc('office_geofence', params: {
      'p_office': _office,
      'p_write': true,
      'p_lat': fence?.latitude,
      'p_lng': fence?.longitude,
      'p_radius': fence?.radius,
    });
  });
  @override
  late final OfficeWorkService? officeWork = _officeId == null || _userId == null
      ? null
      : OfficeWorkService(client, _officeId, _userId, () {
          validateContext();
          _requireConnection();
        });
  @override
  bool get supportsAttendanceReports => true;
  @override
  Future<DateTime?> attendanceReportToday() => _guard(() async {
    try {
      final row = await client
          .from('office_attendance_report_access')
          .select('office_today')
          .eq('organization_id', _office)
          .maybeSingle()
          .timeout(const Duration(seconds: 20));
      return row == null ? null : DateTime.parse(row['office_today'] as String);
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST205' || e.code == '42P01') return null;
      rethrow;
    }
  });

  @override
  Future<AttendanceReport> attendanceReport(
    DateTime start, DateTime end, {String? employee}
  ) => _guard(() async {
    try {
      final json = await _rpc('office_attendance_report', params: {
        'p_office': _office,
        'p_start': reportDay(start),
        'p_end': reportDay(end),
        'p_employee': employee,
      });
      return AttendanceReport.fromJson(json as Map<String, dynamic>);
    } on PostgrestException catch (e) {
      if (e.code == '42501') {
        throw const CompanyException('Reports are unavailable for this office.');
      }
      rethrow;
    }
  });

  @override
  bool get supportsOfficeInviteCodes => true;
  @override
  CompanyBackend forAccount(Employee employee) =>
      SupabaseCompanyBackend._scoped(
        client,
        _session,
        employee.authUserId,
        null,
        employee,
      );
  @override
  CompanyBackend forOffice(Employee employee) {
    if (_session.officeId != employee.organizationId) {
      _session.officeId = employee.organizationId;
      _session.generation++;
    }
    return SupabaseCompanyBackend._scoped(
      client,
      _session,
      employee.authUserId,
      employee.organizationId,
    );
  }

  @override
  void validateContext() {
    if (_userId != null && client.auth.currentUser?.id != _userId) {
      throw const CompanyAccessException(
        'Your account changed. Sign in again.',
      );
    }
    if (_officeId != null &&
        (_session.switching ||
            _session.recoveryRequired ||
            _generation != _session.generation ||
            _session.officeId != _officeId)) {
      throw const CompanyException('The office changed. Please try again.');
    }
  }

  String get _office {
    validateContext();
    if (_officeId == null) {
      throw const CompanyException('Select an office first.');
    }
    return _officeId;
  }

  String get _user {
    validateContext();
    final id = _userId ?? client.auth.currentUser?.id;
    if (id == null) throw const CompanyAccessException('Sign in again.');
    return id;
  }

  @override
  DateTime get companyNow =>
      tz.TZDateTime.now(tz.getLocation(_policy.timezone));
  @override
  bool get needsPasswordSetup =>
      _session.needsRecovery(client.auth.currentSession) ||
      (client.auth.currentUser != null &&
          client.auth.currentUser!.userMetadata?['password_set'] != true);
  @override
  Stream<void> get authChanges => client.auth.onAuthStateChange.asyncMap((
    event,
  ) async {
    final recovered = event.session;
    final current = client.auth.currentSession;
    if (event.event == AuthChangeEvent.passwordRecovery &&
        recovered != null && current != null &&
        (identical(recovered, current) ||
          (_OfficeSession._sessionId(recovered) != null &&
           _OfficeSession._sessionId(recovered) == _OfficeSession._sessionId(current)))) {
      await _session.setRecovery(current);
    }
    if (event.event == AuthChangeEvent.signedOut &&
        client.auth.currentSession == null) {
      await _session.setRecovery(null);
    }
  });

  Future<dynamic> _rpc(
    String name, {
    Map<String, dynamic>? params,
    Duration timeout = const Duration(seconds: 20),
  }) => client.rpc(name, params: params).timeout(timeout);

  void _requireConnection() {
    if (connectionStatus?.offline == true) {
      throw const CompanyException(NetworkStatus.offlineMessage);
    }
  }

  Future<T> _guard<T>(
    Future<T> Function() action, {
    bool requiresNetwork = true,
  }) async {
    try {
      if (requiresNetwork) _requireConnection();
      validateContext();
      final result = await action();
      validateContext();
      return result;
    } on CompanyException {
      rethrow;
    } on AuthException catch (error) {
      if (error is AuthRetryableFetchException) {
        unawaited(connectionStatus?.refresh());
      }
      if ([
        'session_not_found',
        'session_expired',
        'bad_jwt',
        'user_not_found',
        'user_banned',
        'refresh_token_not_found',
      ].contains(error.code)) {
        throw const CompanyAccessException(
          'Your session is no longer available. Sign in again.',
        );
      }
      if (error.code == 'invalid_credentials') {
        throw const CompanyException('Email or password is incorrect.');
      }
      if (error.code == 'over_email_send_rate_limit' ||
          error.code == 'over_request_rate_limit') {
        throw const CompanyException('Too many requests. Wait before requesting another email.');
      }
      if (error.code == 'same_password') {
        throw const CompanyException('Choose a password different from your current one.');
      }
      if (error.code == 'weak_password') {
        throw const CompanyException('Choose a stronger password you have not used elsewhere.');
      }
      throw const CompanyException(
        'Account request failed. Check your details and try again.',
      );
    } on PostgrestException catch (error) {
      if (['PGRST301', 'PGRST302', 'PGRST303'].contains(error.code)) {
        throw const CompanyAccessException(
          'Your session is no longer available. Sign in again.',
        );
      }
      if (error.code == 'P0001') {
        _throwOfficePlanError(error.message);
        throw CompanyException(switch (error.message) {
          'office_report_date_range' => 'Choose up to 31 days ending no later than today.',
          'office_report_employee_unavailable' => 'This employee is not in this office.',
          'office_report_too_many_rows' => 'More than 1,000 check-ins. Choose a shorter date range or one employee.',
          'inactive' =>
            'Your access to this office is inactive. Refresh your offices.',
          'forbidden' => 'You do not have permission for this office.',
          'office_required' => 'Update the app and select an office.',
          'duplicate_employee' =>
            'That employee number is already in use in this office.',
          'employee_not_removed' =>
            'Only removed employees can be reinvited. Refresh the roster.',
          'office_code_account_required' => 'Use email for this employee. They need a verified Attendance account to use an office code.',
          'invalid_office_code' =>
            'This office code is invalid, expired, or not for your account.',
          'last_admin' => 'The last active administrator must keep their role.',
          'owner_cannot_demote' =>
            'The office owner must remain an administrator.',
          _ => 'The office request could not be completed. Please try again.',
        });
      }
      throw const CompanyException(
        'Could not connect to your company. Please try again.',
      );
    } on FunctionException catch (error) {
      final details = error.details;
      // Only server-owned public error messages are shown, never raw responses.
      final code = details is Map ? details['code'] : null;
      if (error.status == 429 && code == 'invitation_rate_limited') {
        throw const InvitationRateLimitException();
      }
      _throwOfficePlanError(code);
      throw CompanyException(switch (code) {
        'window_closed' => 'The attendance window is closed.',
        'outside_office_area' =>
          'You are outside the check-in area. Move closer to your office and try again.',
        'office_location_uncertain' =>
          'GPS is not accurate enough to confirm your location. Move somewhere with a clearer signal and try again.',
        'inactive' => 'Your company access is inactive. Contact an admin.',
        'forbidden' => 'You do not have permission for this action.',
        'duplicate_employee' =>
          'That employee number or invitation already exists.',
        'invitation_delivery_failed' => 'The invitation email could not be sent. Ask the project owner to check email delivery.',
        'last_admin' => 'The last active administrator cannot be deactivated.',
        'processing' => 'This upload is still processing. Try again shortly.',
        'evidence_expired' =>
          'This evidence has expired under the retention policy.',
        'invalid_image' => 'Choose a JPEG or PNG image smaller than 2 MB.',
        _ => 'The request could not be completed. Please try again.',
      });
    } on SocketException {
      unawaited(connectionStatus?.refresh());
      throw const CompanyException(NetworkStatus.offlineMessage);
    } catch (_, stack) {
      Error.throwWithStackTrace(
        const CompanyException(
          'Could not connect to your company. Please try again.',
        ),
        stack,
      );
    }
  }

  Future<Employee> _current() async {
    final generation = _session.generation;
    final row = _officeId == null
        ? await _rpc('resolve_office_context')
        : await _rpc('current_employee', params: {'p_organization': _office});
    if (row == null) {
      if (ownerSignupPage != null &&
          await _rpc('first_office_available') == true) {
        throw const FirstOfficeRequired();
      }
      throw const CompanyAccessException(
        'Your company access is inactive. Contact an admin.',
      );
    }
    final employee = Employee.fromMap(Map<String, dynamic>.from(row as Map));
    if (employee.authUserId != client.auth.currentUser?.id ||
        employee.organizationId == null) {
      throw const CompanyAccessException(
        'Your office context could not be verified. Sign in again.',
      );
    }
    if (_officeId == null) {
      if (generation != _session.generation || _session.switching) {
        throw const CompanyException(
          'The office changed. Refresh your session.',
        );
      }
      // Only adopting/switching an office changes the active scope. A stale
      // refresh must not roll it back before Auth's generation check.
      _session.recoveryRequired = false;
    }
    return employee;
  }

  @override
  Future<Employee?> restoreSession() => _guard(() async {
    if (client.auth.currentSession == null) return null;
    final employee = await _current();
    return employee;
  });
  @override
  Future<Employee> signIn(String email, String password) => _guard(() async {
    // Start authentication immediately; avoid flashing the busy state on fast connections.
    await Future.wait<void>([
      client.auth.signInWithPassword(email: email, password: password).then<void>((_) {}),
      Future<void>.delayed(const Duration(milliseconds: 350)),
    ]);
    try {
      final employee = await _current();
      return employee;
    } on FirstOfficeRequired {
      rethrow; // Keep the verified session for onboarding.
    } catch (_) {
      await client.auth.signOut();
      rethrow;
    }
  });
  @override
  Future<Employee> signInWithOfficeCode(
    String email,
    String password,
    String code,
  ) => _guard(() async {
    await client.auth.signInWithPassword(email: email, password: password);
    try {
      if (needsPasswordSetup) {
        throw const CompanyException(
          'Finish setting up your account before joining with an office code.',
        );
      }
      final office = await redeemOfficeInviteCode(code);
      return await switchOffice(office);
    } catch (_) {
      await client.auth.signOut();
      rethrow;
    }
  });
  @override
  Future<void> signOut() => _guard(() async {
    _session.generation++;
    _session.officeId = null;
    try {
      await client.auth.signOut();
    } on Exception {
      // GoTrue removes the local session before attempting remote revocation.
      if (connectionStatus?.offline != true ||
          client.auth.currentSession != null) {
        rethrow;
      }
    }
    await _session.setRecovery(null);
  }, requiresNetwork: false);
  @override
  Future<Employee> updateProfile({
    String? name,
    String? headline,
    List<String>? chips,
  }) => _guard(() async {
    final values = <String, dynamic>{
      if (name != null) 'name': name.trim(),
      if (headline != null) 'headline': headline.trim(),
      'chips': ?chips,
    };
    if (values.isNotEmpty) {
      await client
          .from('profiles')
          .update(values)
          .eq('user_id', _user)
          .select()
          .single();
    }
    if (_accountEmployee != null) {
      final row = await client
          .from('profiles')
          .select('name,headline,chips')
          .eq('user_id', _user)
          .single();
      return _accountEmployee.copyWith(
        name: row['name'] as String,
        headline: row['headline'] as String,
        chips: (row['chips'] as List).cast<String>(),
      );
    }
    return _current();
  });
  @override
  Future<void> resetPassword(String email) => _guard(
    () => client.auth
        .resetPasswordForEmail(email, redirectTo: BackendConfig.authRedirect)
        .timeout(
          const Duration(seconds: 20),
          onTimeout: () => throw const CompanyException(
            'Email delivery could not be confirmed. Check your inbox before trying again.',
          ),
        ),
  );
  @override
  Future<void> verifyEmailCode(
    String email,
    String code,
    CompanyEmailCode type,
  ) => _guard(() async {
    try {
      final result = await client.auth
          .verifyOTP(
            email: email,
            token: code,
            type: type == CompanyEmailCode.invitation
                ? OtpType.invite
                : OtpType.recovery,
          )
          .timeout(const Duration(seconds: 20));
      if (result.session == null) {
        throw const CompanyException(
          'No session was created. Request a new email.',
        );
      }
    } on AuthException catch (error) {
      if (error.code == 'otp_expired' || error.code == 'otp_disabled') {
        throw const CompanyException(
          'This code is invalid or no longer usable. Request a fresh email or use its link.',
        );
      }
      rethrow;
    }
  });
  @override
  Future<void> setPassword(String password) => _guard(() async {
    final session = client.auth.currentSession;
    if (session == null) throw const CompanyAccessException('Sign in again.');
    final updated = await client.auth
        .updateUser(
          UserAttributes(password: password, data: {'password_set': true}),
        )
        .timeout(
          const Duration(seconds: 30),
          onTimeout: () => throw const CompanyException(
            'The password update could not be confirmed. Check your connection. '
            'Try signing in with the new password before requesting another reset.',
          ),
        );
    validateContext();
    final current = client.auth.currentSession;
    if (current == null ||
        updated.user?.id != session.user.id ||
        current.user.id != session.user.id ||
        _OfficeSession._sessionId(current) !=
            _OfficeSession._sessionId(session)) {
      throw const CompanyAccessException(
        'Your account changed. Sign in again.',
      );
    }
    await _session.setRecovery(null);
  });
  @override
  Future<void> changeEmail(String email) => _guard(() async {
    await client.auth.updateUser(
      UserAttributes(email: email),
      emailRedirectTo: BackendConfig.authRedirect,
    );
  });
  @override
  Future<List<Employee>> employees() => _guard(() async {
    final rows = await _rpc(
      'company_employees',
      params: {'p_organization': _office},
    ) as List;
    return rows
        .map((row) => Employee.fromMap(Map<String, dynamic>.from(row as Map)))
        .toList();
  });

  @override
  Future<Map<String, String?>> employeeAvatars(List<Employee> employees) =>
      _guard(() async {
        final office = _office;
        if (employees.any(
          (employee) =>
              employee.organizationId != office || employee.authUserId == null,
        )) {
          throw const CompanyException('The employee is not in this office.');
        }
        final avatars = <String, String?>{};
        final ids = employees
            .map((employee) => employee.authUserId!)
            .toSet()
            .toList();
        for (var offset = 0; offset < ids.length; offset += 100) {
          final batch = ids.skip(offset).take(100).toList();
          final rows = await client
              .from('profiles')
              .select('user_id,avatar_path')
              .inFilter('user_id', batch);
          validateContext();
          final owners = <String, String>{};
          for (final row in rows) {
            final id = row['user_id'] as String;
            final path = row['avatar_path'] as String?;
            if (batch.contains(id) && path == null) avatars[id] = null;
            if (batch.contains(id) &&
                path != null &&
                path.startsWith('$id/avatar-')) {
              owners[path] = id;
            }
          }
          if (owners.isEmpty) continue;
          final signed = await client.storage
              .from('profile-media')
              .createSignedUrlsResult(owners.keys.toList(), 60);
          validateContext();
          for (final result in signed) {
            if (result is SignedUrlSuccess && owners.containsKey(result.path)) {
              avatars[owners[result.path]!] = result.signedUrl;
            }
          }
        }
        return avatars;
      });

  AttendanceRecord _record(Map<String, dynamic> row) => AttendanceRecord(
    id: row['id'] as String,
    userId: row['employee_code'] as String,
    isPresent: true,
    timestamp: tz.TZDateTime.from(
      DateTime.parse(row['received_at'] as String),
      tz.getLocation(_policy.timezone),
    ),
    device: row['device_model'] as String? ?? 'Unknown device',
  );
  @override
  Future<List<AttendanceRecord>> history({
    String? employeeId,
    bool todayOnly = false,
  }) => _guard(() async {
    if (!_hasPolicy) await policy();
    var query = client
        .from('check_ins')
        .select()
        .eq('organization_id', _office);
    if (employeeId != null) query = query.eq('employee_code', employeeId);
    if (todayOnly) {
      final now = companyNow;
      final day =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      query = query.eq('company_day', day);
    }
    final records = <AttendanceRecord>[];
    for (var offset = 0; ; offset += 1000) {
      final rows = await query
          .order('received_at', ascending: false)
          .order('id')
          .range(offset, offset + 999);
      validateContext();
      records.addAll(rows.map(_record));
      if (rows.length < 1000) return records;
    }
  });

  @override
  bool get supportsAdminLog => _officeId != null;

  @override
  Future<List<OfficeAdminEvent>> adminLog() => _guard(() async {
    final List rows;
    try {
      rows = await _rpc(
        'office_admin_log',
        params: {'p_organization': _office},
      ) as List;
    } on PostgrestException catch (error) {
      if (error.code == '42501') {
        throw const CompanyAccessException(
          'Only active admins can view this office’s audit log.',
        );
      }
      if (error.code == 'PGRST202') {
        throw const CompanyException(
          'The audit log is not set up on this server yet.',
        );
      }
      rethrow;
    }
    return [
      for (final row in rows.cast<Map<String, dynamic>>())
        OfficeAdminEvent(
          action: row['action'] as String,
          actorCode: row['actor_code'] as String?,
          targetCode: row['target_code'] as String?,
          occurredAt: tz.TZDateTime.from(
            DateTime.parse(row['occurred_at'] as String),
            tz.getLocation(row['office_timezone'] as String),
          ),
        ),
    ];
  });

  @override
  Future<List<OfficeCheckInActivity>> checkInActivity() => _guard(
    () => _activityRequest ??= _readCheckInActivity().whenComplete(
      () => _activityRequest = null,
    ),
  );

  @override
  Stream<String?> get checkInActivitySignals => Stream.multi((events) {
    final office = _officeId;
    final viewer = _userId;
    if (office == null || viewer == null) {
      events.close();
      return;
    }
    void emit(String? id) {
      try {
        validateContext();
        events.add(id);
      } on CompanyException {
        // An old office's socket can finish leaving after the UI has switched.
      }
    }

    final channel = client
        .channel(
          'office-check-ins:$office:$viewer',
          opts: const RealtimeChannelConfig(private: true),
        )
        .onBroadcast(
          event: 'check_in_saved',
          callback: (message) {
            final payload = message['payload'];
            final id = payload is Map ? payload['check_in_id'] : null;
            emit(id is String ? id : null);
          },
        )
        .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.subscribed) emit(null);
        });
    events.onCancel = () async {
      try {
        await client.removeChannel(channel);
      } on Exception {
        // The socket may already be closed during sign-out.
      }
    };
  });

  Future<List<OfficeCheckInActivity>> _readCheckInActivity() async {
    final List rows;
    try {
      rows = await _rpc(
        'office_check_in_activity',
        params: {'p_organization': _office},
        timeout: const Duration(seconds: 15),
      ) as List;
    } on TimeoutException {
      throw const CompanyException(
        'The check-in feed took too long to load. Try again.',
      );
    } on PostgrestException catch (error) {
      if (error.code == '42501') {
        throw const CompanyAccessException(
          'Check-in activity is only available to active office admins.',
        );
      }
      if (error.code == 'PGRST202') {
        throw const CompanyException(
          'Check-in activity is not set up on this server yet.',
        );
      }
      rethrow;
    }
    return [
      for (final row in rows.cast<Map<String, dynamic>>())
        OfficeCheckInActivity(
          id: row['id'] as String,
          employeeName: row['employee_name'] as String,
          receivedAt: tz.TZDateTime.from(
            DateTime.parse(row['received_at'] as String),
            tz.getLocation(row['office_timezone'] as String),
          ),
        ),
    ];
  }

  Future<Map<String, dynamic>> _invoke(
    String function,
    Map<String, dynamic> body,
  ) async {
    validateContext();
    final response = await client.functions
        .invoke(function, body: {'organization_id': _office, ...body})
        .timeout(const Duration(seconds: 30));
    validateContext();
    return Map<String, dynamic>.from(response.data as Map);
  }

  @override
  Future<AttendanceRecord> submit({
    required String requestId,
    required String base64Image,
    required double latitude,
    required double longitude,
    required double accuracy,
    required DateTime capturedAt,
    required String installationId,
    required String deviceModel,
    required String platform,
  }) => _guard(() async {
    if (!_hasPolicy) await policy();
    final payload = <String, dynamic>{
      'request_id': requestId,
      'image': base64Image,
      'latitude': latitude,
      'longitude': longitude,
      'accuracy': accuracy,
      'captured_at': capturedAt.toUtc().toIso8601String(),
      'installation_id': installationId,
      'device_model': deviceModel,
      'platform': platform,
    };
    Map<String, dynamic> row;
    try {
      row = await _invoke('submit-attendance', payload);
    } catch (error) {
      final retryable =
          error is SocketException ||
          error is TimeoutException ||
          (error is FunctionException && error.status >= 500);
      if (!retryable) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 700));
      validateContext();
      row = await _invoke('submit-attendance', payload);
    }
    return _record(Map<String, dynamic>.from(row['record'] as Map));
  });
  @override
  Future<AttendancePolicy> policy() => _policyRequest ??= _guard(() async {
    final row = await client
        .from('organizations')
        .select()
        .eq('id', _office)
        .single();
    _hasPolicy = true;
    return _policy = AttendancePolicy(
      mode: row['window_mode'] as String,
      startHour: row['start_hour'] as int,
      endHour: row['end_hour'] as int,
      timezone: row['timezone'] as String,
    );
  }).whenComplete(() => _policyRequest = null);
  @override
  Future<void> savePolicy(AttendancePolicy policy) => _guard(() async {
    await _rpc(
      'save_attendance_policy',
      params: {
        'p_organization': _office,
        'p_mode': policy.mode,
        'p_start': policy.startHour,
        'p_end': policy.endHour,
      },
    );
    await this.policy();
  });
  @override
  Future<Map<String, String?>> profileMedia() => _guard(() async {
    final row = await client
        .from('profiles')
        .select('avatar_path,banner_path')
        .eq('user_id', _user)
        .single();
    final paths = [
      for (final kind in ['avatar', 'banner'])
        if (row['${kind}_path'] case final String path) path,
    ];
    if (paths.isEmpty) return {'avatar': null, 'banner': null};
    final signed = await client.storage
        .from('profile-media')
        .createSignedUrlsResult(paths, 900);
    final urls = {
      for (final item in signed)
        if (item is SignedUrlSuccess) item.path: item.signedUrl,
    };
    return {
      for (final kind in ['avatar', 'banner'])
        if (row['${kind}_path'] == null ||
            urls.containsKey(row['${kind}_path']))
          kind: urls[row['${kind}_path']],
    };
  });

  @override
  Future<String?> refreshProfileImage(String url) => _guard(() async {
    final uri = Uri.tryParse(url);
    final base = Uri.parse(client.storage.url);
    const prefix = '/storage/v1/object/sign/profile-media/';
    if (uri == null ||
        uri.origin != base.origin ||
        !uri.path.startsWith(prefix)) {
      throw const CompanyException('This profile image is not available.');
    }
    final path = uri.path.substring(prefix.length);
    final parts = path.split('/');
    if (parts.length != 2 ||
        parts.any((part) => part.isEmpty || part == '..') ||
        (!parts[1].startsWith('avatar-') && !parts[1].startsWith('banner-')) ||
        (parts[0] != _user &&
            (_officeId == null || !parts[1].startsWith('avatar-')))) {
      throw const CompanyException('This profile image is not available.');
    }
    // All uncached visible avatars expiring together share a signing batch.
    final pending = _imageRefreshes[path];
    if (pending != null) return pending.future;
    final request = Completer<String?>();
    _imageRefreshes[path] = request;
    _queuedImagePaths.add(path);
    _imageRefreshTimer ??= Timer(
      const Duration(milliseconds: 10),
      _flushImageRefreshes,
    );
    return request.future;
  });

  Future<void> _flushImageRefreshes() async {
    _imageRefreshTimer = null;
    final requests = {
      for (final path in _queuedImagePaths) path: _imageRefreshes[path]!,
    };
    _queuedImagePaths.clear();
    try {
      validateContext();
      final paths = requests.keys.toList();
      for (var offset = 0; offset < paths.length; offset += 100) {
        final batch = paths.skip(offset).take(100).toList();
        final results = await client.storage
            .from('profile-media')
            .createSignedUrlsResult(batch, 900)
            .timeout(const Duration(seconds: 20));
        validateContext();
        final urls = {
          for (final result in results)
            if (result is SignedUrlSuccess) result.path: result.signedUrl,
        };
        for (final path in batch) {
          final url = urls[path];
          if (url == null) {
            requests[path]!.completeError(
              const CompanyException(
                'This profile image is no longer available.',
              ),
            );
          } else {
            requests[path]!.complete(url);
          }
        }
      }
    } catch (error, stack) {
      for (final request in requests.values) {
        if (!request.isCompleted) request.completeError(error, stack);
      }
    } finally {
      for (final entry in requests.entries) {
        if (identical(_imageRefreshes[entry.key], entry.value)) {
          _imageRefreshes.remove(entry.key);
        }
      }
    }
  }

  @override
  Future<String?> refreshOfficeLogo(String url) => _guard(() async {
    final uri = Uri.tryParse(url);
    const prefix = '/storage/v1/object/sign/office-logos/';
    if (uri == null ||
        uri.origin != Uri.parse(client.storage.url).origin ||
        !uri.path.startsWith(prefix)) {
      throw const CompanyException('This office logo is not available.');
    }
    final path = uri.path.substring(prefix.length);
    final parts = path.split('/');
    final filename = parts.last.split('.');
    final uploadedLogo =
        filename.length == 2 &&
        ['jpg', 'png'].contains(filename[1]) &&
        Uuid.isValidUUID(fromString: filename[0]);
    if (parts.length != 2 ||
        parts.any((part) => part.isEmpty || part == '..') ||
        (!parts[1].startsWith('logo-') && !uploadedLogo)) {
      throw const CompanyException('This office logo is not available.');
    }
    // Storage independently checks active membership in this logo's office.
    final renewed = await client.storage
        .from('office-logos')
        .createSignedUrl(path, 900)
        .timeout(const Duration(seconds: 20));
    validateContext();
    return renewed;
  });

  @override
  Future<void> saveMedia(String kind, Uint8List? bytes) => _guard(() async {
    if (!['avatar', 'banner'].contains(kind)) {
      throw const CompanyException('Invalid profile image.');
    }
    final userId = _user;
    String? path;
    if (bytes != null) {
      final format = ProfileImageFormat.fromBytes(
        bytes,
        banner: kind == 'banner',
      );
      path = '$userId/$kind-${const Uuid().v4()}.${format.extension}';
      await client.storage
          .from('profile-media')
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: format.contentType),
          );
    }
    try {
      validateContext();
      final previous = await client
          .from('profiles')
          .select('${kind}_path')
          .eq('user_id', userId)
          .single();
      validateContext();
      await client
          .from('profiles')
          .update({'${kind}_path': path})
          .eq('user_id', userId)
          .select()
          .single();
      final old = previous['${kind}_path'] as String?;
      if (old != null) {
        try {
          await client.storage.from('profile-media').remove([old]);
        } catch (_) {
          /* Retention cleanup retries orphaned media. */
        }
      }
    } catch (_) {
      if (path != null) {
        try {
          await client.storage.from('profile-media').remove([path]);
        } catch (_) {}
      }
      rethrow;
    }
  });
  @override
  Future<bool> invite({
    required String email,
    required String name,
    required String employeeCode,
    required String department,
  }) => _guard(() async {
    final result = await _invoke('manage-employees', {
      'action': 'invite',
      'email': email,
      'name': name,
      'employee_code': employeeCode,
      'department': department,
    });
    return result['email_sent'] == true;
  });
  @override
  Future<String> createOfficeInviteCode({
    required String email,
    required String name,
    required String employeeCode,
    required String department,
  }) => _guard(
    () async => await _rpc(
      'create_office_invite_code',
      params: {
        'p_organization': _office,
        'p_email': email,
        'p_name': name,
        'p_employee_code': employeeCode,
        'p_department': department,
      },
    ) as String,
  );
  @override
  Future<String> redeemOfficeInviteCode(String code) => _guard(
    () async =>
        await _rpc('redeem_office_invite_code', params: {'p_code': code})
            as String,
  );
  @override
  Future<void> setEmployeeActive(String employeeId, bool active) =>
      _guard(() async {
        await _invoke('manage-employees', {
          'action': 'set_active',
          'employee_code': employeeId,
          'active': active,
        });
      });
  @override
  Future<void> removeOfficeEmployee(String employeeId) => _guard(() async {
    await _rpc(
      'remove_office_employee',
      params: {'p_organization': _office, 'p_employee_code': employeeId},
    );
  });

  @override
  Future<String> reinviteRemovedEmployee(String employeeId) => _guard(
    () async => await _rpc(
      'reinvite_removed_employee',
      params: {'p_organization': _office, 'p_employee_code': employeeId},
    ) as String,
  );
  @override
  Future<Map<String, dynamic>> evidence(String recordId) =>
      _guard(() => _invoke('attendance-evidence', {'record_id': recordId}));
  @override
  Future<void> setEmployeeRole(String userId, String role) => _guard(() async {
    await _rpc(
      'set_office_role',
      params: {'p_organization': _office, 'p_user': userId, 'p_role': role},
    );
  });

  @override
  Future<OfficePlanUsage> officePlanUsage(String officeId) => _guard(() async {
    if (_accountEmployee == null) {
      throw const CompanyException('Open the office plan from Manage Offices.');
    }
    final rows = await Future.wait([
      client
          .from('organization_subscriptions')
          .select(
            'status, plans!inner(name,max_employees,max_admins,'
            'max_offices_per_owner,evidence_retention_days)',
          )
          .eq('organization_id', officeId)
          .single(),
      client
          .from('organization_usage')
          .select('active_employees,active_admins,storage_bytes')
          .eq('organization_id', officeId)
          .single(),
    ], eagerError: true).timeout(const Duration(seconds: 20));
    final subscription = rows[0];
    final plan = subscription['plans'] as Map<String, dynamic>;
    final usage = rows[1];
    return OfficePlanUsage(
      planName: plan['name'] as String,
      status: subscription['status'] as String,
      activeEmployees: usage['active_employees'] as int,
      activeAdmins: usage['active_admins'] as int,
      storageBytes: usage['storage_bytes'] as int,
      maxEmployees: plan['max_employees'] as int?,
      maxAdmins: plan['max_admins'] as int?,
      maxOfficesPerOwner: plan['max_offices_per_owner'] as int?,
      evidenceRetentionDays: plan['evidence_retention_days'] as int,
    );
  });

  @override
  Future<List<Office>> offices() => _guard(() async {
    final rows = await _rpc('my_offices') as List;
    final paths = rows
        .map((row) => (row as Map)['logo_path'])
        .whereType<String>()
        .toSet()
        .toList();
    final urls = <String, String>{};
    for (var offset = 0; offset < paths.length; offset += 100) {
      try {
        final signed = await client.storage
            .from('office-logos')
            .createSignedUrlsResult(paths.skip(offset).take(100).toList(), 900)
            .timeout(const Duration(seconds: 20));
        validateContext();
        for (final result in signed) {
          if (result is SignedUrlSuccess) urls[result.path] = result.signedUrl;
        }
      } catch (_) {
        validateContext();
        // Keep offices usable if their optional logo batch cannot be signed.
      }
    }
    return [
      for (final value in rows)
        Office.fromMap(
          Map<String, dynamic>.from(value as Map),
          logoUrl: urls[value['logo_path']],
        ),
    ];
  });
  @override
  Future<List<OfficeInvitation>> officeInvitations() => _guard(() async {
    final rows = await _rpc('my_office_invitations') as List;
    return rows
        .map(
          (row) =>
              OfficeInvitation.fromMap(Map<String, dynamic>.from(row as Map)),
        )
        .toList();
  });
  @override
  Future<Employee> switchOffice(String officeId) async {
    _requireConnection();
    final userId = _user;
    _session.switching = true;
    _session.generation++;
    try {
      return await _guard(() async {
        final row = await _rpc(
          'switch_office',
          params: {'p_organization': officeId},
        );
        if (client.auth.currentUser?.id != userId) {
          throw const CompanyAccessException('Your account changed.');
        }
        final employee = Employee.fromMap(
          Map<String, dynamic>.from(row as Map),
        );
        if (employee.authUserId != userId ||
            employee.organizationId != officeId) {
          throw const CompanyAccessException(
            'Your office context could not be verified.',
          );
        }
        _session.officeId = employee.organizationId;
        _session.recoveryRequired = false;
        return employee;
      });
    } catch (_) {
      _session.recoveryRequired = true;
      rethrow;
    } finally {
      _session.switching = false;
    }
  }

  @override
  Future<String> createOffice(String name) => _guard(
    () async =>
        await _rpc('create_office', params: {'p_name': name.trim()}) as String,
  );

  @override
  Future<Employee> createFirstOffice(String name, String displayName) =>
      _guard(() async {
        final user = _user;
        final result = await _rpc('create_first_office', params: {
          'p_name': name.trim(),
          'p_display_name': displayName.trim(),
        }) as Map<String, dynamic>;
        if (result['code'] == 'first_office_rate_limited') {
          throw const CompanyException('Wait a minute before trying again.');
        }
        if (result['code'] == 'invalid_input') {
          throw const CompanyException('Enter an office name and your name.');
        }
        final member = Employee.fromMap(result);
        if (client.auth.currentUser?.id != user ||
            member.authUserId != user ||
            member.organizationId == null) {
          throw const CompanyAccessException('Sign in again.');
        }
        return member;
      });

  @override
  Future<void> updateOffice(
    Office office, {
    String? name,
    Uint8List? logo,
    bool removeLogo = false,
  }) => _guard(() async {
    final userId = _user;
    String? path;
    if (logo != null) {
      if (logo.length > 2 * 1024 * 1024) {
        throw const CompanyException(
          'Choose an office logo no larger than 2 MB.',
        );
      }
      final format = ProfileImageFormat.fromBytes(logo);
      if (!['image/jpeg', 'image/png'].contains(format.contentType)) {
        throw const CompanyException('Choose a JPEG or PNG office logo.');
      }
      path = '${office.id}/${const Uuid().v4()}.${format.extension}';
      await client.storage
          .from('office-logos')
          .uploadBinary(
            path,
            logo,
            fileOptions: FileOptions(contentType: format.contentType),
          );
    }
    if (client.auth.currentUser?.id != userId) {
      throw const CompanyAccessException('Your account changed.');
    }
    await _rpc(
      'update_office_fields',
      params: {
        'p_organization': office.id,
        if (name != null) 'p_name': name.trim(),
        if (logo != null || removeLogo) ...{
          'p_change_logo': true,
          'p_logo': path,
        },
      },
    );
    // Old/failed uploads are removed by retention, never through an ambiguous rollback.
  });
  @override
  Future<String> acceptOfficeInvitation(String invitationId) => _guard(
    () async => await _rpc(
      'accept_office_invitation',
      params: {'p_invitation': invitationId},
    ) as String,
  );
}
