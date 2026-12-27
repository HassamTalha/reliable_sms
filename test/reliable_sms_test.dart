import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reliable_sms/reliable_sms.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.hassamtalha.reliable_sms');
  final calls = <MethodCall>[];

  void answer(Object? Function(MethodCall call) handler) {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return handler(call);
        });
  }

  Matcher failsWith(SmsFailure reason) => throwsA(
    isA<SmsException>().having((error) => error.reason, 'reason', reason),
  );

  test('sends, then reports the delivery of that same message', () async {
    answer((call) => call.method == 'send' ? 7 : 'delivered');
    final sms = await ReliableSms.send(to: '+61 400 000 000', text: 'Hi');
    expect(calls.single.arguments, {
      'to': '+61 400 000 000',
      'text': 'Hi',
      'sim': null,
      'timeout': 30000,
    });
    expect(await sms.delivery(), SmsDelivery.delivered);
    expect(calls.last.arguments, {'id': 7, 'timeout': 60000});
  });

  test('uses the chosen SIM card', () async {
    answer(
      (call) => call.method == 'send'
          ? 1
          : [
              {
                'id': 3,
                'slot': 1,
                'name': 'Work',
                'carrier': 'Telstra',
                'isDefault': false,
              },
            ],
    );
    final sim = (await ReliableSms.simCards()).single;
    expect((sim.slot, sim.name, sim.carrier), (1, 'Work', 'Telstra'));
    await ReliableSms.send(to: '000', text: 'Hi', sim: sim);
    expect((calls.last.arguments as Map)['sim'], 3);
  });

  test('says why a message was not sent', () async {
    for (final reason in SmsFailure.values) {
      answer((_) => throw PlatformException(code: reason.name, details: 4));
      await expectLater(
        ReliableSms.send(to: '000', text: 'Hi'),
        failsWith(reason),
      );
    }
    answer((_) => throw PlatformException(code: 'new in Android 20'));
    await expectLater(
      ReliableSms.send(to: '000', text: 'Hi'),
      failsWith(SmsFailure.unknown),
    );
    expect(
      const SmsException(SmsFailure.noService, code: 4).toString(),
      'SmsException: noService, Android code 4',
    );
  });

  test('does not bother the phone with what cannot work', () async {
    answer((_) => 1);
    await expectLater(
      ReliableSms.send(to: 'Mum', text: 'Hi'),
      failsWith(SmsFailure.badNumber),
    );
    await expectLater(
      ReliableSms.send(to: '000', text: ''),
      throwsArgumentError,
    );
    expect(await ReliableSms.countParts(''), 0);
    expect(calls, isEmpty);
  });

  test('takes an odd delivery answer as unknown', () async {
    answer((call) => call.method == 'send' ? 1 : null);
    final sms = await ReliableSms.send(to: '000', text: 'Hi');
    expect(await sms.delivery(), SmsDelivery.unknown);
  });
}
