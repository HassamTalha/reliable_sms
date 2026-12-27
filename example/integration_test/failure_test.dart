// The honest answers. Run it with airplane mode on:
// adb shell cmd connectivity airplane-mode enable

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:reliable_sms/reliable_sms.dart';

Future<SmsException?> failure(String text) async {
  try {
    await ReliableSms.send(to: '5551234', text: text);
    return null;
  } on SmsException catch (error) {
    // ignore: avoid_print
    print('FAILED $error');
    return error;
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Tap Allow when it asks.
  setUpAll(() => Permission.sms.request());

  test('says so in airplane mode', () async {
    expect((await failure('Hi'))?.reason, SmsFailure.airplaneMode);
    expect((await failure('Long ' * 80))?.reason, SmsFailure.airplaneMode);
  });
}
