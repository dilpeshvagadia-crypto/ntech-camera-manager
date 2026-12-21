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
    home: const CameraManagerPage(),
  );
}

class CameraDevice {
  final String address, xaddrs, scopes;
  const CameraDevice({required this.address, required this.xaddrs, required this.scopes});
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
            final xaddrs = get('XAddrs'), scopes = get('Scopes');
            if (xaddrs.isNotEmpty) found['${packet!.address.address}|$xaddrs'] =
              CameraDevice(address: packet!.address.address, xaddrs: xaddrs, scopes: scopes);
          } catch (_) {}
        }
      });
      await Future<void>.delayed(timeout);
      await sub.cancel();
      return found.values.toList();
    } finally {
      socket.close();
    }
  }
}

class CameraConfig {
  final String name, host, port, username, password, path;
  const CameraConfig({required this.name, required this.host, required this.port, required this.username, required this.password, required this.path});
  String get url {
    final auth = username.isEmpty ? '' : '${Uri.encodeComponent(username)}:${Uri.encodeComponent(password)}@';
    final suffix = path.startsWith('/') ? path : '/$path';
    return 'rtsp://$auth$host:$port$suffix';
  }
}

class CameraManagerPage extends StatefulWidget {
  const CameraManagerPage({super.key});
  @override State<CameraManagerPage> createState() => _CameraManagerPageState();
}

class _CameraManagerPageState extends State<CameraManagerPage> {
  final discovery = OnvifDiscovery();
  final cameras = <CameraConfig>[];
  List<CameraDevice> discovered = [];
  bool scanning = false;
  int gridCount = 4;
  String status = 'Ready. Scan your LAN or add RTSP cameras manually.';

  Future<void> scan() async {
    setState(() { scanning = true; status = 'Searching for ONVIF devices…'; });
    try {
      final result = await discovery.discover();
      if (!mounted) return;
      setState(() {
        discovered = result;
        status = result.isEmpty ? 'No ONVIF replies. Check same LAN/VLAN and camera ONVIF settings.' : 'Found ${result.length} ONVIF device(s). Tap one to use its IP.';
      });
    } catch (e) {
      if (mounted) setState(() => status = 'Scan error: $e');
    } finally {
      if (mounted) setState(() => scanning = false);
    }
  }

  Future<void> addCamera({String? presetHost}) async {
    final name = TextEditingController(text: 'Camera ${cameras.length + 1}');
    final host = TextEditingController(text: presetHost ?? '');
    final port = TextEditingController(text: '554');
    final user = TextEditingController();
    final pass = TextEditingController();
    final path = TextEditingController(text: '/Streaming/Channels/101');
    final formKey = GlobalKey<FormState>();
    final result = await showDialog<CameraConfig>(context: context, builder: (ctx) => AlertDialog(
      title: const Text('Add RTSP camera'),
      content: SizedBox(width: 420, child: Form(key: formKey, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        _field(name, 'Camera name'),
        _field(host, 'IP address / hostname', required: true),
        _field(port, 'RTSP port', keyboard: TextInputType.number),
        _field(user, 'Username'),
        _field(pass, 'Password', obscure: true),
        _field(path, 'RTSP stream path'),
        const SizedBox(height: 8),
        const Text('RTSP path is model-specific. Credentials stay in app memory and are not saved.', style: TextStyle(fontSize: 12)),
      ])))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () {
          if (formKey.currentState!.validate()) {
            Navigator.pop(ctx, CameraConfig(name: name.text.trim().isEmpty ? 'Camera' : name.text.trim(), host: host.text.trim(), port: port.text.trim().isEmpty ? '554' : port.text.trim(), username: user.text, password: pass.text, path: path.text.trim()));
          }
        }, child: const Text('Add')),
      ],
    ));
    name.dispose(); host.dispose(); port.dispose(); user.dispose(); pass.dispose(); path.dispose();
    if (result != null && mounted) setState(() { cameras.add(result); status = '${cameras.length} camera(s) added.'; });
  }

  static Widget _field(TextEditingController c, String label, {bool required = false, bool obscure = false, TextInputType? keyboard}) =>
    Padding(padding: const EdgeInsets.only(bottom: 10), child: TextFormField(controller: c, obscureText: obscure, keyboardType: keyboard, validator: required ? (v) => (v == null || v.trim().isEmpty) ? 'Required' : null : null, decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true)));

  @override
  Widget build(BuildContext context) {
    final visible = cameras.take(gridCount).toList();
    return Scaffold(
      appBar: AppBar(title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('N-TECH Camera Manager', style: TextStyle(fontWeight: FontWeight.bold)),
        Text('V3.0 • Multi-camera RTSP + ONVIF discovery', style: TextStyle(fontSize: 11)),
      ])),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Network Discovery', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          const Text('Discovers ONVIF devices on the same local network. Discovery does not automatically authenticate or retrieve stream URLs yet.'),
          const SizedBox(height: 10),
          FilledButton.icon(onPressed: scanning ? null : scan, icon: scanning ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.radar), label: Text(scanning ? 'Scanning…' : 'Scan for cameras')),
          const SizedBox(height: 8), Text(status),
          ...discovered.map((d) => ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.videocam), title: Text(d.name), subtitle: Text('${d.address}\n${d.xaddrs}', maxLines: 2, overflow: TextOverflow.ellipsis), trailing: IconButton(tooltip: 'Add this IP', icon: const Icon(Icons.add_circle_outline), onPressed: () => addCamera(presetHost: d.address)))),
        ]))),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: Text('Live camera grid (${cameras.length})', style: Theme.of(context).textTheme.titleLarge)),
          SegmentedButton<int>(segments: const [ButtonSegment(value: 4, label: Text('4')), ButtonSegment(value: 9, label: Text('9')), ButtonSegment(value: 16, label: Text('16'))], selected: {gridCount}, onSelectionChanged: (s) => setState(() => gridCount = s.first)),
        ]),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(onPressed: () => addCamera(), icon: const Icon(Icons.add), label: const Text('Add RTSP camera')),
        const SizedBox(height: 8),
        if (visible.isEmpty)
          const Card(child: Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Add an RTSP camera to start the live grid.'))))
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: visible.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: gridCount == 4 ? 2 : gridCount == 9 ? 3 : 4, crossAxisSpacing: 6, mainAxisSpacing: 6, childAspectRatio: 1.25),
            itemBuilder: (context, i) => CameraTile(config: visible[i], onRemove: () => setState(() => cameras.remove(visible[i]))),
          ),
        if (cameras.length > gridCount) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Showing first $gridCount cameras. Remove cameras or change grid size to view more.', style: const TextStyle(fontSize: 12))),
        const SizedBox(height: 14),
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('V3 feature status', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          const _FeatureLine(done: true, text: 'ONVIF network discovery'),
          const _FeatureLine(done: true, text: 'Manual RTSP camera setup'),
          const _FeatureLine(done: true, text: '4 / 9 / 16 multi-camera layout'),
          const _FeatureLine(done: false, text: 'Authenticated ONVIF GetStreamUri auto-detection'),
          const _FeatureLine(done: false, text: 'ONVIF PTZ controls'),
          const _FeatureLine(done: false, text: 'Snapshot and local recording controls'),
          const _FeatureLine(done: false, text: 'NVR/DVR channel discovery'),
          const SizedBox(height: 6),
          const Text('The unchecked items are not implemented in this build; they require additional ONVIF/recording work and device testing.', style: TextStyle(fontSize: 12, color: Colors.grey)),
        ]))),
        const SizedBox(height: 8),
        const Text('N-TECH IT SOLUTION • CCTV & Automation', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey)),
      ]),
    );
  }
}

class _FeatureLine extends StatelessWidget {
  final bool done;
  final String text;
  const _FeatureLine({required this.done, required this.text});
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(children: [Icon(done ? Icons.check_circle : Icons.pending_outlined, size: 18, color: done ? Colors.green : Colors.grey), const SizedBox(width: 8), Expanded(child: Text(text))]));
}

class CameraTile extends StatefulWidget {
  final CameraConfig config;
  final VoidCallback onRemove;
  const CameraTile({super.key, required this.config, required this.onRemove});
  @override State<CameraTile> createState() => _CameraTileState();
}

class _CameraTileState extends State<CameraTile> {
  late final Player player;
  late final VideoController controller;
  String status = 'Connecting…';
  StreamSubscription? errorSub;
  StreamSubscription? playingSub;

  @override
  void initState() {
    super.initState();
    player = Player();
    controller = VideoController(player);
    errorSub = player.stream.error.listen((e) { if (mounted) setState(() => status = 'Stream error'); });
    playingSub = player.stream.playing.listen((playing) { if (mounted && playing) setState(() => status = 'LIVE'); });
    player.open(Media(widget.config.url));
  }

  @override
  void dispose() {
    errorSub?.cancel();
    playingSub?.cancel();
    player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Card(clipBehavior: Clip.antiAlias, margin: EdgeInsets.zero, child: Column(children: [
    Expanded(child: Stack(fit: StackFit.expand, children: [
      Video(controller: controller, controls: NoVideoControls),
      Positioned(left: 4, top: 4, child: Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3), decoration: BoxDecoration(color: Colors.black87, borderRadius: BorderRadius.circular(4)), child: Text(status, style: const TextStyle(color: Colors.white, fontSize: 10)))),
      Positioned(right: 0, top: 0, child: IconButton(onPressed: widget.onRemove, icon: const Icon(Icons.close, color: Colors.white), style: IconButton.styleFrom(backgroundColor: Colors.black54, padding: const EdgeInsets.all(4)))),
    ])),
    Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5), child: Text(widget.config.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
  ]));
}
