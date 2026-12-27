import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:reliable_sms/reliable_sms.dart';

void main() => runApp(const ExampleApp());

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'reliable_sms',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorSchemeSeed: const Color(0xFF17734A)),
    home: const ChatScreen(),
  );
}

/// One message on screen, and what we know about it.
class Message {
  Message(this.text);

  final String text;
  Status status = Status.sending;
  String note = 'Sending';
}

enum Status {
  sending(Icons.schedule),
  sent(Icons.check),
  delivered(Icons.done_all),
  failed(Icons.error_outline);

  const Status(this.icon);
  final IconData icon;
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _to = TextEditingController();
  final _text = TextEditingController();
  final _messages = <Message>[];
  SimCard? _sim;
  int _parts = 0;

  @override
  void initState() {
    super.initState();
    _text.addListener(_count);
  }

  @override
  void dispose() {
    _to.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _count() async {
    final parts = await ReliableSms.countParts(_text.text);
    if (mounted) setState(() => _parts = parts);
  }

  Future<void> _send(Message message) async {
    void show(Status status, String note) {
      if (!mounted) return;
      setState(() {
        message
          ..status = status
          ..note = note;
      });
    }

    show(Status.sending, 'Sending');
    await Permission.sms.request();
    try {
      final sms = await ReliableSms.send(
        to: _to.text,
        text: message.text,
        sim: _sim,
      );
      show(Status.sent, 'Sent');
      switch (await sms.delivery()) {
        case SmsDelivery.delivered:
          show(Status.delivered, 'Delivered');
        case SmsDelivery.failed:
          show(Status.failed, 'The network could not deliver it');
        case SmsDelivery.unknown:
          show(Status.sent, 'Sent. The network gave no delivery report');
      }
    } on SmsException catch (error) {
      show(Status.failed, switch (error.reason) {
        SmsFailure.noPermission => 'Allow messages in the settings',
        SmsFailure.badNumber => 'Check the phone number',
        SmsFailure.noService => 'No signal',
        SmsFailure.airplaneMode => 'Airplane mode is on',
        SmsFailure.timedOut => 'No answer yet. It may still go out',
        _ => 'Not sent: ${error.reason.name}',
      });
    }
  }

  void _add() {
    final message = Message(_text.text);
    setState(() => _messages.insert(0, message));
    _text.clear();
    _send(message);
  }

  /// Reading the SIM cards needs another permission, so only ask people who
  /// want to choose one.
  Future<void> _chooseSim() async {
    if (!await Permission.phone.request().isGranted) return;
    final cards = await ReliableSms.simCards();
    if (!mounted) return;
    final card = await showModalBottomSheet<SimCard>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final card in cards)
              ListTile(
                leading: const Icon(Icons.sim_card_outlined),
                title: Text(card.name),
                subtitle: Text('SIM ${card.slot + 1}, ${card.carrier}'),
                onTap: () => Navigator.pop(context, card),
              ),
          ],
        ),
      ),
    );
    if (card != null) setState(() => _sim = card);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: TextField(
        controller: _to,
        keyboardType: TextInputType.phone,
        style: Theme.of(context).textTheme.titleLarge,
        decoration: const InputDecoration(
          hintText: 'Phone number',
          border: InputBorder.none,
        ),
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        IconButton(
          tooltip: 'Choose a SIM card',
          icon: Icon(_sim == null ? Icons.sim_card_outlined : Icons.sim_card),
          onPressed: _chooseSim,
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: ListView.builder(
              reverse: true,
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (context, index) => Bubble(
                message: _messages[index],
                onRetry: () => _send(_messages[index]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _text,
                    minLines: 1,
                    maxLines: 5,
                    decoration: InputDecoration(
                      hintText: 'Message',
                      helperText: switch (_parts) {
                        0 => ' ',
                        1 => 'Costs 1 message',
                        _ => 'Costs $_parts messages',
                      },
                      filled: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(28),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Send',
                  iconSize: 26,
                  padding: const EdgeInsets.all(15),
                  icon: const Icon(Icons.arrow_upward),
                  onPressed: _to.text.isEmpty || _parts == 0 ? null : _add,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class Bubble extends StatelessWidget {
  const Bubble({required this.message, required this.onRetry, super.key});

  final Message message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final failed = message.status == Status.failed;
    final (background, ink) = failed
        ? (colors.errorContainer, colors.onErrorContainer)
        : (colors.primaryContainer, colors.onPrimaryContainer);
    return Padding(
      padding: const EdgeInsets.only(left: 48, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
            decoration: BoxDecoration(
              color: background,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(22),
                bottom: Radius.circular(22),
              ).copyWith(bottomRight: const Radius.circular(6)),
            ),
            child: Text(
              message.text,
              style: TextStyle(color: ink, fontSize: 17),
            ),
          ),
          const SizedBox(height: 5),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Row(
              key: ValueKey(message.note),
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  message.status.icon,
                  size: 18,
                  color: failed ? colors.error : colors.primary,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    message.note,
                    style: TextStyle(
                      color: failed ? colors.error : colors.onSurfaceVariant,
                    ),
                  ),
                ),
                if (failed)
                  TextButton(
                    onPressed: onRetry,
                    child: const Text('Try again'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
