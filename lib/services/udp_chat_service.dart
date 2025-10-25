import 'dart:async';
import 'dart:convert';
import 'dart:io';

class UdpChatService {
  static const int port = 4211; // separate from discovery
  late RawDatagramSocket _socket;
  final StreamController<Map<String, dynamic>> _messageController =
      StreamController.broadcast();

  Stream<Map<String, dynamic>> get onMessage => _messageController.stream;

  Future<void> startListening() async {
    _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, port);
    _socket.broadcastEnabled = true;
    print('Chat socket started on $port');

    _socket.listen((RawSocketEvent e) {
      if (e == RawSocketEvent.read) {
        final datagram = _socket.receive();
        if (datagram == null) return;
        final msg = utf8.decode(datagram.data);
        try {
          final data = jsonDecode(msg);
          if (data['type'] == 'chat') {
            _messageController.add(data);
          }
        } catch (_) {}
      }
    });
  }

  void sendMessage(String targetIp, String senderName, String message) {
    final data = jsonEncode({
      'type': 'chat',
      'sender': senderName,
      'message': message,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
    _socket.send(utf8.encode(data), InternetAddress(targetIp), port);
  }

  void dispose() {
    _socket.close();
    _messageController.close();
  }
}
