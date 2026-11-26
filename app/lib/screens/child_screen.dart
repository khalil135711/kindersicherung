import 'package:flutter/material.dart';
import '../api.dart';
import '../native.dart';
import 'role_screen.dart';

/// Step 1 on the child phone: explain, get consent, pair.
class ChildPairScreen extends StatefulWidget {
  const ChildPairScreen({super.key});
  @override
  State<ChildPairScreen> createState() => _ChildPairScreenState();
}

class _ChildPairScreenState extends State<ChildPairScreen> {
  final _code = TextEditingController();
  final _name = TextEditingController();
  bool _agree = false, _busy = false;

  Future<void> _pair() async {
    setState(() => _busy = true);
    try {
      final r = await Api.pair(_code.text, _name.text.trim());
      Api.role = 'child';
      Api.token = r['device_token'];
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const ChildScreen()), (_) => false);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _agree && _code.text.length == 8 && _name.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppBar(title: const Text('Connect with parents')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Text('What your parents will see', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        const Text('• Which apps are installed on this phone\n'
            '• How long you used each app today\n'
            '• When an app is installed or removed\n\n'
            'They will NOT see messages, photos, passwords or your browsing.\n'
            'A notification on this phone shows that supervision is active. '
            'You can end it at any time inside this app.'),
        const SizedBox(height: 20),
        TextField(controller: _code, textCapitalization: TextCapitalization.characters, maxLength: 8,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Pair code from parent', border: OutlineInputBorder())),
        const SizedBox(height: 8),
        TextField(controller: _name, maxLength: 60, onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Device name (e.g. "Lina\'s phone")', border: OutlineInputBorder())),
        CheckboxListTile(
          value: _agree,
          onChanged: (v) => setState(() => _agree = v ?? false),
          title: const Text('I understand what is shared and agree.'),
          controlAffinity: ListTileControlAffinity.leading,
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: ready && !_busy ? _pair : null, child: const Text('Connect')),
      ]),
    );
  }
}

/// Step 2: status screen with sync + unpair.
class ChildScreen extends StatefulWidget {
  const ChildScreen({super.key});
  @override
  State<ChildScreen> createState() => _ChildScreenState();
}

class _ChildScreenState extends State<ChildScreen> with WidgetsBindingObserver {
  bool _usageOk = false, _syncing = false;
  String _status = 'Not synced yet';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Native.showSupervisionNotice(true);
    _check().then((_) => _sync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _check().then((_) => _sync());
  }

  Future<void> _check() async {
    final ok = await Native.hasUsageAccess();
    if (mounted) setState(() => _usageOk = ok);
  }

  Future<void> _sync() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      final apps = await Native.installedApps();
      final usage = _usageOk ? await Native.usageToday() : <Map<String, dynamic>>[];
      await Api.report(apps, usage);
      _status = 'Last sync: ${TimeOfDay.now().format(context)} · ${apps.length} apps';
    } catch (e) {
      _status = 'Sync failed: $e';
    }
    if (mounted) setState(() => _syncing = false);
  }

  Future<void> _end() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('End supervision?'),
        content: const Text('This phone will be removed from your parents\' list. They will see that the device is gone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('End')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.unpairSelf();
    } catch (_) {}
    await Native.showSupervisionNotice(false);
    await Api.logout();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (_) => const RoleScreen()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Supervision active')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        Card(child: ListTile(leading: const Icon(Icons.verified_user), title: const Text('Your parents can see your app list and screen time.'), subtitle: Text(_status))),
        const SizedBox(height: 8),
        Card(
          child: ListTile(
            leading: Icon(_usageOk ? Icons.check_circle : Icons.warning_amber, color: _usageOk ? Colors.green : Colors.orange),
            title: Text(_usageOk ? 'Usage access granted' : 'Usage access missing'),
            subtitle: const Text('Needed for screen-time per app.'),
            trailing: _usageOk ? null : TextButton(onPressed: Native.openUsageSettings, child: const Text('Grant')),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(onPressed: _syncing ? null : _sync, icon: const Icon(Icons.sync), label: Text(_syncing ? 'Syncing…' : 'Sync now')),
        const SizedBox(height: 12),
        OutlinedButton.icon(onPressed: _end, icon: const Icon(Icons.link_off), label: const Text('End supervision')),
      ]),
    );
  }
}
