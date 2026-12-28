import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../config/app_icons.dart';
import '../../models/office_admin_event.dart';
import '../../providers/auth_provider.dart';
import '../../services/company_backend.dart';
import '../../services/network_status.dart';

class AdminAuditScreen extends StatelessWidget {
  const AdminAuditScreen({super.key, required this.scope});

  final String scope;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final user = auth.currentUser;
    final backend = auth.backend;
    final offline = context.select(
      (NetworkStatus? status) => status?.offline ?? false,
    );
    final Widget body;
    if (auth.officeScopeKey != scope ||
        user == null ||
        !user.isAdmin ||
        !user.isActive ||
        backend == null ||
        !backend.supportsAdminLog) {
      body = const Center(
        child: Text('Audit log unavailable for this office.'),
      );
    } else if (offline && !auth.isPreview) {
      body = const Center(child: Text(NetworkStatus.offlineMessage));
    } else {
      body = _Log(
        key: ObjectKey(backend),
        backend: backend,
        office: user.officeName ?? 'Current office',
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Audit log'), centerTitle: true),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: body,
          ),
        ),
      ),
    );
  }
}

class _Log extends StatefulWidget {
  const _Log({super.key, required this.backend, required this.office});
  final CompanyBackend backend;
  final String office;

  @override
  State<_Log> createState() => _LogState();
}

class _LogState extends State<_Log> {
  late Future<List<OfficeAdminEvent>> _request = widget.backend.adminLog();
  final _date = DateFormat('MMM d, y · h:mm a');
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _reload);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _reload() {
    final request = widget.backend.adminLog();
    setState(() {
      _request = request;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<OfficeAdminEvent>>(
    future: _request,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(
          child: CircularProgressIndicator(semanticsLabel: 'Loading audit log'),
        );
      }
      final error = snapshot.error;
      if (error != null) {
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                error is CompanyException
                    ? error.message
                    : 'Could not load the audit log.',
                textAlign: TextAlign.center,
              ),
              if (error is! CompanyAccessException)
                TextButton(onPressed: _reload, child: const Text('Retry')),
            ],
          ),
        );
      }
      final rows = snapshot.requireData;
      return ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: rows.isEmpty ? 2 : rows.length + 1,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          if (index == 0) {
            return ListTile(
              title: Text(widget.office),
              subtitle: const Text('Latest 50 changes · Office time'),
              trailing: IconButton(
                tooltip: 'Refresh audit log',
                onPressed: _reload,
                icon: const Icon(AppIcons.refresh),
              ),
            );
          }
          if (rows.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(32),
              child: Text(
                'No office changes recorded yet.',
                textAlign: TextAlign.center,
              ),
            );
          }
          final event = rows[index - 1];
          final target = event.targetCode;
          return ListTile(
            leading: Icon(target == null ? AppIcons.settings : AppIcons.user),
            title: Text(
              target == null ? event.title : '${event.title} · $target',
            ),
            subtitle: Text(
              'By ${event.actorCode ?? 'System'}\n${_date.format(event.occurredAt)}',
            ),
            isThreeLine: true,
          );
        },
      );
    },
  );
}
