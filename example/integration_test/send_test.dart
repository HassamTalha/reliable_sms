// Runs against a real Android phone app. On an emulator no message leaves your
// computer. See "Run the tests" in the README of the plugin.

import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:reliable_sms/reliable_sms.dart';

const number = String.fromEnvironment('NUMBER', defaultValue: '5551234');

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Tap Allow when it asks.
  setUpAll(() => [Permission.sms, Permission.phone].request());

  test('this device can send', () async {
    expect(await ReliableSms.canSend(), isTrue);
  });

  test('counts what the phone plan charges for', () async {
    expect(await ReliableSms.countParts('a' * 160), 1);
    expect(await ReliableSms.countParts('a' * 161), 2);
    expect(await ReliableSms.countParts('😀${'a' * 69}'), 2);
    expect(await ReliableSms.countParts('😀${'a' * 159}'), 3);
  });

  test('sends a short message', () async {
    final sms = await ReliableSms.send(to: number, text: 'One part');
    final delivery = await sms.delivery(timeout: const Duration(seconds: 5));
    // ignore: avoid_print
    print('DELIVERY ${delivery.name}');
  });

  test('sends a long message in parts', () async {
    await ReliableSms.send(to: number, text: 'Long ' * 80);
  });

  test('sends several at the same time', () async {
    await Future.wait([
      for (var i = 0; i < 4; i++) ReliableSms.send(to: number, text: 'No. $i'),
    ]);
  });

  test('sends through a chosen SIM card', () async {
    final cards = await ReliableSms.simCards();
    expect(cards, isNotEmpty);
    // ignore: avoid_print
    print('SIM $cards');
    await ReliableSms.send(to: number, text: 'Chosen', sim: cards.first);
  });

  test('sends from a background isolate', () async {
    final token = RootIsolateToken.instance!;
    await Isolate.run(() async {
      BackgroundIsolateBinaryMessenger.ensureInitialized(token);
      await ReliableSms.send(to: number, text: 'From the background');
    });
  });

  test('gives up when time is over', () async {
    await expectLater(
      ReliableSms.send(to: number, text: 'Quick', timeout: Duration.zero),
      throwsA(
        isA<SmsException>().having(
          (error) => error.reason,
          'reason',
          SmsFailure.timedOut,
        ),
      ),
    );
  });
}
