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
    home: const SendScreen(),
  );
}

class SendScreen extends StatefulWidget {
  const SendScreen({super.key});

  @override
  State<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends State<SendScreen> {
  final _to = TextEditingController();
  final _text = TextEditingController(text: 'Hello from reliable_sms');
  final _log = <(IconData, String)>[];
  List<SimCard> _cards = [];
  SimCard? _card;
  int _parts = 1;
  bool _sending = false;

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

  void _say(IconData icon, String text) {
    if (mounted) setState(() => _log.add((icon, text)));
  }

  /// Reading the SIM cards needs another permission, so only ask people who
  /// want to choose one.
  Future<void> _chooseSim() async {
    if (!await Permission.phone.request().isGranted) return;
    final cards = await ReliableSms.simCards();
    if (mounted) setState(() => _cards = cards);
  }

  Future<void> _send() async {
    setState(() {
      _log.clear();
      _sending = true;
    });
    await Permission.sms.request();
    try {
      final sms = await ReliableSms.send(
        to: _to.text,
        text: _text.text,
        sim: _card,
      );
      _say(Icons.check, 'Sent. The network has it.');
      if (mounted) setState(() => _sending = false);
      _say(switch (await sms.delivery()) {
        SmsDelivery.delivered => Icons.done_all,
        SmsDelivery.failed => Icons.error_outline,
        SmsDelivery.unknown => Icons.help_outline,
      }, 'Delivery: ${(await sms.delivery(timeout: Duration.zero)).name}');
    } on SmsException catch (error) {
      _say(Icons.error_outline, switch (error.reason) {
        SmsFailure.noPermission => 'Allow messages in the settings first.',
        SmsFailure.noService => 'No signal. Try again outside.',
        SmsFailure.airplaneMode => 'Switch airplane mode off.',
        SmsFailure.timedOut => 'No answer yet. It may still go out.',
        _ => 'Not sent: ${error.reason.name}',
      });
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('reliable_sms')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        TextField(
          controller: _to,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Phone number',
            border: OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _text,
          minLines: 2,
          maxLines: 6,
          decoration: InputDecoration(
            labelText: 'Message',
            helperText: _parts == 1 ? '1 message' : 'Costs $_parts messages',
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        if (_cards.isEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: _chooseSim,
              child: const Text('Choose a SIM card'),
            ),
          )
        else
          RadioGroup<SimCard>(
            groupValue: _card,
            onChanged: (card) => setState(() => _card = card),
            child: Column(
              children: [
                for (final card in _cards)
                  RadioListTile(
                    value: card,
                    title: Text(card.name),
                    subtitle: Text('SIM ${card.slot + 1}, ${card.carrier}'),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _sending || _to.text.isEmpty || _parts == 0 ? null : _send,
          child: Text(_sending ? 'Sending...' : 'Send'),
        ),
        const SizedBox(height: 16),
        for (final (icon, text) in _log)
          ListTile(leading: Icon(icon), title: Text(text)),
      ],
    ),
  );
}
