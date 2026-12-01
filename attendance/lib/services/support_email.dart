import 'package:flutter/services.dart';
import 'package:flutter_email_sender/flutter_email_sender.dart';

import '../config/app_info.dart';

/// Opens a user-editable draft. A discarded draft is not an error.
Future<bool> openSupportEmail({
  String subject = 'Attendance support',
  String body = '',
}) async {
  try {
    await FlutterEmailSender.send(
      Email(recipients: [AppInfo.supportEmail], subject: subject, body: body),
    );
    return true;
  } on FlutterEmailSenderException {
    return false;
  } on MissingPluginException {
    return false;
  } on UnimplementedError {
    return false;
  }
}
