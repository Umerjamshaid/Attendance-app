import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:portal_labs/portal_labs.dart' as portal;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config/app_icons.dart';
import '../../config/app_info.dart';
import '../../config/ui_tokens.dart';
import '../../services/network_status.dart';
import '../../services/support_email.dart';
import '../../widgets/app_toast.dart';
import 'settings_layout.dart';
import 'settings_sheets.dart';

class SupportSection extends StatelessWidget {
  const SupportSection({super.key});

  @override
  Widget build(BuildContext context) => Theme(
    data: AppTypography.expressiveThemeOf(context),
    child: Builder(
      builder: (context) => SettingsSection(
        title: 'Support',
        rows: [
          SettingsRow(
            'Support the developer',
            icon: AppIcons.star,
            highlighted: true,
            onTap: () => _showSupportSheet(context, const _DeveloperSupport()),
          ),
          for (final topic in _SupportTopic.values)
            SettingsRow(
              topic.title,
              icon: topic.icon,
              onTap: () => _showSupportSheet(context, _FeedbackDraft(topic)),
            ),
        ],
      ),
    ),
  );
}

Future<void> _showSupportSheet(BuildContext context, Widget child) =>
    showSettingsSheet<void>(
      context,
      (context) =>
          Theme(data: AppTypography.expressiveThemeOf(context), child: child),
    );

enum _SupportTopic {
  feature(
    'Suggest a feature',
    AppIcons.bulb,
    'What would make Attendance more useful?',
  ),
  issue(
    'Report an issue',
    AppIcons.mail,
    'What happened, and what did you expect?',
  ),
  feedback(
    'App feedback',
    AppIcons.moodSmile,
    'How is Attendance working for you?',
  );

  const _SupportTopic(this.title, this.icon, this.prompt);
  final String title, prompt;
  final IconData icon;
}

class _DeveloperSupport extends StatelessWidget {
  const _DeveloperSupport();

  @override
  Widget build(BuildContext context) {
    final offline = context.select(
      (NetworkStatus? status) => status?.offline ?? false,
    );
    return SettingsSheetBody(
      title: 'Support the developer',
      detail: 'Star Attendance on GitHub or share the project.',
      leading: const _SupportIcon(AppIcons.star),
      actions: [
        FilledButton.icon(
          onPressed: offline
              ? null
              : () async {
                  final opened = await _launch(
                    Uri.parse(AppInfo.sourceRepository),
                  );
                  if (!opened && context.mounted) {
                    _notice(context, 'Could not open GitHub.');
                  }
                },
          icon: const Icon(AppIcons.brandGithub, size: 18),
          label: const Text('View on GitHub'),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            final copied = await _copy(AppInfo.sourceRepository);
            if (context.mounted) {
              _notice(
                context,
                copied ? 'Project link copied.' : 'Could not copy the link.',
              );
            }
          },
          icon: const Icon(AppIcons.copy, size: 18),
          label: const Text('Copy project link'),
        ),
      ],
    );
  }
}

class _FeedbackDraft extends StatefulWidget {
  const _FeedbackDraft(this.topic);
  final _SupportTopic topic;

  @override
  State<_FeedbackDraft> createState() => _FeedbackDraftState();
}

class _FeedbackDraftState extends State<_FeedbackDraft> {
  final _message = TextEditingController();
  bool? _positive;
  bool _opening = false;
  String? _status;

  bool get _isFeedback => widget.topic == _SupportTopic.feedback;
  bool get _hasDraft => _message.text.trim().isNotEmpty || _positive != null;

  String get _body => [
    if (_positive case final positive?)
      'App feedback: ${positive ? 'Positive' : 'Negative'}',
    if (_message.text.trim().isNotEmpty) _message.text.trim(),
  ].join('\n\n');

  Future<void> _openDraft() async {
    if (_opening || !_hasDraft) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _opening = true;
      _status = null;
    });
    final opened = await openSupportEmail(
      subject: 'Attendance: ${widget.topic.title}',
      body: _body,
    );
    if (!mounted) return;
    setState(() {
      _opening = false;
      if (!opened) {
        _status =
            'Could not open email. Copy the draft to send it to '
            '${AppInfo.supportEmail}.';
      }
    });
  }

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SettingsSheetBody(
        title: widget.topic.title,
        detail: widget.topic.prompt,
        leading: _SupportIcon(widget.topic.icon),
        actions: [
          if (_isFeedback) _rating(context),
          TextField(
            controller: _message,
            minLines: 2,
            maxLines: 5,
            maxLength: 1000,
            style: theme.textTheme.bodyLarge,
            decoration: InputDecoration(
              labelText: _isFeedback ? 'Optional note' : 'Details',
              alignLabelWithHint: true,
            ),
            onChanged: (_) => setState(() => _status = null),
          ),
          if (_status case final status?)
            Semantics(liveRegion: true, child: Text(status)),
          FilledButton.icon(
            onPressed: _hasDraft && !_opening ? _openDraft : null,
            icon: const Icon(AppIcons.mail, size: 18),
            label: const Text('Open email draft'),
          ),
          TextButton.icon(
            onPressed: _hasDraft
                ? () async {
                    final copied = await _copy(
                      'To: ${AppInfo.supportEmail}\n'
                      'Subject: Attendance: ${widget.topic.title}\n\n$_body',
                    );
                    if (mounted) {
                      setState(
                        () => _status = copied
                            ? 'Draft copied.'
                            : 'Could not copy the draft.',
                      );
                    }
                  }
                : null,
            icon: const Icon(AppIcons.copy, size: 18),
            label: const Text('Copy draft'),
          ),
        ],
      ),
    );
  }

  Widget _rating(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context) ||
        MediaQuery.textScalerOf(context).scale(16) > 22) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final positive in [true, false])
            IconButton.filledTonal(
              isSelected: _positive == positive,
              tooltip: positive ? 'Thumbs up' : 'Thumbs down',
              onPressed: () => setState(
                () => _positive = _positive == positive ? null : positive,
              ),
              icon: Icon(
                positive ? Icons.thumb_up_outlined : Icons.thumb_down_outlined,
              ),
              selectedIcon: Icon(
                positive ? Icons.thumb_up_rounded : Icons.thumb_down_rounded,
              ),
            ),
        ],
      );
    }
    return LayoutBuilder(
      builder: (_, constraints) => portal.FeedbackInteraction(
        message: 'Selected',
        onFeedbackSubmitted: (positive) => setState(() => _positive = positive),
        onUndo: () => setState(() => _positive = null),
        style: portal.FeedbackInteractionStyle(
          backgroundColor: colors.primaryContainer,
          foregroundColor: colors.onPrimaryContainer,
          undoBackgroundColor: colors.surface,
          messageTextStyle: theme.textTheme.labelLarge,
          undoTextStyle: theme.textTheme.labelLarge,
          buttonInitialWidth: 66,
          pillExpandedWidth: math.min(268, constraints.maxWidth - 12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        ),
      ),
    );
  }
}

class _SupportIcon extends StatelessWidget {
  const _SupportIcon(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return CircleAvatar(
      radius: 24,
      backgroundColor: colors.secondaryContainer,
      foregroundColor: colors.onSecondaryContainer,
      child: Icon(icon, size: AppLayout.iconSize),
    );
  }
}

Future<bool> _launch(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

Future<bool> _copy(String text) async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
    return true;
  } catch (_) {
    return false;
  }
}

void _notice(BuildContext context, String message) =>
    AppToast.of(context).showSnackBar(SnackBar(content: Text(message)));
