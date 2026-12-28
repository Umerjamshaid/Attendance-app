import 'dart:typed_data';

import '../models/attendance_record_model.dart';
import '../models/attendance_report.dart';
import '../models/employees_model.dart';
import '../models/office_admin_event.dart';
import '../models/office_check_in_activity.dart';
import '../models/office_model.dart';
import '../models/office_plan_usage.dart';
import 'network_status.dart';
import 'office_work_service.dart';

class CompanyException implements Exception {
  const CompanyException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// A confirmed loss of session or active company membership.
class CompanyAccessException extends CompanyException {
  const CompanyAccessException(super.message);
}

class FirstOfficeRequired extends CompanyException {
  const FirstOfficeRequired() : super('Set up your first office.');
}

/// Auth refused to send an invitation email because of a sending limit.
class InvitationRateLimitException extends CompanyException {
  const InvitationRateLimitException()
    : super('Email limit reached. Try again later.');
}

enum OfficePlanLimit {
  employees('This office has reached its active employee limit.'),
  admins('This office has reached its active admin limit.'),
  offices('You have reached the office limit for your plan.');

  const OfficePlanLimit(this.message);
  final String message;
}

class OfficePlanLimitException extends CompanyException {
  OfficePlanLimitException(this.limit) : super(limit.message);

  final OfficePlanLimit limit;
}

enum CompanyEmailCode { invitation, recovery }

typedef OfficeGeofence = ({double latitude, double longitude, int radius});

class AttendancePolicy {
  const AttendancePolicy({
    this.mode = 'period',
    this.startHour = 7,
    this.endHour = 13,
    this.timezone = 'Asia/Karachi',
  });
  final String mode;
  final int startHour;
  final int endHour;
  final String timezone;
}

/// Company integrations are injected; the private entrypoint keeps legacy services.
abstract class CompanyBackend {
  bool get supportsOfficeGeofence => false;

  Future<OfficeGeofence?> officeGeofence() async =>
      throw const CompanyException('Check-in area settings are unavailable.');

  Future<void> saveOfficeGeofence(OfficeGeofence? fence) async =>
      throw const CompanyException('Check-in area settings are unavailable.');
  OfficeWorkService? get officeWork => null;
  bool get supportsAdminLog => false;
  Future<List<OfficeAdminEvent>> adminLog() async =>
      throw const CompanyException('The audit log is unavailable.');

  bool get supportsAttendanceReports => false;
  Future<DateTime?> attendanceReportToday() async => null;
  Future<AttendanceReport> attendanceReport(DateTime start, DateTime end, {String? employee}) async =>
      throw const CompanyException('Reports are unavailable for this office.');

  Future<OfficePlanUsage> officePlanUsage(String officeId) async =>
      throw const CompanyException('Office plans are unavailable.');

  NetworkStatus? get connectionStatus => null;
  Uri? get ownerSignupPage => null;
  bool get supportsOffices => false;
  bool get supportsOfficeInviteCodes => false;

  Future<String> createOfficeInviteCode({
    required String email,
    required String name,
    required String employeeCode,
    required String department,
  }) async => throw const CompanyException('Office codes are unavailable.');
  Future<String> redeemOfficeInviteCode(String code) async =>
      throw const CompanyException('Office codes are unavailable.');
  Future<Employee> signInWithOfficeCode(
    String email,
    String password,
    String code,
  ) async => throw const CompanyException('Office codes are unavailable.');

  /// Immutable request scope; legacy integrations retain their original behavior.
  CompanyBackend forOffice(Employee employee) => this;
  CompanyBackend forAccount(Employee employee) => this;
  void validateContext() {}
  Future<void> setEmployeeRole(String userId, String role) async =>
      throw const CompanyException('Office role management is unavailable.');
  Future<List<Office>> offices() async => [];
  Future<List<OfficeInvitation>> officeInvitations() async => [];
  Future<Employee> switchOffice(String officeId) async =>
      throw const CompanyException('Office switching is unavailable.');
  Future<String> createOffice(String name) async =>
      throw const CompanyException('Office creation is unavailable.');
  Future<Employee> createFirstOffice(String name, String displayName) async =>
      throw const CompanyException('First-office setup is unavailable.');
  Future<void> updateOffice(
    Office office, {
    String? name,
    Uint8List? logo,
    bool removeLogo = false,
  }) async => throw const CompanyException('Office management is unavailable.');
  Future<String> acceptOfficeInvitation(String invitationId) async =>
      throw const CompanyException('Office invitations are unavailable.');
  bool get isPreview => false;
  bool get isConfigured => true;
  bool get needsPasswordSetup => false;
  Stream<void> get authChanges => const Stream.empty();
  DateTime get companyNow => DateTime.now();

  /// Restores an active member, or returns `null` when no session exists.
  ///
  /// Throws [CompanyAccessException] for confirmed access loss, not outages.
  Future<Employee?> restoreSession();
  Future<Employee> signIn(String email, String password);
  Future<void> signOut();
  Future<Employee> updateProfile({
    String? name,
    String? headline,
    List<String>? chips,
  });
  Future<void> resetPassword(String email);
  Future<void> verifyEmailCode(
    String email,
    String code,
    CompanyEmailCode type,
  ) async => throw const CompanyException('Email code sign-in is unavailable.');
  Future<void> setPassword(String password);
  Future<void> changeEmail(String email);
  Future<List<Employee>> employees();

  /// UUID to URL, or null for confirmed removal. Omitted UUIDs failed to refresh.
  Future<Map<String, String?>> employeeAvatars(
    List<Employee> employees,
  ) async => {
    for (final employee in employees)
      if (employee.authUserId != null) employee.authUserId!: employee.avatarUrl,
  };
  Future<List<AttendanceRecord>> history({
    String? employeeId,
    bool todayOnly = false,
  });
  Future<List<OfficeCheckInActivity>> checkInActivity() async =>
      throw const CompanyException(
        'Check-in activity is not available in this build.',
      );

  /// A confirmed check-in ID, or null when only an inbox refresh is needed.
  Stream<String?> get checkInActivitySignals => const Stream.empty();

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
  });
  Future<AttendancePolicy> policy();
  Future<void> savePolicy(AttendancePolicy policy);
  Future<Map<String, String?>> profileMedia();

  /// Re-signs a previously authorized profile object; the server rechecks RLS.
  Future<String?> refreshProfileImage(String url) async => url;
  Future<String?> refreshOfficeLogo(String url) async => url;
  Future<void> saveMedia(String kind, Uint8List? bytes);

  /// Returns whether the backend confirmed sending an invitation email.
  Future<bool> invite({
    required String email,
    required String name,
    required String employeeCode,
    required String department,
  });
  Future<void> setEmployeeActive(String employeeId, bool active);
  Future<void> removeOfficeEmployee(String employeeId) async =>
      throw const CompanyException('Employee removal is unavailable.');
  Future<String> reinviteRemovedEmployee(String employeeId) async =>
      throw const CompanyException('Re-invites are unavailable.');
  Future<Map<String, dynamic>> evidence(String recordId);
}
