import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/family_service.dart';
import '../services/location_service.dart';
import '../services/models.dart';
import '../services/notification_service.dart';

class SetupScreen extends StatefulWidget {
  final VoidCallback onDone;
  const SetupScreen({super.key, required this.onDone});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  Role? _role;
  bool _join = true;
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _family = TextEditingController(text: 'Familie');
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Bitte einen Namen eingeben.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final fs = FamilyService.instance;
    try {
      if (_join) {
        await fs.joinFamily(
          code: _code.text,
          name: _name.text.trim(),
          phone: _phone.text.trim(),
          role: _role!,
        );
      } else {
        final code = await fs.createFamily(
          familyName: _family.text.trim(),
          name: _name.text.trim(),
          phone: _phone.text.trim(),
          role: _role!,
        );
        if (mounted) {
          await showDialog<void>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('Familie angelegt'),
              content: Text(
                'Beitritts-Code für die anderen:\n\n$code\n\n'
                'Du findest ihn später auch in den Einstellungen.',
                style: const TextStyle(fontSize: 20),
              ),
              actions: [
                FilledButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('OK')),
              ],
            ),
          );
        }
      }
      if (!kIsWeb) {
        await requestAndroidPermissions(traveler: _role == Role.traveler);
      }
      if (_role == Role.traveler) await LocationService.ensurePermission();
      widget.onDone();
    } catch (e) {
      setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _roleButton(Role r, String emoji, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: SizedBox(
          height: 110,
          child: FilledButton.tonal(
            onPressed: () => setState(() => _role = r),
            child: Text('$emoji  $text',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 24)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Einrichten')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: _role == null
              ? [
                  const Text('Wer benutzt dieses Handy?',
                      style: TextStyle(fontSize: 24)),
                  const SizedBox(height: 16),
                  _roleButton(Role.traveler, '👵', 'Ich bin unterwegs\n(Mama)'),
                  _roleButton(Role.child, '👨‍👩‍👦', 'Ich passe auf\n(Kinder)'),
                ]
              : [
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: true, label: Text('Beitreten')),
                      ButtonSegment(value: false, label: Text('Neu anlegen')),
                    ],
                    selected: {_join},
                    onSelectionChanged: (s) => setState(() => _join = s.first),
                  ),
                  const SizedBox(height: 16),
                  if (_join)
                    TextField(
                      controller: _code,
                      textCapitalization: TextCapitalization.characters,
                      decoration: const InputDecoration(
                          labelText: 'Familien-Code (6 Zeichen)',
                          border: OutlineInputBorder()),
                    )
                  else
                    TextField(
                      controller: _family,
                      decoration: const InputDecoration(
                          labelText: 'Name der Familie',
                          border: OutlineInputBorder()),
                    ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _name,
                    decoration: InputDecoration(
                        labelText: _role == Role.traveler
                            ? 'Name (z. B. Mama)'
                            : 'Dein Vorname',
                        border: const OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                        labelText: 'Telefonnummer (zum Anrufen)',
                        hintText: '+43 664 ...',
                        border: OutlineInputBorder()),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!,
                        style: const TextStyle(color: Colors.red, fontSize: 18)),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 60,
                    child: FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const CircularProgressIndicator()
                          : Text(_join ? 'Beitreten' : 'Familie anlegen',
                              style: const TextStyle(fontSize: 20)),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _role = null),
                    child: const Text('Zurück'),
                  ),
                ],
        ),
      ),
    );
  }
}
