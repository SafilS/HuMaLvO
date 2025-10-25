import 'package:flutter/material.dart';
import '../services/udp_chat_service.dart';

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

  @override
  void initState() {
    super.initState();
    _chatService = UdpChatService();
    _chatService.startListening();
    _chatService.onMessage.listen((data) {
      setState(() => _messages.add(data));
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

  @override
  void dispose() {
    _chatService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Chat with ${widget.peerName}')),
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
