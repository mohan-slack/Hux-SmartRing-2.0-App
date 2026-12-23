/// "As soon as last night arrives": the Dart side of hux/health_changes.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hux_app/core/ring/health_adapter/health_kit_changes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('hux/health_changes');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('on and off go to the phone; permission denied stays off', () async {
    var allow = true;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'setArrivalNote') return (call.arguments as Map)['on'] == true && allow;
      if (call.method == 'arrivalNote') return false;
      return null;
    });
    expect(await HealthKitChanges.setArrivalNote(true), isTrue);
    allow = false;
    expect(await HealthKitChanges.setArrivalNote(true), isFalse);
    expect(await HealthKitChanges.arrivalNote(), isFalse);
    expect(calls.first.arguments, {'on': true});
  });

  test('no native side (Android, tests): off, never throws', () async {
    expect(await HealthKitChanges.arrivalNote(), isFalse);
    expect(await HealthKitChanges.setArrivalNote(true), isFalse);
  });
}
