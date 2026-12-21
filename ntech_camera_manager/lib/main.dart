import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:xml/xml.dart';

void main() => runApp(const NTechApp());

class NTechApp extends StatelessWidget {
  const NTechApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'N-TECH Camera Manager',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5B35A5)), useMaterial3: true),
    home: const DiscoveryPage(),
  );
}

class CameraDevice {
  final String endpoint;
  final String address;
  final String xaddrs;
  final String scopes;
  const CameraDevice({required this.endpoint, required this.address, required this.xaddrs, required this.scopes});
  String get name {
    final m = RegExp(r'name/([^/]+)').firstMatch(scopes);
    return m == null ? 'ONVIF device' : Uri.decodeComponent(m.group(1)!.replaceAll('_', ' '));
  }
}

class OnvifDiscovery {
  static final group = InternetAddress('239.255.255.250');
  static const port = 3702;

  Future<List<CameraDevice>> discover({Duration timeout = const Duration(seconds: 5)}) async {
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0, reuseAddress: true);
    final found = <String, CameraDevice>{};
    final id = 'uuid:${DateTime.now().microsecondsSinceEpoch}';
    final probe = '''<?xml version="1.0" encoding="UTF-8"?>
<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope"
 xmlns:a="http://schemas.xmlsoap.org/ws/2004/08/addressing"
 xmlns:d="http://schemas.xmlsoap.org/ws/2005/04/discovery"
 xmlns:dn="http://www.onvif.org/ver10/network/wsdl">
 <s:Header><a:MessageID>$id</a:MessageID><a:To>urn:schemas-xmlsoap-org:ws:2005:04:discovery</a:To><a:Action>http://schemas.xmlsoap.org/ws/2005/04/discovery/Probe</a:Action></s:Header>
 <s:Body><d:Probe><d:Types>dn:NetworkVideoTransmitter</d:Types></d:Probe></s:Body>
</s:Envelope>''';
    try {
      socket.joinMulticast(group);
      socket.multicastHops = 2;
      socket.send(probe.codeUnits, group, port);
      final done = Completer<void>();
      late StreamSubscription sub;
      sub = socket.listen((event) {
        if (event == RawSocketEvent.read) {
          Datagram? packet;
          while ((packet = socket.receive()) != null) {
            try {
              final xml = XmlDocument.parse(String.fromCharCodes(packet!.data));
              String textOf(String local) {
                final node = xml.descendants.whereType<XmlElement>().where((e) => e.name.local == local).firstOrNull;
                return node?.innerText.trim() ?? '';
              }
              final endpoint = textOf('Address');
              final xaddrs = textOf('XAddrs');
              final scopes = textOf('Scopes');
              final key = '$endpoint|$xaddrs';
              if (xaddrs.isNotEmpty) {
                found[key] = CameraDevice(endpoint: endpoint, address: packet!.address.address, xaddrs: xaddrs, scopes: scopes);
              }
            } catch (_) {
              // Ignore unrelated or malformed multicast traffic.
            }
          }
        }
      });
      await Future<void>.delayed(timeout);
      await sub.cancel();
      if (!done.isCompleted) done.complete();
      return found.values.toList();
    } finally {
      socket.close();
    }
  }
}

extension FirstOrNullExt<E> on Iterable<E> {
  E? get firstOrNull => isEmpty ? null : first;
}

class DiscoveryPage extends StatefulWidget {
  const DiscoveryPage({super.key});
  @override
  State<DiscoveryPage> createState() => _DiscoveryPageState();
}
class _DiscoveryPageState extends State<DiscoveryPage> {
  final discovery = OnvifDiscovery();
  List<CameraDevice> devices = [];
  bool scanning = false;
  String status = 'Ready to scan your local network';
  String? error;

  Future<void> scan() async {
    setState(() { scanning = true; status = 'Sending ONVIF discovery probe…'; error = null; devices = []; });
    try {
      final result = await discovery.discover();
      if (!mounted) return;
      setState(() {
        devices = result;
        status = result.isEmpty ? 'No ONVIF devices replied. Check Wi-Fi/LAN and camera ONVIF settings.' : 'Found ${result.length} ONVIF device(s)';
      });
    } on SocketException catch (e) {
      if (mounted) setState(() { error = e.message; status = 'Network scan failed'; });
    } catch (e) {
      if (mounted) setState(() { error = e.toString(); status = 'Scan failed'; });
    } finally {
      if (mounted) setState(() => scanning = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('N-TECH Camera Manager', style: TextStyle(fontWeight: FontWeight.bold)),
        Text('ONVIF Discovery • Android + Windows', style: TextStyle(fontSize: 11)),
      ]),
      actions: [IconButton(tooltip: 'About', onPressed: () => showAboutDialog(context: context, applicationName: 'N-TECH Camera Manager', applicationVersion: '1.0.0', children: const [Text('Local-network ONVIF discovery utility. Devices must be on the same LAN/VLAN and have ONVIF enabled.')]), icon: const Icon(Icons.info_outline))],
    ),
    body: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Network Discovery', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text('Searches the current LAN using ONVIF WS-Discovery multicast.'),
          const SizedBox(height: 14),
          FilledButton.icon(onPressed: scanning ? null : scan, icon: scanning ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.radar), label: Text(scanning ? 'Scanning…' : 'Scan for cameras')),
          const SizedBox(height: 10),
          Text(status, style: Theme.of(context).textTheme.bodySmall),
          if (error != null) Text(error!, style: const TextStyle(color: Colors.red)),
        ]))),
        const SizedBox(height: 8),
        Row(children: [Text('Devices (${devices.length})', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)), const Spacer(), TextButton.icon(onPressed: scanning ? null : scan, icon: const Icon(Icons.refresh), label: const Text('Refresh'))]),
        Expanded(child: devices.isEmpty
          ? const Center(child: Text('No devices yet\nTap “Scan for cameras” to begin.', textAlign: TextAlign.center))
          : ListView.separated(itemCount: devices.length, separatorBuilder: (_, __) => const SizedBox(height: 8), itemBuilder: (context, i) {
              final d = devices[i];
              return Card(child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.videocam)),
                title: Text(d.name),
                subtitle: Text('IP: ${d.address}\n${d.xaddrs}', maxLines: 3, overflow: TextOverflow.ellipsis),
                isThreeLine: true,
                trailing: const Icon(Icons.chevron_right),
                onTap: () => showModalBottomSheet(context: context, showDragHandle: true, builder: (_) => SafeArea(child: Padding(padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.name, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  SelectableText('IP address: ${d.address}\nEndpoint: ${d.endpoint}\nONVIF service: ${d.xaddrs}\nScopes: ${d.scopes.isEmpty ? "Not supplied" : d.scopes}'),
                  const SizedBox(height: 12),
                  const Text('Next step: add authenticated device login and stream preview in a later build.'),
                ])))),
              ));
            })),
        const Divider(),
        const Text('N-TECH IT SOLUTION • CCTV & Automation', textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: Colors.grey)),
      ]),
    ),
  );
}
