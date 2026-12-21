/// Medicines and health reminders get their own channels and on-time
/// delivery; walk nudges stay on the gentle channel.
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/nudges/notifier.dart';
import 'package:hux_app/core/nudges/nudge_planner.dart';

void main() {
  test('medicine doses go to the Medicines channel, on time', () {
    for (final id in [NudgeIds.medicineDailyBase, NudgeIds.medicineCourseEnd, NudgeIds.medicineOnceBase + 3]) {
      expect(LocalNotifier.channelIdFor(id), 'hux_medicines', reason: '$id');
      expect(LocalNotifier.needsOnTime(id), isTrue);
    }
  });

  test('follow-ups, expiry and Face check go to Health reminders, on time', () {
    for (final id in [NudgeIds.followUpBase, NudgeIds.cabinetBase + 2, NudgeIds.faceCheck]) {
      expect(LocalNotifier.channelIdFor(id), 'hux_health', reason: '$id');
      expect(LocalNotifier.needsOnTime(id), isTrue);
    }
  });

  test('walk nudges stay gentle and inexact', () {
    for (final id in [NudgeIds.walkLunch, NudgeIds.walkDinner, NudgeIds.morningBriefing]) {
      expect(LocalNotifier.channelIdFor(id), 'hux_nudges', reason: '$id');
      expect(LocalNotifier.needsOnTime(id), isFalse);
    }
  });

  test('the test reminder travels like a medicine', () {
    expect(LocalNotifier.channelIdFor(NudgeIds.testReminder), 'hux_medicines');
  });
}
