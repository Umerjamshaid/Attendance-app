import 'package:flutter/material.dart';
import 'package:portal_labs/portal_labs.dart' as portal;

import '../../config/app_theme.dart';
import '../user-profile/profile_section_card.dart';

enum CheckInStage {
  camera('Opening camera'),
  photo('Preparing photo'),
  location('Checking location'),
  saving('Saving check-in');

  const CheckInStage(this.label);
  final String label;
}

class CheckInProgress extends StatelessWidget {
  const CheckInProgress(this.stage, {super.key});

  final CheckInStage stage;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Show milestones, not a fabricated upload percentage. The existing
    // check-in confirmation handles the final step after the server replies.
    final progress = (stage.index + 1) / (CheckInStage.values.length + 1);
    final text = ProfileUi.small(context, weight: FontWeight.w600);
    return Semantics(
      liveRegion: true,
      label: stage.label,
      excludeSemantics: true,
      child: SizedBox(
        width: 230,
        child: MediaQuery.disableAnimationsOf(context)
            ? Text(stage.label, style: text, textAlign: TextAlign.center)
            : RepaintBoundary(
                child: portal.LabeledProgressIndicator(
                  progress: progress,
                  stages: [stage.label],
                  style: portal.LabeledProgressIndicatorStyle(
                    height: 6,
                    textStyle: text,
                    animationDuration: const Duration(milliseconds: 250),
                    trackColor: colors.surfaceContainerHighest,
                    progressColor: colors.primary,
                    shimmerColor: colors.onPrimary,
                    enableHaptics: false,
                  ),
                ),
              ),
      ),
    );
  }
}
