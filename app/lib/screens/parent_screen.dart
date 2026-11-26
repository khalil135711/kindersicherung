import 'package:flutter/material.dart';
import '../api.dart';
import 'device_detail_screen.dart';
import 'role_screen.dart';

class ParentScreen extends StatefulWidget {
  final String? firstCode;
  const ParentScreen({super.key, this.firstCode});
  @override
  State<ParentScreen> createState() => _ParentScreenState();
}

class _ParentScreenState extends State<ParentScreen> {
  List _devices = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.firstCode != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showCode(widget.firstCode!));
    }
  }

  Future<void> _load() async {
    setState(() { _loading = true; _error = null; });
    try {
      _devices = await Api.devices();
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _showCode(String code) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Pair code'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          SelectableText(code, style: const TextStyle(fontSize: 34, letterSpacing: 4, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          const Text("Enter this code on your child's phone (valid 15 min). The child has to confirm the supervision itself."),
        ]),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
      ),
    );
  }

  Future<void> _newCode() async {
    try {
      final r = await Api.newPairCode();
      if (mounted) _showCode(r['pair_code']);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  String _ago(num? ts) {
    if (ts == null) return 'never synced';
    final d = DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch((ts * 1000).round()));
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes} min ago';
    if (d.inDays < 1) return '${d.inHours} h ago';
    return '${d.inDays} d ago';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My children'), actions: [
        IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        IconButton(
          icon: const Icon(Icons.logout),
          tooltip: 'Sign out on this phone',
          onPressed: () async {
            await Api.logout();
            if (!context.mounted) return;
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const RoleScreen()));
          },
        ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: _newCode, icon: const Icon(Icons.add), label: const Text('Add device')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : _devices.isEmpty
                  ? const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No devices yet. Tap "Add device" and enter the code on your child\'s phone.', textAlign: TextAlign.center)))
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView(
                        children: [
                          for (final d in _devices)
                            ListTile(
                              leading: const CircleAvatar(child: Icon(Icons.smartphone)),
                              title: Text(d['name']),
                              subtitle: Text('${d['app_count']} apps · ${_ago(d['last_sync'])}'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () async {
                                await Navigator.push(context, MaterialPageRoute(builder: (_) => DeviceDetailScreen(id: d['id'], name: d['name'])));
                                _load();
                              },
                            ),
                        ],
                      ),
                    ),
    );
  }
}
