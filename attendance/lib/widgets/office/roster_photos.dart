import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../models/employees_model.dart';
import '../../services/company_backend.dart';

/// Keep roster loading independent of optional, office-scoped photo signing.
mixin RosterPhotos<T extends StatefulWidget> on State<T> {
  int _revision = 0;
  final _photos = <String, String?>{};

  Future<List<Employee>> loadRoster(CompanyBackend backend) async {
    final revision = ++_revision;
    final roster = await backend.employees();
    if (mounted && revision == _revision) {
      final linked = roster
          .where(
            (e) =>
                !e.isRemoved &&
                e.authUserId != null &&
                e.authUserId!.isNotEmpty,
          )
          .toList();
      if (linked.isNotEmpty) unawaited(_sign(backend, linked, revision));
    }
    return roster;
  }

  Future<void> _sign(
    CompanyBackend backend,
    List<Employee> linked,
    int revision,
  ) async {
    try {
      final photos = await backend.employeeAvatars(linked);
      if (mounted && revision == _revision && photos.isNotEmpty) {
        setState(() => _photos.addAll(photos));
      }
    } catch (_) {
      // Missing signatures leave any previously loaded photo intact.
    }
  }

  Employee withPhoto(Employee employee) {
    final id = employee.authUserId;
    if (employee.isRemoved || !_photos.containsKey(id)) return employee;
    final url = _photos[id];
    return employee.copyWith(avatarUrl: url, clearAvatarUrl: url == null);
  }
}
