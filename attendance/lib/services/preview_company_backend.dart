import 'dart:typed_data';

import '../models/attendance_record_model.dart';
import '../models/employees_model.dart';
import '../models/office_admin_event.dart';
import '../models/office_check_in_activity.dart';
import '../models/office_model.dart';
import 'company_backend.dart';

/// No network client, persistent writes, camera, or location access in previews.
class _PreviewOffices {
  _PreviewOffices(this.waiting);
  bool waiting;
  String active = 'preview-studio';
  Office? created;
  String? displayName;
}

class PreviewCompanyBackend extends CompanyBackend {
  PreviewCompanyBackend({
    this.available = true,
    bool firstOfficePreview = const bool.fromEnvironment(
      'ATTENDANCE_PREVIEW_FIRST_OFFICE',
    ),
  }) : _offices = _PreviewOffices(available && firstOfficePreview);
  PreviewCompanyBackend._scoped(this.available, this._offices, this._officeId);
  static const _role = bool.fromEnvironment('ATTENDANCE_PREVIEW_ADMIN')
      ? 'admin'
      : 'employee';
  final bool available;
  final _PreviewOffices _offices;
  String? _officeId;
  @override
  bool get supportsOffices => available;
  @override
  CompanyBackend forOffice(Employee employee) => PreviewCompanyBackend._scoped(
    available,
    _offices,
    employee.organizationId,
  );
  @override
  Future<List<Office>> offices() async => available
      ? [
          const Office(id: 'preview-studio', name: 'Design Studio', role: _role),
          const Office(id: 'preview-hub', name: 'City Hub', role: _role),
          ?_offices.created,
        ]
      : [];
  @override
  Future<Employee> switchOffice(String officeId) async {
    if (!(await offices()).any((office) => office.id == officeId)) {
      throw readOnly;
    }
    _offices.active = officeId;
    return _employee;
  }

  @override
  void validateContext() {
    if (_officeId != null && _officeId != _offices.active) {
      throw const CompanyException('The preview office changed.');
    }
  }

  @override
  bool get isPreview => available;
  @override
  bool get isConfigured => available;

  static const unavailable = CompanyException(
    'Company sign-in is not configured in this build.',
  );
  static const readOnly = CompanyException(
    'This is a read-only preview. Request an invitation for a real trial.',
  );

  Employee get _employee => Employee(
    authUserId: 'preview-user',
    organizationId: _officeId ?? _offices.active,
    officeName: switch (_officeId ?? _offices.active) {
      'preview-studio' => 'Design Studio',
      'preview-created' => _offices.created?.name,
      _ => 'City Hub',
    },
    id: 'DEMO001',
    name: _offices.displayName ?? 'Alex Morgan',
    email: 'alex@example.com',
    role: (_officeId ?? _offices.active) == 'preview-created' ? 'admin' : _role,
    department: 'Product',
    time: '',
    headline: 'Building a better workday',
    chips: ['Teamwork', 'Design'],
  );
  @override
  Future<Employee?> restoreSession() async {
    if (_offices.waiting) throw const FirstOfficeRequired();
    return available ? _employee : null;
  }
  @override
  Future<Employee> createFirstOffice(String name, String displayName) async {
    if (!_offices.waiting) throw readOnly;
    _offices.created = Office(id: 'preview-created', name: name.trim(), role: 'admin');
    _offices.displayName = displayName.trim();
    _offices.active = 'preview-created';
    _offices.waiting = false;
    return _employee;
  }
  @override
  Future<String> redeemOfficeInviteCode(String code) async {
    if (!_offices.waiting || code.replaceAll(RegExp(r'[\s-]'), '').toUpperCase() !=
        'DEMA2345DEMA2345') {
      throw const CompanyException('This office code is not valid.');
    }
    _offices.waiting = false;
    return 'preview-studio';
  }
  @override
  Future<Employee> signIn(String email, String password) async =>
      throw unavailable;
  @override
  Future<void> signOut() async {}
  @override
  Future<List<Employee>> employees() async => available ? [_employee] : [];
  @override
  Future<List<AttendanceRecord>> history({
    String? employeeId,
    bool todayOnly = false,
  }) async {
    if (!available) return [];
    final now = DateTime.now();
    return [
      for (var i = 0; i < (todayOnly ? 1 : 8); i++)
        AttendanceRecord(
          id: 'preview-${_officeId ?? _offices.active}-$i',
          userId: _employee.id,
          isPresent: true,
          timestamp: DateTime(now.year, now.month, now.day - i, 9, 5),
          device: 'Sample Android device',
        ),
    ];
  }

  @override
  bool get supportsAdminLog => available;

  @override
  Future<List<OfficeAdminEvent>> adminLog() async {
    validateContext();
    final now = companyNow;
    return [
      OfficeAdminEvent(
        action: 'access_restored',
        actorCode: 'DEMO001',
        targetCode: 'DEMO002',
        occurredAt: now.subtract(const Duration(minutes: 15)),
      ),
      OfficeAdminEvent(
        action: 'window_changed',
        actorCode: 'DEMO001',
        occurredAt: now.subtract(const Duration(hours: 2)),
      ),
    ];
  }

  @override
  Future<List<OfficeCheckInActivity>> checkInActivity() async {
    validateContext();
    if (!available) throw unavailable;
    final now = companyNow;
    return [
      OfficeCheckInActivity(
        id: 'sample-alex',
        employeeName: 'Alex Morgan',
        receivedAt: now.subtract(const Duration(minutes: 9)),
      ),
      OfficeCheckInActivity(
        id: 'sample-sam',
        employeeName: 'Sam Rivera',
        receivedAt: now.subtract(const Duration(minutes: 21)),
      ),
    ];
  }

  @override
  Future<AttendancePolicy> policy() async =>
      const AttendancePolicy(mode: 'always');
  @override
  Future<Map<String, String?>> profileMedia() async => {};
  @override
  Future<Employee> updateProfile({
    String? name,
    String? headline,
    List<String>? chips,
  }) async => throw readOnly;
  @override
  Future<void> resetPassword(String email) async => throw unavailable;
  @override
  Future<void> setPassword(String password) async => throw unavailable;
  @override
  Future<void> changeEmail(String email) async => throw readOnly;
  @override
  Future<void> savePolicy(AttendancePolicy policy) async => throw readOnly;
  @override
  Future<void> saveMedia(String kind, Uint8List? bytes) async => throw readOnly;
  @override
  Future<bool> invite({
    required String email,
    required String name,
    required String employeeCode,
    required String department,
  }) async => throw readOnly;
  @override
  Future<void> setEmployeeActive(String employeeId, bool active) async =>
      throw readOnly;
  @override
  Future<Map<String, dynamic>> evidence(String recordId) async =>
      throw readOnly;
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
  }) async => throw readOnly;
}
