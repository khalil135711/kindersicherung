import 'package:flutter/material.dart';
import '../api.dart';
import 'parent_screen.dart';
import 'child_screen.dart';

class RoleScreen extends StatefulWidget {
  const RoleScreen({super.key});
  @override
  State<RoleScreen> createState() => _RoleScreenState();
}

class _RoleScreenState extends State<RoleScreen> {
  final _server = TextEditingController(text: Api.server);
  bool _busy = false;

  void _err(Object e) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));

  Future<void> _parent() async {
    setState(() => _busy = true);
    try {
      Api.server = _server.text;
      final r = await Api.createFamily();
      Api.role = 'parent';
      Api.token = r['parent_token'];
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => ParentScreen(firstCode: r['pair_code'])));
    } catch (e) {
      _err(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _child() {
    Api.server = _server.text;
    Navigator.push(context, MaterialPageRoute(builder: (_) => const ChildPairScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Icon(Icons.family_restroom, size: 72, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text('KinderSicherung', textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 4),
            const Text('Transparent supervision: the child always knows.', textAlign: TextAlign.center),
            const SizedBox(height: 32),
            TextField(
              controller: _server,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'Server URL', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
                onPressed: _busy ? null : _parent, icon: const Icon(Icons.shield), label: const Text("I'm a parent (new family)")),
            const SizedBox(height: 12),
            OutlinedButton.icon(
                onPressed: _busy ? null : _child, icon: const Icon(Icons.child_care), label: const Text('This is the child\'s phone')),
          ]),
        ),
      ),
    );
  }
}
