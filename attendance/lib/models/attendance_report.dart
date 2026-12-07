enum ReportFormat { csv, pdf }

String reportDay(DateTime date) => DateTime.utc(
  date.year,
  date.month,
  date.day,
).toIso8601String().split('T').first;

class AttendanceReport {
  AttendanceReport.fromJson(Map<String, dynamic> json)
    : office = json['office_name'] as String,
      timezone = json['timezone'] as String,
      rows = List.unmodifiable(
        (json['rows'] as List).map(
          (row) => (
            day: row['office_day'] as String,
            time: row['check_in_time'] as String,
            code: row['employee_code'] as String,
            name: row['employee_name'] as String,
          ),
        ),
      );

  final String office, timezone;
  final List<({String day, String time, String code, String name})> rows;
}
