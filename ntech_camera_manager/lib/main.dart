import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:xml/xml.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  runApp(const NTechApp());
}

class NTechApp extends StatelessWidget {
  const NTechApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'N-TECH Camera Manager',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF56358C)), useMaterial3: true),
    home: const DiscoveryPage(),
  );
}

class CameraDevice {
  final String endpoint, address, xaddrs, scopes;
  const CameraDevice({required this.endpoint, required this.address, required this.xaddrs, required this.scopes});
  String get name {
    final m = RegExp(r'name/([^/]+)').firstMatch(scopes);
    return m == null ? 'ONVIF device' : Uri.decodeComponent(m.group(1)!.replaceAll('_', ' '));
  }
}
extension FirstOrNullExt<E> on Iterable<E> { E? get firstOrNull => isEmpty ? null : first; }

class OnvifDiscovery {
  static final group = InternetAddress('239.255.255.250');
  static const port = 3702;
  Future<List<CameraDevice>> discover({Duration timeout = const Duration(seconds: 5)}) async {
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0, reuseAddress: true);
    final found = <String, CameraDevice>{};
    final probe = '''<?xml version="1.0" encoding="UTF-8"?>
<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope" xmlns:a="http://schemas.xmlsoap.org/ws/2004/08/addressing" xmlns:d="http://schemas.xmlsoap.org/ws/2005/04/discovery" xmlns:dn="http://www.onvif.org/ver10/network/wsdl">
<s:Header><a:MessageID>uuid:${DateTime.now().microsecondsSinceEpoch}</a:MessageID><a:To>urn:schemas-xmlsoap-org:ws:2005:04:discovery</a:To><a:Action>http://schemas.xmlsoap.org/ws/2005/04/discovery/Probe</a:Action></s:Header>
<s:Body><d:Probe><d:Types>dn:NetworkVideoTransmitter</d:Types></d:Probe></s:Body></s:Envelope>''';
    try {
      socket.joinMulticast(group);
      socket.multicastHops = 2;
      socket.send(probe.codeUnits, group, port);
      final sub = socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        Datagram? packet;
        while ((packet = socket.receive()) != null) {
          try {
            final xml = XmlDocument.parse(String.fromCharCodes(packet!.data));
            String get(String local) => xml.descendants.whereType<XmlElement>().where((e) => e.name.local == local).firstOrNull?.innerText.trim() ?? '';
            final endpoint = get('Address'), xaddrs = get('XAddrs'), scopes = get('Scopes');
            if (xaddrs.isNotEmpty) found['$endpoint|$xaddrs'] = CameraDevice(endpoint: endpoint, address: packet!.address.address, xaddrs: xaddrs, scopes: scopes);
          } catch (_) {}
        }
      });
      await Future<void>.delayed(timeout);
      await sub.cancel();
      return found.values.toList();
    } finally { socket.close(); }
  }
}

class DiscoveryPage extends StatefulWidget {
  const DiscoveryPage({super.key});
  @override State<DiscoveryPage> createState() => _DiscoveryPageState();
}
class _DiscoveryPageState extends State<DiscoveryPage> {
  final discovery = OnvifDiscovery();
  final ip = TextEditingController();
  final port = TextEditingController(text: '554');
  final username = TextEditingController();
  final password = TextEditingController();
  final path = TextEditingController(text: '/Streaming/Channels/101');
  List<CameraDevice> devices = [];
  bool scanning = false, obscure = true;
  String status = 'Ready to scan your local network';
  @override void dispose() { ip.dispose(); port.dispose(); username.dispose(); password.dispose(); path.dispose(); super.dispose(); }

  Future<void> scan() async {
    setState(() { scanning = true; status = 'Searching for ONVIF devices…'; devices = []; });
    try {
      final result = await discovery.discover();
      if (!mounted) return;
      setState(() { devices = result; status = result.isEmpty ? 'No ONVIF devices replied. Check same LAN/VLAN and ONVIF settings.' : 'Found ${result.length} ONVIF device(s)'; });
      if (result.isNotEmpty && ip.text.isEmpty) ip.text = result.first.address;
    } catch (e) { if (mounted) setState(() => status = 'Scan error: $e'); }
    finally { if (mounted) setState(() => scanning = false); }
  }

  String buildRtspUrl() {
    final host = ip.text.trim();
    final p = int.tryParse(port.text.trim()) ?? 554;
    final user = Uri.encodeComponent(username.text);
    final pass = Uri.encodeComponent(password.text);
    final auth = username.text.isEmpty ? '' : '$user:$pass@';
    final suffix = path.text.startsWith('/') ? path.text : '/${path.text}';
    return 'rtsp://$auth$host:$p$suffix';
  }
  void openViewer() {
    if (ip.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter the camera IP address first.')));
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => RtspViewerPage(url: buildRtspUrl())));
  }

  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('N-TECH Camera Manager', style: TextStyle(fontWeight: FontWeight.bold)), Text('V2.0 • ONVIF Discovery + RTSP Viewer', style: TextStyle(fontSize: 11))])),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Network Discovery', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8), const Text('Find ONVIF cameras on the same local network.'),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: scanning ? null : scan, icon: scanning ? const SizedBox(width: 18,height:18,child:CircularProgressIndicator(strokeWidth:2)) : const Icon(Icons.radar), label: Text(scanning ? 'Scanning…' : 'Scan for cameras')),
        const SizedBox(height: 8), Text(status),
      ]))),
      const SizedBox(height: 12),
      Text('Detected devices (${devices.length})', style: Theme.of(context).textTheme.titleMedium),
      ...devices.map((d) => Card(child: ListTile(leading: const Icon(Icons.videocam), title: Text(d.name), subtitle: Text('IP: ${d.address}\n${d.xaddrs}'), isThreeLine: true, onTap: () => setState(() => ip.text = d.address)))),
      const SizedBox(height: 12),
      Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('RTSP Camera Login', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        const Text('Enter credentials for a camera you own or are authorized to manage. RTSP path varies by manufacturer and model.'),
        const SizedBox(height: 12),
        TextField(controller: ip, decoration: const InputDecoration(labelText: 'Camera IP address', hintText: '192.168.1.100', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: port, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'RTSP port', hintText: '554', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: username, decoration: const InputDecoration(labelText: 'Username', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: password, obscureText: obscure, decoration: InputDecoration(labelText: 'Password', border: const OutlineInputBorder(), suffixIcon: IconButton(onPressed: () => setState(() => obscure = !obscure), icon: Icon(obscure ? Icons.visibility : Icons.visibility_off)))),
        const SizedBox(height: 10),
        TextField(controller: path, decoration: const InputDecoration(labelText: 'RTSP stream path', hintText: '/Streaming/Channels/101', border: OutlineInputBorder())),
        const SizedBox(height: 14),
        FilledButton.icon(onPressed: openViewer, icon: const Icon(Icons.play_circle), label: const Text('Open Live View')),
      ]))),
      const SizedBox(height: 8),
      const Text('N-TECH IT SOLUTION • CCTV & Automation', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
    ]),
  );
}

class RtspViewerPage extends StatefulWidget {
  final String url;
  const RtspViewerPage({super.key, required this.url});
  @override State<RtspViewerPage> createState() => _RtspViewerPageState();
}
class _RtspViewerPageState extends State<RtspViewerPage> {
  late final Player player;
  late final VideoController controller;
  String status = 'Connecting to RTSP stream…';
  @override void initState() {
    super.initState();
    player = Player();
    controller = VideoController(player);
    player.stream.error.listen((e) { if (mounted) setState(() => status = 'Stream error: $e'); });
    player.stream.playing.listen((playing) { if (mounted && playing) setState(() => status = 'Live stream connected'); });
    player.open(Media(widget.url));
  }
  @override void dispose() { player.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Camera Live View')),
    body: Column(children: [
      Expanded(child: Center(child: Video(controller: controller, controls: MaterialVideoControls))),
      Padding(padding: const EdgeInsets.all(12), child: Text(status)),
      Padding(padding: const EdgeInsets.fromLTRB(12,0,12,16), child: SelectableText(widget.url.replaceFirst(RegExp(r'//[^/@]+@'), '//••••@'), textAlign: TextAlign.center)),
    ]),
  );
}
