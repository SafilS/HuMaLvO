import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:uuid/uuid.dart';

class DiscoveryService {
  static const int port = 4210;
  static const Duration broadcastInterval = Duration(seconds: 3);

  late RawDatagramSocket _socket;
  final String deviceId = const Uuid().v4();
  final String name;
  final Map<String, Map<String, dynamic>> _peers = {};

  DiscoveryService(this.name);

  Future<void> start() async {
    _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, port);
    _socket.broadcastEnabled = true;
    print('UDP discovery started on port $port');

    _socket.listen((RawSocketEvent e) {
      if (e == RawSocketEvent.read) {
        final datagram = _socket.receive();
        if (datagram == null) return;

        final message = utf8.decode(datagram.data);
        try {
          final data = jsonDecode(message);
          if (data['type'] == 'hello' && data['id'] != deviceId) {
            _peers[data['id']] = {
              'name': data['name'],
              'ip': data['ip'],
              'lastSeen': DateTime.now(),
            };
          }
        } catch (_) {}
      }
    });

    // Periodic broadcast
    Timer.periodic(broadcastInterval, (_) => _broadcastHello());
  }

  void _broadcastHello() async {
    final ip = await _getLocalIp();
    final message = jsonEncode({
      'type': 'hello',
      'id': deviceId,
      'name': name,
      'ip': ip,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
    _socket.send(utf8.encode(message), InternetAddress('255.255.255.255'), port);
  }

  List<Map<String, dynamic>> get peers =>
      _peers.entries.map((e) => {'id': e.key, ...e.value}).toList();

  /// Send an immediate discovery broadcast and prune stale peers.
  /// Call this from UI to request an on-demand refresh.
  void refresh() {
    _broadcastHello();
    _prunePeers();
  }

  void _prunePeers() {
    final cutoff = DateTime.now().subtract(const Duration(seconds: 10));
    _peers.removeWhere((key, value) {
      final last = value['lastSeen'];
      if (last is DateTime) {
        return last.isBefore(cutoff);
      }
      return false;
    });
  }

  static Future<String> _getLocalIp() async {
    final interfaces = await NetworkInterface.list();
    try {
      return interfaces
          .firstWhere((i) => i.name == 'wlan0' || i.name == 'en0')
          .addresses
          .first
          .address;
    } catch (_) {
      return interfaces.first.addresses.first.address;
    }
  }
}
