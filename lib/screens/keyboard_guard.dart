import 'package:flutter/material.dart';

/// Schutz gegen einen hängenden Tastatur-Abstand.
///
/// Manche Android-Handys (z. B. Samsung) melden nach dem Schließen der Tastatur
/// weiter deren Höhe. Dann endet jede Seite dort, wo die Tastatur war
/// (Listen abgeschnitten, Knöpfe in der Mitte). Die Tastatur gibt es nur,
/// solange ein Eingabefeld den Fokus hat – sonst wird der Abstand ignoriert.
class KeyboardGuard extends StatefulWidget {
  final Widget child;
  const KeyboardGuard({super.key, required this.child});

  /// Hat gerade ein Eingabefeld den Fokus?
  static bool typing() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null || !ctx.mounted) return false;
    if (ctx.widget is EditableText) return true;
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  @override
  State<KeyboardGuard> createState() => _KeyboardGuardState();
}

class _KeyboardGuardState extends State<KeyboardGuard> {
  bool _typing = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_focus);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focus);
    super.dispose();
  }

  void _focus() {
    final t = KeyboardGuard.typing();
    if (t != _typing && mounted) setState(() => _typing = t);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (_typing || mq.viewInsets.bottom == 0) return widget.child;
    return MediaQuery(data: mq.copyWith(viewInsets: mq.viewInsets.copyWith(bottom: 0)), child: widget.child);
  }
}
