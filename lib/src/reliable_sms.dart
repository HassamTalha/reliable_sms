import 'package:flutter/services.dart';

const _channel = MethodChannel('com.hassamtalha.reliable_sms');

/// Sends text messages on Android. Works in a background service and in a
/// background isolate too, because it needs no screen.
abstract final class ReliableSms {
  /// Whether this device can send text messages at all. A tablet often cannot.
  static Future<bool> canSend() async =>
      await _channel.invokeMethod<bool>('canSend') ?? false;

  /// How many messages your phone plan will charge for [text].
  ///
  /// One emoji or accent can turn one message into two, because the text then
  /// needs another alphabet with fewer characters per message.
  static Future<int> countParts(String text) async => text.isEmpty
      ? 0
      : (await _channel.invokeMethod<int>('countParts', {'text': text}))!;

  /// The SIM cards that are switched on, to let people choose one.
  ///
  /// Your app has to declare and ask for `READ_PHONE_STATE`. Without it this
  /// throws [SmsFailure.noPermission].
  static Future<List<SimCard>> simCards() async {
    final cards = await _guard(
      () => _channel.invokeListMethod<Map<Object?, Object?>>('simCards'),
    );
    return [for (final card in cards!) SimCard._(card)];
  }

  /// Sends [text] to the phone number [to].
  ///
  /// Completes when the phone has handed every part of the message to the
  /// network. Throws an [SmsException] when it could not.
  ///
  /// Uses the SIM card people chose for messages in their phone settings,
  /// unless you pass one of [simCards] as [sim].
  ///
  /// After [timeout] this gives up waiting and throws [SmsFailure.timedOut].
  /// The phone may still send the message later, so do not send it again
  /// without asking.
  static Future<SentSms> send({
    required String to,
    required String text,
    SimCard? sim,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    if (!RegExp(r'\d').hasMatch(to)) {
      throw const SmsException(SmsFailure.badNumber);
    }
    if (text.isEmpty) throw ArgumentError.value(text, 'text', 'is empty');
    final id = await _guard(
      () => _channel.invokeMethod<int>('send', {
        'to': to,
        'text': text,
        'sim': sim?.id,
        'timeout': timeout.inMilliseconds,
      }),
    );
    return SentSms._(id!);
  }
}

/// A message that has left the phone.
class SentSms {
  const SentSms._(this._id);

  final int _id;

  /// Waits for the network to say whether the message reached the other phone.
  ///
  /// Many networks never report this, and a phone that is off reports late. So
  /// [SmsDelivery.unknown] after [timeout] is normal and does not mean that
  /// something went wrong. You can call this again to keep waiting.
  ///
  /// Reports are lost when your app is closed.
  Future<SmsDelivery> delivery({
    Duration timeout = const Duration(minutes: 1),
  }) async {
    final state = await _channel.invokeMethod<String>('delivery', {
      'id': _id,
      'timeout': timeout.inMilliseconds,
    });
    return SmsDelivery.values.asNameMap()[state] ?? SmsDelivery.unknown;
  }
}

/// What the network says about a message that was sent.
enum SmsDelivery {
  /// It reached the other phone.
  delivered,

  /// The network gave up.
  failed,

  /// No report came.
  unknown,
}

/// A SIM card, or an eSIM, in this phone.
class SimCard {
  SimCard._(Map<Object?, Object?> card)
    : id = card['id']! as int,
      slot = card['slot']! as int,
      name = card['name']! as String,
      carrier = card['carrier']! as String,
      isDefault = card['isDefault']! as bool;

  /// Android's number for this card. It changes when the card is replaced.
  final int id;

  /// Where the card sits, counted from 0.
  final int slot;

  /// The name people gave the card in their settings.
  final String name;

  /// The mobile network, such as "Telstra".
  final String carrier;

  /// Whether messages go out through this card when you do not choose one.
  final bool isDefault;

  @override
  String toString() => 'SimCard($id, slot $slot, $name, $carrier)';
}

/// Why a message did not leave the phone.
enum SmsFailure {
  /// Your app has not been given the permission.
  noPermission,

  /// The phone number is not a number.
  badNumber,

  /// This device cannot send messages.
  notSupported,

  /// There is no mobile signal.
  noService,

  /// The mobile radio is off, usually because of airplane mode.
  airplaneMode,

  /// There are two SIM cards and none is chosen for messages.
  noDefaultSim,

  /// Your app sent too many messages in a short time.
  limitReached,

  /// The phone does not allow messages to this number.
  blocked,

  /// The phone did not answer in time. The message may still go out.
  timedOut,

  /// Something else. See [SmsException.code].
  unknown,
}

/// Thrown when a message did not leave the phone.
class SmsException implements Exception {
  /// Creates one, for example for a test of your own code.
  const SmsException(this.reason, {this.code, this.details});

  /// What went wrong.
  final SmsFailure reason;

  /// Android's own result code from `SmsManager`, when there is one.
  final int? code;

  /// What Android said about it, when it said something.
  final String? details;

  @override
  String toString() => [
    'SmsException: ${reason.name}',
    if (code != null) 'Android code $code',
    ?details,
  ].join(', ');
}

Future<T> _guard<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on PlatformException catch (error) {
    throw SmsException(
      SmsFailure.values.asNameMap()[error.code] ?? SmsFailure.unknown,
      code: error.details as int?,
      details: error.message,
    );
  }
}
