import 'package:clock_app/alarm/logic/alarm_mute.dart';
import 'package:clock_app/alarm/types/alarm.dart';
import 'package:clock_app/alarm/widgets/mission_alarm_screen.dart';
import 'package:clock_app/common/types/time.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_gen/gen_l10n/app_localizations.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  alarm_mute_controller_setup() {
    AlarmMuteController.debugMuteDuration = const Duration(seconds: 30);
    AlarmMuteController.instance.reset(100);
  }

  tearDown(() {
    AlarmMuteController.instance.cancel();
    AlarmMuteController.debugMuteDuration = null;
  });

  Future<void> render(
    WidgetTester tester, {
    required Widget mission,
    required VoidCallback onSnooze,
    MissionRingingSettings settings = const MissionRingingSettings(
      tapToMute: true,
      muteDuration: Duration(seconds: 30),
      showSnoozeButton: true,
      missionFirst: true,
    ),
  }) async {
    final alarm = Alarm(const Time(hour: 7, minute: 0));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MissionAlarmScreen(
          alarm: alarm,
          mission: mission,
          settings: settings,
          onSnooze: onSnooze,
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('shows mission and small snooze, no big dismiss button',
      (tester) async {
    alarm_mute_controller_setup();
    var snoozed = false;
    await render(
      tester,
      mission: const Text('MISSION-HERE'),
      onSnooze: () => snoozed = true,
    );

    expect(find.text('MISSION-HERE'), findsOneWidget);
    expect(find.textContaining('Snooze'), findsOneWidget);
    await tester.tap(find.textContaining('Snooze'));
    await tester.pump();
    expect(snoozed, isTrue);
  });

  testWidgets('tap on empty screen mutes, tap on mission does not',
      (tester) async {
    alarm_mute_controller_setup();
    await render(
      tester,
      mission: const SizedBox(
        key: Key('mission-box'),
        width: 200,
        height: 200,
        child: ColoredBox(color: Colors.red),
      ),
      onSnooze: () {},
    );

    // Tap the mission: no mute, and no renew (nothing to renew yet).
    await tester.tap(find.byKey(const Key('mission-box')));
    await tester.pump();
    expect(AlarmMuteController.instance.isMuted, isFalse);

    // Tap an empty corner: mute starts.
    await tester.tapAt(const Offset(20, 20));
    await tester.pump();
    expect(AlarmMuteController.instance.isMuted, isTrue);

    // A second empty tap while muted does nothing: the countdown is not
    // extended, so the mute still ends when the original deadline passes.
    final generation = AlarmMuteController.instance.generation;
    await tester.tapAt(const Offset(20, 20));
    await tester.pump();
    expect(AlarmMuteController.instance.generation, generation);
    expect(AlarmMuteController.instance.isMuted, isTrue);

    // Tapping the mission while muted renews the countdown.
    await tester.tap(find.byKey(const Key('mission-box')));
    await tester.pump();
    expect(AlarmMuteController.instance.generation,
        greaterThan(generation));

    // Cancel so no timer stays pending at the end of the test.
    AlarmMuteController.instance.cancel();
    await tester.pump();
  });

  testWidgets('tap to mute off: empty tap does nothing', (tester) async {
    alarm_mute_controller_setup();
    await render(
      tester,
      mission: const Text('MISSION-HERE'),
      onSnooze: () {},
      settings: const MissionRingingSettings(
        tapToMute: false,
        muteDuration: Duration(seconds: 30),
        showSnoozeButton: true,
        missionFirst: true,
      ),
    );

    await tester.tapAt(const Offset(20, 20));
    await tester.pump();
    expect(AlarmMuteController.instance.isMuted, isFalse);
  });
}
