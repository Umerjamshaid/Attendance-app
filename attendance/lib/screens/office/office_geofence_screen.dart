import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/app_icons.dart';
import '../../providers/auth_provider.dart';
import '../../services/company_backend.dart';
import '../../services/location_service.dart';

class OfficeGeofenceScreen extends StatefulWidget {
  const OfficeGeofenceScreen({
    super.key,
    required this.backend,
    required this.scope,
    required this.officeName,
  });
  final CompanyBackend backend;
  final String scope;
  final String officeName;

  @override
  State<OfficeGeofenceScreen> createState() => _OfficeGeofenceScreenState();
}

class _OfficeGeofenceScreenState extends State<OfficeGeofenceScreen> {
  final _form = GlobalKey<FormState>();
  final _latitude = TextEditingController();
  final _longitude = TextEditingController();
  final _radius = TextEditingController(text: '150');
  bool _enabled = false, _ready = false, _busy = false;
  String? _error;

  bool get _current =>
      mounted && context.read<AuthProvider>().officeScopeKey == widget.scope;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _latitude.dispose();
    _longitude.dispose();
    _radius.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!_current) return;
    setState(() => _error = null);
    try {
      final fence = await widget.backend.officeGeofence();
      if (!_current) return;
      if (fence != null) {
        _latitude.text = fence.latitude.toString();
        _longitude.text = fence.longitude.toString();
        _radius.text = fence.radius.toString();
      }
      setState(() {
        _enabled = fence != null;
        _ready = true;
      });
    } catch (_) {
      if (_current) {
        setState(() => _error = 'Could not open check-in area settings.');
      }
    }
  }

  Future<void> _usePosition() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final position = await LocationService().getVerifiedLocation().timeout(
        const Duration(seconds: 20),
      );
      if (!_current) return;
      _latitude.text = position.latitude.toStringAsFixed(6);
      _longitude.text = position.longitude.toStringAsFixed(6);
    } catch (_) {
      if (_current) {
        setState(
          () => _error = 'Could not get your location. Check GPS and permissions, or enter the coordinates.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_busy ||
        !_current ||
        (_enabled && _form.currentState?.validate() != true)) {
      return;
    }
    final OfficeGeofence? fence = _enabled
        ? (
            latitude: double.parse(_latitude.text.trim()),
            longitude: double.parse(_longitude.text.trim()),
            radius: int.parse(_radius.text.trim()),
          )
        : null;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.backend.saveOfficeGeofence(fence);
      if (mounted && _current && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      }
    } catch (_) {
      if (_current) {
        setState(() => _error = 'Could not save the check-in area. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _coordinate(String? raw, double max) {
    final value = double.tryParse(raw?.trim() ?? '');
    return value != null && value.isFinite && value.abs() <= max
        ? null
        : 'Enter a number from -${max.toInt()} to ${max.toInt()}';
  }

  @override
  Widget build(BuildContext context) {
    final current =
        context.watch<AuthProvider>().officeScopeKey == widget.scope;
    return Scaffold(
      appBar: AppBar(title: const Text('Check-in area')),
      body: SafeArea(
        top: false,
        child: !current
            ? const Center(
                child: Text('Office changed. Reopen check-in area settings.'),
              )
            : ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    widget.officeName,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  if (!_ready)
                    if (_error == null)
                      const Center(
                        child: CircularProgressIndicator(
                          semanticsLabel: 'Loading check-in area',
                        ),
                      )
                    else ...[
                      Text(_error!),
                      OutlinedButton(
                        onPressed: _load,
                        child: const Text('Retry'),
                      ),
                    ]
                  else ...[
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Require check-in within the area'),
                      value: _enabled,
                      onChanged: _busy
                          ? null
                          : (value) => setState(() => _enabled = value),
                    ),
                    if (_enabled)
                      Form(
                        key: _form,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _busy ? null : _usePosition,
                              icon: const Icon(AppIcons.mapPin),
                              label: const Text('Use my current location'),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              enabled: !_busy,
                              controller: _latitude,
                              decoration: const InputDecoration(
                                labelText: 'Latitude',
                              ),
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                              validator: (text) => _coordinate(text, 90),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              enabled: !_busy,
                              controller: _longitude,
                              decoration: const InputDecoration(
                                labelText: 'Longitude',
                              ),
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                    signed: true,
                                  ),
                              validator: (text) => _coordinate(text, 180),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              enabled: !_busy,
                              controller: _radius,
                              decoration: const InputDecoration(
                                labelText: 'Radius (meters)',
                              ),
                              keyboardType: TextInputType.number,
                              validator: (text) {
                                final radius = int.tryParse(text?.trim() ?? '');
                                return radius != null &&
                                        radius >= 25 &&
                                        radius <= 5000
                                    ? null
                                    : 'Enter 25 to 5000 meters';
                              },
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),
                    if (_error != null)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    if (_busy)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Updating check-in area',
                      ),
                    FilledButton(
                      onPressed: _busy ? null : _save,
                      child: const Text('Save check-in area'),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
