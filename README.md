# reliable_sms

**Send text messages from an Android app, and know what really happened to them.**

When an app asks Android to send a message, Android says nothing at first. The message can still fail a second
later, because there is no signal, the phone is in airplane mode, or only half of a long text went out. This
package waits for the phone's own answer and tells you which it was.

```dart
try {
  final sms = await ReliableSms.send(to: '+61 400 000 000', text: 'Running late');
  // The network has every part of the message.

  if (await sms.delivery() == SmsDelivery.delivered) {
    // It reached the other phone.
  }
} on SmsException catch (error) {
  switch (error.reason) {
    case SmsFailure.noService:
      // No signal. Offer to try again.
    case SmsFailure.airplaneMode:
      // Ask people to switch it off.
    default:
      // error.reason and error.code say what else it was.
  }
}
```

<p align="center"><img src="https://raw.githubusercontent.com/HassamTalha/reliable_sms/main/doc/example.webp" width="640" alt="The example app: a message that was delivered, and one that airplane mode stopped"></p>

## Before you start

**Google Play allows `SEND_SMS` only in some apps.** Your app must be the phone's default SMS app, or fit one of
[Google's exceptions](https://support.google.com/googleplay/android-developer/answer/10208820), such as
emergency alerts, and pass a review. Apps you hand out yourself, such as a company's own tools, are not
affected by that rule.

If people can press Send themselves, you need no permission and no package like this. Open their SMS app with a
[`sms:` link](https://pub.dev/packages/url_launcher) instead.

**Android only.** iPhones do not let apps send messages by themselves.

## Set up

```bash
flutter pub add reliable_sms --git-url https://github.com/HassamTalha/reliable_sms.git
```

The plugin adds the `SEND_SMS` permission to your app. You still have to ask people for it, for example with
[permission_handler](https://pub.dev/packages/permission_handler):

```dart
await Permission.sms.request();
```

It needs Android 7 or newer and Flutter 3.44 or newer.

## What you can do

**Choose a SIM card.** Without one, the message goes through the card people chose in their phone settings.
Add `READ_PHONE_STATE` to your own manifest and ask for `Permission.phone` first.

```dart
final cards = await ReliableSms.simCards();
await ReliableSms.send(to: number, text: text, sim: cards.last);
```

**See what a text costs.** One emoji turns a message of 160 characters into three.

```dart
final parts = await ReliableSms.countParts(text);
```

**Send with no screen.** It works in a background service and in a background isolate.

**Check the device.** `ReliableSms.canSend()` is false on a tablet without mobile service.

## What went wrong?

| `SmsFailure` | What it means |
|---|---|
| `noPermission` | People have not allowed your app to send messages |
| `badNumber` | That is not a phone number |
| `noService` | No mobile signal |
| `airplaneMode` | The mobile radio is off |
| `noDefaultSim` | Two SIM cards, and none is chosen for messages |
| `limitReached` | Your app sent too many messages in a short time |
| `blocked` | The phone does not allow messages to this number |
| `notSupported` | This device cannot send messages |
| `timedOut` | No answer in 30 seconds. **It may still go out**, so ask before you send it again |
| `unknown` | Something else. `code` has Android's own number |

## Good to know

- **"Sent" means that the network took it**, not that somebody read it.
- **Many networks send no delivery reports.** Then you get `SmsDelivery.unknown`, never a guess. So do not treat
  `unknown` as a failure.
- Delivery reports are lost when your app is closed.
- On the older CDMA networks, delivery is always `unknown`.
- Your plan's normal price applies to every part of every message.

## Run the tests

```bash
flutter test
```

The tests in `example/integration_test` send real messages, so use an emulator, where they do not leave your
computer:

```bash
cd example
flutter test integration_test/send_test.dart

adb shell cmd connectivity airplane-mode enable
flutter test integration_test/failure_test.dart
```

Tap **Allow** when the app asks.

## Where it comes from

I wrote the first version for [Amaan](https://github.com/HassamTalha/Amaan-Women-Safety-App), a free safety app
that texts your location to people you trust. There, "probably sent" is not good enough.

Made by [Hassam Talha](https://hassam-talha.web.app). [MIT licence](LICENSE).
