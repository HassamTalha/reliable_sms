<p align="center">
  <img src="https://raw.githubusercontent.com/HassamTalha/reliable_sms/main/doc/banner.webp" alt="reliable_sms. Send a text from Flutter. Know what really happened to it.">
</p>

<p align="center">
  <a href="https://pub.dev/packages/reliable_sms"><img src="https://img.shields.io/pub/v/reliable_sms?color=17734a" alt="Version on pub.dev"></a>
  <a href="https://pub.dev/packages/reliable_sms/score"><img src="https://img.shields.io/pub/points/reliable_sms?color=17734a" alt="Points on pub.dev"></a>
  <a href="https://github.com/HassamTalha/reliable_sms/actions"><img src="https://github.com/HassamTalha/reliable_sms/actions/workflows/check.yml/badge.svg" alt="Tests"></a>
  <a href="https://github.com/HassamTalha/reliable_sms/blob/main/LICENSE"><img src="https://img.shields.io/badge/license-MIT-17734a" alt="MIT licence"></a>
</p>

When an app asks Android to send a text, Android says nothing at first. The text can still fail a second later:
no signal, airplane mode, or only half of a long message went out.

**reliable_sms waits for the phone's own answer and gives it to you.**

- ✅ **Sent or not**, for every part of a long message
- 📬 **Delivered or not**, when the network says so
- 💬 **A clear reason** when it fails, so you can tell people what to do
- 📱 **SIM choice** on phones with two cards
- 🌙 **No screen needed**: works in background services and isolates

<p align="center">
  <img src="https://raw.githubusercontent.com/HassamTalha/reliable_sms/main/doc/demo.gif" width="380" alt="A text is sent and delivered. The next one fails because airplane mode is on, then goes through after Try again.">
</p>

<p align="center"><i>The <a href="https://github.com/HassamTalha/reliable_sms/tree/main/example">example app</a>, recorded on Android 17</i></p>

## 🚀 Quick start

**1. Add the package**

```bash
flutter pub add reliable_sms permission_handler
```

**2. Ask for permission**

The plugin puts `SEND_SMS` in your manifest. You only have to ask:

```dart
await Permission.sms.request();
```

**3. Send**

```dart
import 'package:reliable_sms/reliable_sms.dart';

try {
  await ReliableSms.send(to: '+61 400 000 000', text: 'On my way home');
  print('Sent');
} on SmsException catch (error) {
  print('Not sent: ${error.reason.name}');
}
```

That is all. When `send` finishes without an error, the network has every part of your message.

## 📖 Recipes

### Know when it arrives

```dart
final sms = await ReliableSms.send(to: number, text: text);

switch (await sms.delivery()) {
  case SmsDelivery.delivered:
    print('It is on the other phone');
  case SmsDelivery.failed:
    print('The network gave up');
  case SmsDelivery.unknown:
    print('Sent, but the network did not report back');
}
```

Many networks never report back, so `unknown` is normal. It does not mean that something went wrong.

### Tell people what to do

```dart
on SmsException catch (error) {
  final help = switch (error.reason) {
    SmsFailure.airplaneMode => 'Switch airplane mode off and try again.',
    SmsFailure.noService => 'No signal here. Try again in a moment.',
    SmsFailure.noPermission => 'Allow messages in the settings.',
    _ => 'The message was not sent.',
  };
}
```

### Let people choose a SIM card

Add this to your own `AndroidManifest.xml`, and ask for `Permission.phone`:

```xml
<uses-permission android:name="android.permission.READ_PHONE_STATE" />
```

```dart
final cards = await ReliableSms.simCards();
await ReliableSms.send(to: number, text: text, sim: cards.last);
```

Without `sim`, the message goes through the card people chose in their phone settings.

### Show what a message costs

One emoji can turn one message into three, because the text then needs more room.

```dart
final parts = await ReliableSms.countParts(text);
print('Costs $parts messages');
```

### Send from the background

Nothing special to do in a background service. In an isolate of your own, connect it first:

```dart
final token = RootIsolateToken.instance!;
await Isolate.run(() async {
  BackgroundIsolateBinaryMessenger.ensureInitialized(token);
  await ReliableSms.send(to: number, text: text);
});
```

## 🧭 Everything in one place

| Call | What you get |
|---|---|
| `ReliableSms.send(to:, text:, sim:, timeout:)` | A `SentSms`, or an `SmsException` |
| `sms.delivery(timeout:)` | `delivered`, `failed` or `unknown` |
| `ReliableSms.simCards()` | The active cards: `name`, `carrier`, `slot`, `isDefault` |
| `ReliableSms.countParts(text)` | How many messages the text costs |
| `ReliableSms.canSend()` | `false` on a tablet without mobile service |

### Why a message was not sent

| `error.reason` | What it means |
|---|---|
| 🔒 `noPermission` | People have not allowed your app to send messages |
| 📵 `noService` | No mobile signal |
| ✈️ `airplaneMode` | The mobile radio is off |
| 🔢 `badNumber` | That is not a phone number |
| 📱 `noDefaultSim` | Two SIM cards, and none is chosen for messages |
| ⏳ `timedOut` | No answer in 30 seconds. **It may still go out**, so ask before you send it again |
| 🚦 `limitReached` | Your app sent too many messages in a short time |
| ⛔ `blocked` | The phone does not allow messages to this number |
| 🚫 `notSupported` | This device cannot send messages |
| ❔ `unknown` | Something else. `error.code` has Android's own number |

## ⚠️ Before you publish on Google Play

**Google Play allows `SEND_SMS` only in some apps.** Your app must be the phone's default SMS app, or fit one of
[Google's exceptions](https://support.google.com/googleplay/android-developer/answer/10208820), such as emergency
alerts, and pass a review. Apps that you hand out yourself, such as a company's own tools, are not affected.

If people can press Send themselves, you need no permission and no plugin like this. Open their SMS app with a
`sms:` link and [url_launcher](https://pub.dev/packages/url_launcher).

## ❓ Questions

**Does it work on iPhone?** No. Apple does not let apps send messages by themselves.

**Does "sent" mean somebody read it?** No, only that the network took it. SMS has no read receipts.

**Does it cost money?** Your plan's normal price applies to every part of every message.

**Which versions?** Android 7 or newer, and Flutter 3.44 or newer.

**Why is delivery always `unknown` for me?** Your network probably sends no reports. Reports are also lost when
your app is closed, and on the older CDMA networks.

## 🤝 Help out

Found a phone or a network that behaves differently? [Open an issue](https://github.com/HassamTalha/reliable_sms/issues)
with the phone, the country and `error.code`. Pull requests are welcome.

<details>
<summary>Run the tests</summary>

```bash
flutter test
```

The tests in `example/integration_test` send real messages, so use an emulator, where they do not leave your
computer. Tap **Allow** when the app asks.

```bash
cd example
flutter test integration_test/send_test.dart

adb shell cmd connectivity airplane-mode enable
flutter test integration_test/failure_test.dart
```

</details>

If it helped you, a 👍 on [pub.dev](https://pub.dev/packages/reliable_sms) helps others find it.

Made by [Hassam Talha](https://hassam-talha.web.app) for [Amaan](https://github.com/HassamTalha/Amaan-Women-Safety-App),
a free safety app, where "probably sent" is not good enough. [MIT licence](https://github.com/HassamTalha/reliable_sms/blob/main/LICENSE).
