import 'package:flutter/material.dart';
import '../services/udp_chat_service.dart';
import '../services/voice_call_service.dart';
import 'incoming_call_screen.dart'; // import the new incoming call UI

class ChatScreen extends StatefulWidget {
  final String peerName;
  final String peerIp;
  final String myName;

  const ChatScreen({
    super.key,
    required this.peerName,
    required this.peerIp,
    required this.myName,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final List<Map<String, dynamic>> _messages = [];
  late UdpChatService _chatService;
  late VoiceCallService _voiceService;
  bool _inCall = false;
  bool _callInitializing = false;

  @override
  void initState() {
    super.initState();
    _chatService = UdpChatService();
    _chatService.startListening();
    _chatService.onMessage.listen((data) {
      setState(() => _messages.add(data));
    });

    _voiceService = VoiceCallService();
    _voiceService.initialize(widget.myName);

    // Listen for call state changes
    _voiceService.onCallStateChanged.listen((state) {
      if (state == CallState.ringing && _voiceService.incomingCaller != null) {
        // Show incoming call UI
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => IncomingCallScreen(
            callerName: _voiceService.incomingCaller!,
            onAccept: () {
              Navigator.pop(context);
              _voiceService.acceptCall();
              setState(() => _inCall = true);
            },
            onReject: () {
              Navigator.pop(context);
              _voiceService.rejectCall();
            },
          ),
        );
      } else if (state == CallState.inCall) {
        setState(() => _inCall = true);
      } else if (state == CallState.idle) {
        setState(() => _inCall = false);
      }
    });
  }

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    final msg = {
      'type': 'chat',
      'sender': widget.myName,
      'message': text,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    };
    _chatService.sendMessage(widget.peerIp, widget.myName, text);
    setState(() => _messages.add(msg));
    _controller.clear();
  }

  // Modified to use call signaling
  Future<void> _startCall() async {
    setState(() {
      _callInitializing = true;
    });
    try {
      _voiceService.sendCallRequest(widget.peerIp);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Calling... waiting for acceptance')),
      );
      setState(() {
        _callInitializing = false;
      });
    } catch (e) {
      setState(() {
        _callInitializing = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to initiate call: $e')),
      );
    }
  }

  Future<void> _endCall() async {
    _voiceService.endCall();
    setState(() => _inCall = false);
  }

  @override
  void dispose() {
    _chatService.dispose();
    _voiceService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Chat with ${widget.peerName}'),
        actions: [
          // Call button
          _inCall
              ? IconButton(
                  icon: const Icon(Icons.call_end),
                  onPressed: _endCall,
                )
              : IconButton(
                  icon: _callInitializing
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.call),
                  onPressed: _callInitializing ? null : _startCall,
                ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(8),
              itemCount: _messages.length,
              itemBuilder: (_, i) {
                final msg = _messages[i];
                final isMine = msg['sender'] == widget.myName;
                return Align(
                  alignment:
                      isMine ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isMine
                          ? Colors.blueAccent.shade100
                          : Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!isMine)
                          Text(
                            msg['sender'],
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        Text(msg['message']),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (_inCall)
            Container(
              width: double.infinity,
              color: Colors.green.shade100,
              padding: const EdgeInsets.all(8),
              child: const Text('In call — audio streaming active',
                  textAlign: TextAlign.center),
            ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    decoration:
                        const InputDecoration(hintText: 'Type a message...'),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.send),
                  onPressed: _send,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
