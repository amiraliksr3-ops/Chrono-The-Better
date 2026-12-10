import 'dart:async';

import 'package:clock_app/alarm/logic/alarm_mute.dart';
import 'package:clock_app/alarm/types/alarm.dart';
import 'package:clock_app/alarm/widgets/alarm_mute_bar.dart';
import 'package:clock_app/common/widgets/clock/digital_clock.dart';
import 'package:clock_app/navigation/types/alignment.dart';
import 'package:clock_app/navigation/types/routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

/// The mission-first ringing screen.
///
/// The maths mission is the centre of the screen and is shown at once. There
/// is no large Snooze or Stop button. Tapping an empty part of the screen
/// starts the mute (see [AlarmMuteController.start]). Taps on the mission
/// controls, the mute pill, or the small snooze button never mute. Snooze is
/// one small corner button. Solving the mission is the way to stop the alarm
/// for good.
///
/// When muted, a dim layer covers the screen and the pill counts down live.
/// The sound returns by itself at zero unless the mission is solved or
/// snoozed first. Extra empty taps while muted do nothing: [start] is a
/// no-op while muted, and mission interaction renews the countdown through
/// the mission widgets themselves.
class MissionAlarmScreen extends StatelessWidget {
  const MissionAlarmScreen({
    super.key,
    required this.alarm,
    required this.mission,
    required this.settings,
    required this.onSnooze,
  });

  /// The ringing alarm. Supplies the label and the snooze length.
  final Alarm alarm;

  /// The mission widget (maths, retype, sequence, or memory), or null when
  /// the alarm has no tasks. When null, the classic dismiss action is shown
  /// in the centre instead, because there is nothing to solve.
  final Widget? mission;

  /// Ringing settings resolved once in the ringing screen.
  final MissionRingingSettings settings;

  /// Called when the small snooze button is pressed.
  final VoidCallback? onSnooze;

  // Keys for the zones whose taps must never reach the background mute
  // handler. Flutter Listener widgets do not stop pointer propagation to
  // ancestor Listener widgets, so an opaque inner Listener alone cannot
  // absorb a tap. The outer handler checks the tap position against these
  // rectangles instead: mission taps renew the countdown via interact(),
  // snooze taps do nothing here (the button itself handles the press).
  static final GlobalKey _missionZoneKey = GlobalKey();
  static final GlobalKey _snoozeZoneKey = GlobalKey();

  bool _insideZone(GlobalKey key, Offset globalPosition) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return false;
    final rect = Rect.fromLTWH(
        box.localToGlobal(Offset.zero).dx,
        box.localToGlobal(Offset.zero).dy,
        box.size.width,
        box.size.height);
    return rect.contains(globalPosition);
  }

  void _onPointerDown(PointerDownEvent event) {
    // Mission taps never mute. While muted they renew the countdown, like
    // typing in the maths mission does. While sounding they do nothing.
    if (_insideZone(_missionZoneKey, event.position)) {
      AlarmMuteController.instance.interact();
      return;
    }
    // The small snooze button handles its own press. Absorb the pointer
    // here so the tap neither mutes nor renews.
    if (_insideZone(_snoozeZoneKey, event.position)) return;
    _onBackgroundTap();
  }

  void _onPointerMove(PointerMoveEvent event) {
    // Dragging inside a mission (for example a sequence swipe) counts as
    // mission interaction while muted, as it did on the classic screen.
    if (_insideZone(_missionZoneKey, event.position)) {
      AlarmMuteController.instance.interact();
    }
  }

  void _onBackgroundTap() {
    if (!settings.tapToMute) return;
    final controller = AlarmMuteController.instance;
    final wasMuted = controller.isMuted;
    controller.start();
    // A short tick confirms the mute. Extra taps while muted do nothing, so
    // they get no tick either.
    if (!wasMuted && controller.isMuted) {
      unawaited(HapticFeedback.lightImpact());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      // Only empty-screen taps mute. See _onPointerDown for how mission and
      // snooze taps are kept away from the background mute.
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      behavior: HitTestBehavior.opaque,
      child: WillPopScope(
        onWillPop: () async {
          Routes.pop(onlyUpdateRoute: true);
          return true;
        },
        child: Scaffold(
        body: Stack(
          children: [
            SingleChildScrollView(
              child: SizedBox(
                height: MediaQuery.of(context).size.height,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Top mute progress line, below the status bar.
                    const SafeArea(
                      bottom: false,
                      child: AlarmMuteBar(),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (alarm.label.isNotEmpty)
                              Text(
                                alarm.label,
                                style: Theme.of(context)
                                    .textTheme
                                    .displayMedium,
                                textAlign: TextAlign.center,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                            if (alarm.label.isNotEmpty)
                              const SizedBox(height: 8),
                            const DigitalClock(
                              horizontalAlignment: ElementAlignment.center,
                              shouldShowDate: false,
                              shouldShowSeconds: false,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Alarm',
                              style:
                                  Theme.of(context).textTheme.headlineMedium,
                            ),
                            const SizedBox(height: 24),
                            if (mission == null)
                              const SizedBox.shrink()
                            else ...[
                            // The mission card. Its opaque Listener absorbs
                            // every tap inside the card (numpad, answer box,
                            // sequence grid, memory cards) before it can
                            // reach the background mute handler. The card
                            // content itself still gets every tap normally.
                            Listener(
                              key: _missionZoneKey,
                              behavior: HitTestBehavior.opaque,
                              onPointerDown: (_) {},
                              child: Card(
                                elevation: 0,
                                color: Theme.of(context)
                                    .colorScheme
                                    .surfaceVariant,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(28),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 8),
                                  child: mission!,
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),
                            ],
                            // Muted pill, or the tap hint when not muted.
                            _MuteStatus(settings: settings),
                          ],
                        ),
                      ),
                    ),
                    // Bottom row: hint on the left, small snooze on the
                    // right. The snooze button is deliberately small and
                    // quiet so a half-asleep tap cannot hit it by reflex.
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 0, 8, 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: _TapHint(settings: settings),
                            ),
                            if (settings.showSnoozeButton && onSnooze != null)
                              _SmallSnoozeButton(
                                key: _snoozeZoneKey,
                                label: _snoozeLabel(context),
                                onPressed: onSnooze,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Dim while muted, so the state is visible at a glance in low
            // light. IgnorePointer lets taps pass to the background handler
            // (which does nothing while muted) and to the controls.
            _MutedDimLayer(),
          ],
        ),
        ),
      ),
    );
  }

  String _snoozeLabel(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final minutes = alarm.snoozeLength.floor();
    final unit = minutes == 1
        ? l10n.snoozeMinuteUnit
        : l10n.snoozeMinutesUnit;
    return '${l10n.snoozeButtonLabel} · $minutes $unit';
  }
}

/// Ringing-screen settings, resolved once when the alarm rings.
class MissionRingingSettings {
  const MissionRingingSettings({
    required this.tapToMute,
    required this.muteDuration,
    required this.showSnoozeButton,
    required this.missionFirst,
  });

  /// Whether an empty-screen tap starts the mute.
  final bool tapToMute;

  /// How long one tap mutes the alarm (10, 30, or 60 seconds).
  final Duration muteDuration;

  /// Whether the small corner snooze button is shown.
  final bool showSnoozeButton;

  /// True for the mission-first screen, false for the classic buttons.
  final bool missionFirst;
}

/// The small hint under the mission. It tells the user what an empty-screen
/// tap does, and it disappears by itself while muted (the pill takes over).
class _TapHint extends StatelessWidget {
  const _TapHint({required this.settings});

  final MissionRingingSettings settings;

  @override
  Widget build(BuildContext context) {
    if (!settings.tapToMute) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    return AnimatedBuilder(
      animation: AlarmMuteController.instance,
      builder: (context, _) {
        if (AlarmMuteController.instance.isMuted) {
          return const SizedBox.shrink();
        }
        return Text(
          l10n.tapScreenToMuteHint(settings.muteDuration.inSeconds),
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        );
      },
    );
  }
}

/// The live mute pill: "Muted · 0:23" with a draining progress ring while
/// muted. Hidden (zero size) while the alarm is sounding, so the hint shows
/// instead. Taps on the pill are absorbed and do nothing.
///
/// The controller only notifies on mute start, renew, and end, so this widget
/// polls every 250 ms while muted to keep the countdown text live.
class _MuteStatus extends StatefulWidget {
  const _MuteStatus({required this.settings});

  final MissionRingingSettings settings;

  @override
  State<_MuteStatus> createState() => _MuteStatusState();
}

class _MuteStatusState extends State<_MuteStatus> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    AlarmMuteController.instance.addListener(_onMuteChanged);
    _syncTimer();
  }

  void _onMuteChanged() {
    _syncTimer();
    if (mounted) setState(() {});
  }

  void _syncTimer() {
    final muted = AlarmMuteController.instance.isMuted;
    if (muted && _timer == null) {
      _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (mounted) setState(() {});
      });
    } else if (!muted && _timer != null) {
      _timer!.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    AlarmMuteController.instance.removeListener(_onMuteChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = AlarmMuteController.instance;
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    if (!controller.isMuted) return const SizedBox.shrink();
    final seconds = controller.remainingSeconds;
    final label = l10n.mutedAlarmButton;
    final duration = controller.configuredMuteDuration;
    final progress = duration.inSeconds > 0
        ? seconds / duration.inSeconds
        : 1.0;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) {},
      child: Semantics(
        label: '$label: $seconds',
        child: Chip(
          avatar: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              strokeWidth: 3,
              color: theme.colorScheme.primary,
            ),
          ),
          label: Text('$label · ${_formatClock(seconds)}'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
      ),
    );
  }

  String _formatClock(int totalSeconds) {
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    if (minutes <= 0) return '$seconds';
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}

/// The one small snooze button in the bottom corner. Plain text style, at
/// least 48dp tall so it stays easy to hit on purpose, but visually quiet so
/// it never reads as the way to stop the alarm.
class _SmallSnoozeButton extends StatelessWidget {
  const _SmallSnoozeButton(
      {super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) {},
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.padded,
          foregroundColor:
              Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        child: Text(label),
      ),
    );
  }
}

/// Dims the whole screen while muted. Sits on top of the content but ignores
/// pointers, so taps still fall through to the background mute handler and
/// the controls below it.
class _MutedDimLayer extends StatelessWidget {
  const _MutedDimLayer();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: AlarmMuteController.instance,
      builder: (context, _) {
        if (!AlarmMuteController.instance.isMuted) {
          return const SizedBox.shrink();
        }
        final brightness = Theme.of(context).brightness;
        final color = brightness == Brightness.dark
            ? Colors.black.withOpacity(0.35)
            : Colors.white.withOpacity(0.25);
        return Positioned.fill(
          child: IgnorePointer(
            child: ColoredBox(color: color),
          ),
        );
      },
    );
  }
}
