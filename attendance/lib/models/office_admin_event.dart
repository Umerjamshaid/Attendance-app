/// Office-local codes as recorded at the time of the change.
class OfficeAdminEvent {
  const OfficeAdminEvent({
    required this.action,
    required this.occurredAt,
    this.actorCode,
    this.targetCode,
  });

  final String action;
  final DateTime occurredAt;
  final String? actorCode;
  final String? targetCode;

  String get title => switch (action) {
    'role_granted' => 'Granted admin role',
    'role_revoked' => 'Removed admin role',
    'access_paused' => 'Paused access',
    'access_restored' => 'Restored access',
    'employee_removed' => 'Removed employee',
    'employee_rejoined' => 'Employee rejoined',
    'office_renamed' => 'Renamed office',
    'logo_changed' => 'Changed office logo',
    'window_changed' => 'Changed check-in window',
    _ => 'Office updated',
  };
}
