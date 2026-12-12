import 'package:flutter/material.dart';

import '../app_state.dart';
import '../web/server.dart';
import '../widgets.dart';

/// Settings › Web access: turns the app's web server on or off and shows
/// the address and PIN to use on the computer.
class WebScreen extends StatefulWidget {
  const WebScreen({super.key});

  @override
  State<WebScreen> createState() => _WebScreenState();
}

class _WebScreenState extends State<WebScreen> {
  List<String> _urls = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WebServer.running.addListener(_refresh);
    _refresh();
  }

  @override
  void dispose() {
    WebServer.running.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _refresh() async {
    final u = await WebServer.urls();
    if (mounted) setState(() => _urls = u);
  }

  Future<void> _toggle(bool on) async {
    setState(() => _busy = true);
    try {
      on ? await WebServer.start() : await WebServer.stop();
    } catch (e) {
      if (mounted) toast(context, '${tr('web_error')}: $e');
    }
    if (mounted) setState(() => _busy = false);
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final on = WebServer.running.value;
    final cs = Theme.of(context).colorScheme;
    final big = Theme.of(context).textTheme.headlineSmall?.copyWith(color: cs.primary, fontWeight: FontWeight.w700);
    return Scaffold(
      appBar: BlueBar(title: Text(tr('web'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(tr('web_hint')),
        const SizedBox(height: 12),
        Card(
          color: on ? Colors.green.shade50 : cs.surfaceContainerHighest,
          child: SwitchListTile(
            value: on,
            onChanged: _busy ? null : _toggle,
            secondary: Icon(on ? Icons.wifi_tethering_rounded : Icons.wifi_tethering_off_rounded,
                color: on ? Colors.green.shade700 : null),
            title: Text(tr('web')),
            subtitle: Text(tr(on ? 'web_on' : 'web_off')),
          ),
        ),
        if (on) ...[
          const SizedBox(height: 12),
          if (_urls.isEmpty)
            Card(child: ListTile(leading: const Icon(Icons.wifi_off_rounded), title: Text(tr('web_no_wifi')))),
          if (_urls.isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('web_open')),
                  const SizedBox(height: 8),
                  for (final u in _urls)
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: SelectableText(u, style: big),
                    ),
                  const SizedBox(height: 16),
                  Text(tr('web_pin')),
                  const SizedBox(height: 4),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: SelectableText(WebServer.pin, style: big?.copyWith(letterSpacing: 6)),
                  ),
                ]),
              ),
            ),
          const SizedBox(height: 12),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.info_outline_rounded, size: 18, color: cs.outline),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('web_keep_open'), style: TextStyle(color: cs.outline))),
          ]),
        ],
      ]),
    );
  }
}
