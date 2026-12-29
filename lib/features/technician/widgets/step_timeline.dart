/// The job's step record: what has happened, what is happening, what comes next.
///
/// The steps are the server's statuses in the server's order. Nothing here decides that a step happened — a step is
/// done because the request carries that status, or a status after it. That is why a step can be "skipped": the
/// technician drove straight to the farm and pressed the second button, and the record must show what the server
/// actually holds rather than what the screen would like to be true.
library;

import 'package:material_ui/material_ui.dart';

import '../theme/technician_theme.dart';

class TimelineStep {
  const TimelineStep({required this.label, this.done = false, this.at, this.detail});

  final String label;

  /// True when the server's status says this step already happened. The screen never infers it from a time, because
  /// there is no per-status timestamp to infer it from.
  final bool done;

  /// Formatted clock time, already in Dhaka local. Null when the server does not record it for this step.
  final String? at;
  final String? detail;
}

class TechnicianStepTimeline extends StatelessWidget {
  const TechnicianStepTimeline({super.key, required this.steps, required this.currentIndex});

  final List<TimelineStep> steps;

  /// Index of the step in progress, or `steps.length` when the job is finished.
  final int currentIndex;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      label: 'কাজের ধাপ',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < steps.length; i++)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 28,
                    child: Column(
                      children: [
                        _Mark(state: _stateOf(i)),
                        if (i != steps.length - 1)
                          Expanded(
                            child: Container(
                              width: 2,
                              color: steps[i].done ? scheme.primary : theme.dividerColor,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: TelemedTokens.spaceMD),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(bottom: i == steps.length - 1 ? 0 : 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            steps[i].label,
                            style: TechnicianText.form.copyWith(
                              fontWeight: _stateOf(i) == _StepState.upcoming
                                  ? FontWeight.w400
                                  : FontWeight.w600,
                              color: _stateOf(i) == _StepState.upcoming
                                  ? theme.hintColor
                                  : scheme.onSurface,
                            ),
                          ),
                          if (steps[i].at != null)
                            Text(
                              steps[i].at!,
                              style: TechnicianText.helper.copyWith(color: theme.hintColor),
                            ),
                          if (steps[i].detail != null)
                            Text(
                              steps[i].detail!,
                              style: TechnicianText.helper.copyWith(color: theme.hintColor),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  _StepState _stateOf(int index) {
    if (steps[index].done) return _StepState.done;
    if (index == currentIndex) return _StepState.current;
    return _StepState.upcoming;
  }
}

enum _StepState { done, current, upcoming }

class _Mark extends StatelessWidget {
  const _Mark({required this.state});

  final _StepState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (state == _StepState.done) {
      return Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
        child: Icon(Icons.check, size: 14, color: scheme.onPrimary),
      );
    }
    if (state == _StepState.current) {
      return Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: scheme.primary, width: 2),
        ),
        child: Center(
          child: Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
          ),
        ),
      );
    }
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: theme.dividerColor, width: 2),
      ),
    );
  }
}
