import 'package:flutter/material.dart';
import '../api.dart';

class DeviceDetailScreen extends StatefulWidget {
  final int id;
  final String name;
  const DeviceDetailScreen({super.key, required this.id, required this.name});
  @override
  State<DeviceDetailScreen> createState() => _DeviceDetailScreenState();
}

class _DeviceDetailScreenState extends State<DeviceDetailScreen> {
  Map? _data;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await Api.device(widget.id);
      if (mounted) setState(() { _data = d; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.name),
          actions: [
            IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
            IconButton(
              icon: const Icon(Icons.link_off),
              tooltip: 'Remove device',
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('Remove device?'),
                    content: const Text('Supervision ends and all stored data of this device is deleted.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
                    ],
                  ),
                );
                if (ok == true) {
                  await Api.removeDevice(widget.id);
                  if (context.mounted) Navigator.pop(context);
                }
              },
            ),
          ],
          bottom: const TabBar(tabs: [Tab(text: 'Apps'), Tab(text: 'Screen time'), Tab(text: 'Changes')]),
        ),
        body: _error != null
            ? Center(child: Text(_error!))
            : _data == null
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(children: [_apps(), _usage(), _events()]),
      ),
    );
  }

  Widget _apps() {
    final apps = (_data!['apps'] as List).where((a) => '${a['name']}'.toLowerCase().contains(_query.toLowerCase())).toList()
      ..sort((a, b) => '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase()));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Search apps', border: OutlineInputBorder()),
          onChanged: (v) => setState(() => _query = v),
        ),
      ),
      Expanded(
        child: apps.isEmpty
            ? const Center(child: Text('No data yet. The child phone has to sync first.'))
            : ListView.builder(
                itemCount: apps.length,
                itemBuilder: (_, i) => ListTile(
                  leading: const Icon(Icons.apps),
                  title: Text(apps[i]['name']),
                  subtitle: Text(apps[i]['package'], style: const TextStyle(fontSize: 12)),
                ),
              ),
      ),
    ]);
  }

  Widget _usage() {
    final names = {for (final a in _data!['apps'] as List) a['package']: a['name']};
    final usage = List<Map>.from(_data!['usage'])..sort((a, b) => (b['minutes'] as int).compareTo(a['minutes'] as int));
    final total = usage.fold<int>(0, (s, u) => s + (u['minutes'] as int));
    if (usage.isEmpty) {
      return const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('No usage data. The child must grant "Usage access" on the child phone.', textAlign: TextAlign.center)));
    }
    final maxMin = (usage.first['minutes'] as int).clamp(1, 100000);
    return ListView(children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: Text('Today: ${total ~/ 60} h ${total % 60} min', style: Theme.of(context).textTheme.titleLarge),
      ),
      for (final u in usage.where((u) => (u['minutes'] as int) > 0))
        ListTile(
          title: Text(names[u['package']] ?? u['package']),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: LinearProgressIndicator(value: (u['minutes'] as int) / maxMin, minHeight: 8, borderRadius: BorderRadius.circular(4)),
          ),
          trailing: Text('${u['minutes']} min'),
        ),
    ]);
  }

  Widget _events() {
    final events = _data!['events'] as List;
    if (events.isEmpty) return const Center(child: Text('No installed/removed apps detected yet.'));
    return ListView(children: [
      for (final e in events)
        ListTile(
          leading: Icon(e['kind'] == 'installed' ? Icons.add_circle : Icons.remove_circle,
              color: e['kind'] == 'installed' ? Colors.green : Colors.redAccent),
          title: Text('${e['name']} ${e['kind']}'),
          subtitle: Text(DateTime.fromMillisecondsSinceEpoch(((e['ts'] as num) * 1000).round()).toString().substring(0, 16)),
        ),
    ]);
  }
}
