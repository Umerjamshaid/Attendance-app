import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../config/app_icons.dart';
import '../../providers/auth_provider.dart';
import '../../services/company_backend.dart';
import '../profile/settings_layout.dart';
import 'office_code_screen.dart';

class FirstOfficeScreen extends StatefulWidget {
  const FirstOfficeScreen({super.key});

  @override
  State<FirstOfficeScreen> createState() => _FirstOfficeScreenState();
}

class _FirstOfficeScreenState extends State<FirstOfficeScreen> {
  final _form = GlobalKey<FormState>();
  final _office = TextEditingController();
  final _name = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _office.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on CompanyException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthProvider>();
    return SettingsLayout(
      title: 'Set up your office',
      showBackButton: false,
      children: [
        Text('No office yet', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text(
          'Create an office for your team, or join one with an office code.',
        ),
        const SizedBox(height: 24),
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _office,
                readOnly: _busy,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                inputFormatters: [LengthLimitingTextInputFormatter(100)],
                decoration: const InputDecoration(labelText: 'Office name'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter your office name.'
                    : null,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                readOnly: _busy,
                textCapitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.name],
                inputFormatters: [LengthLimitingTextInputFormatter(100)],
                decoration: const InputDecoration(labelText: 'Your name'),
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'Enter your name.'
                    : null,
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                icon: const Icon(AppIcons.plus),
                onPressed: _busy
                    ? null
                    : () {
                        if (_form.currentState!.validate()) {
                          _run(
                            () => auth.createFirstOffice(
                              _office.text,
                              _name.text,
                            ),
                          );
                        }
                      },
                label: Text(_busy ? 'Please wait...' : 'Create office'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(AppIcons.idBadge2),
          label: const Text('Join with a code'),
          onPressed: _busy
              ? null
              : () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => OfficeCodeScreen(
                      join: (code, _, _) async {
                        try {
                          await auth.joinFirstOffice(code);
                          return null;
                        } on CompanyException catch (error) {
                          return error.message;
                        }
                      },
                    ),
                  ),
                ),
        ),
        if (_error case final message?)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Semantics(
              liveRegion: true,
              child: Text(
                message,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy
              ? null
              : () => _run(() async {
                  await auth.refreshSession();
                  if (auth.error case final error?) {
                    throw CompanyException(error);
                  }
                }),
          child: const Text('Check office access'),
        ),
        TextButton(
          onPressed: _busy ? null : () => _run(auth.logout),
          child: const Text('Sign out'),
        ),
      ],
    );
  }
}
