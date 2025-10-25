import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:sound_stream/sound_stream.dart';
import 'package:permission_handler/permission_handler.dart';

enum CallState { idle, ringing, inCall }

class VoiceCallService {
  static const int port = 4212;
  final RecorderStream _recorder = RecorderStream();
  final PlayerStream _player = PlayerStream();
  RawDatagramSocket? _socket;
  StreamSubscription<List<int>>? _recSub;
  StreamSubscription<RawSocketEvent>? _socketSub;

  String? _peerIp;
  String? _myName;
  bool _initialized = false;

  // Call state stream
  final StreamController<CallState> _callStateController =
      StreamController.broadcast();
  CallState _callState = CallState.idle;
  String? _incomingCaller; // for incoming call
  String? _incomingCallerIp;

  Stream<CallState> get onCallStateChanged => _callStateController.stream;
  CallState get callState => _callState;
  String? get incomingCaller => _incomingCaller;

  Future<void> initialize(String myName) async {
    if (_initialized) return;
    _myName = myName;

    // Request microphone permission
    final status = await Permission.microphone.request();
    if (!status.isGranted) throw Exception('Microphone denied');

    // Initialize recorder & player with same sample rate
    // _recorder.sampleRate = 16000;
    // _player.sampleRate = 16000;

    await _recorder.initialize();
    await _player.initialize();

    _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, port);
    _socket!.broadcastEnabled = true;

    _socketSub = _socket!.listen((event) {
      if (event == RawSocketEvent.read) {
        final dg = _socket!.receive();
        if (dg == null) return;
        final msg = utf8.decode(dg.data);
        final senderIp = dg.address.address;

        try {
          final data = jsonDecode(msg);
          final type = data['type'];

          switch (type) {
            case 'call_request':
              _incomingCaller = data['sender'];
              _incomingCallerIp = senderIp;
              _setCallState(CallState.ringing);
              print('Incoming call from $_incomingCaller ($_incomingCallerIp)');
              break;

            case 'call_accept':
              _peerIp = senderIp;
              print('Call accepted by $_peerIp');
              _startStreaming();
              break;

            case 'call_reject':
              _peerIp = null;
              _setCallState(CallState.idle);
              print('Call rejected by $senderIp');
              break;

            case 'call_end':
              _stopStreaming();
              _setCallState(CallState.idle);
              print('Call ended by $senderIp');
              break;

            case 'voice':
              if (_callState != CallState.inCall) return;
              final chunk = base64Decode(data['data']);
              _player.writeChunk(chunk);
              break;
          }
        } catch (e) {
          print('Error decoding packet: $e');
        }
      }
    });

    _initialized = true;
  }

  void _setCallState(CallState state) {
    _callState = state;
    _callStateController.add(state);
    print('Call state changed: $_callState');
  }

  /// Caller: send call request
  void sendCallRequest(String targetIp) {
    _peerIp = targetIp;
    _sendPacket('call_request', targetIp);
    _setCallState(CallState.ringing); // waiting for accept
    print('Calling $targetIp...');
  }

  /// Receiver: accept call
  void acceptCall() {
    if (_incomingCallerIp == null) return;
    _sendPacket('call_accept', _incomingCallerIp!);
    _peerIp = _incomingCallerIp;
    _incomingCallerIp = null;
    _incomingCaller = null;
    print('Call accepted. Starting streaming...');
    _startStreaming();
  }

  /// Receiver: reject call
  void rejectCall() {
    if (_incomingCallerIp == null) return;
    _sendPacket('call_reject', _incomingCallerIp!);
    _incomingCallerIp = null;
    _incomingCaller = null;
    _setCallState(CallState.idle);
    print('Call rejected');
  }

  /// End current call
  void endCall() {
    if (_peerIp != null) {
      _sendPacket('call_end', _peerIp!);
    }
    _stopStreaming();
    _peerIp = null;
    print('Call ended');
  }

  /// Start sending mic audio
  void _startStreaming() async {
    if (_peerIp == null) return;

    _setCallState(CallState.inCall);

    await _player.start();
    await _recorder.start();

    _recSub = _recorder.audioStream.listen((chunk) {
      if (_peerIp != null && chunk.isNotEmpty) {
        _sendVoiceChunk(chunk, _peerIp!);
      }
    });

    print('Streaming started with $_peerIp');
  }

  /// Stop sending mic audio
  void _stopStreaming() async {
    _recSub?.cancel();
    _recSub = null;
    try { await _recorder.stop(); } catch (_) {}
    try { await _player.stop(); } catch (_) {}
    _setCallState(CallState.idle);
    print('Streaming stopped');
  }

  /// Send JSON UDP packet
  void _sendPacket(String type, String targetIp) {
    final data = jsonEncode({
      'type': type,
      'sender': _myName,
      'timestamp': DateTime.now().millisecondsSinceEpoch
    });
    _socket?.send(utf8.encode(data), InternetAddress(targetIp), port);
  }

  /// Send voice chunk split into small UDP packets (<1024 bytes)
  void _sendVoiceChunk(List<int> chunk, String targetIp) {
    const int maxSize = 1024;
    for (var i = 0; i < chunk.length; i += maxSize) {
      final sub = chunk.sublist(i, i + maxSize > chunk.length ? chunk.length : i + maxSize);
      final data = jsonEncode({
        'type': 'voice',
        'data': base64Encode(sub),
        'sender': _myName
      });
      _socket?.send(utf8.encode(data), InternetAddress(targetIp), port);
    }
  }

  Future<void> dispose() async {
    endCall();
    await _socketSub?.cancel();
    _socket?.close();
    await _callStateController.close();
    _player.dispose();
    _recorder.dispose();
  }
}
