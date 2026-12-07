class OfficePlanUsage {
  const OfficePlanUsage({
    required this.planName,
    required this.status,
    required this.activeEmployees,
    required this.activeAdmins,
    required this.storageBytes,
    required this.maxEmployees,
    required this.maxAdmins,
    required this.maxOfficesPerOwner,
    required this.evidenceRetentionDays,
  });

  final String planName;
  final String status;
  final int activeEmployees;
  final int activeAdmins;
  final int storageBytes;
  final int? maxEmployees;
  final int? maxAdmins;
  final int? maxOfficesPerOwner;
  final int evidenceRetentionDays;
}
