import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:hackathon/screens/chat_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'models/user_profile.dart';
import 'screens/login_screen.dart';
import 'services/discovery_service.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});
  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  Future<Widget> _decideStartPage() async {
    final prefs = await SharedPreferences.getInstance();
    final profileStr = prefs.getString('user_profile');

    debugPrint('PROFILE STRING: $profileStr'); // 👈 Add this line

    if (profileStr == null) {
      debugPrint('No profile found, showing LoginScreen');
      return const LoginScreen();
    }

    try {
      final jsonMap = jsonDecode(profileStr);
      final profile = UserProfile.fromJson(jsonMap);
      debugPrint('Loaded profile: ${profile.name}');
      return DiscoveryPage(userName: profile.name);
    } catch (e, st) {
      debugPrint('ERROR decoding profile: $e\n$st'); // 👈 This will tell us what went wrong
      // Clear broken data so user can log in again
      await prefs.remove('user_profile');
      return const LoginScreen();
    }
  }


  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: FutureBuilder<Widget>(
        future: _decideStartPage(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          return snapshot.data!;
        },
      ),
    );
  }
}

class DiscoveryPage extends StatefulWidget {
  final String userName;
  const DiscoveryPage({super.key, required this.userName});

  @override
  State<DiscoveryPage> createState() => _DiscoveryPageState();
}

class _DiscoveryPageState extends State<DiscoveryPage> {
  late DiscoveryService discovery;

  @override
  void initState() {
    super.initState();
    discovery = DiscoveryService(widget.userName);
    discovery.start();
    _refreshPeers();
  }

  void _refreshPeers() async {
    while (mounted) {
      await Future.delayed(const Duration(seconds: 2));
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final peers = discovery.peers;
    return Scaffold(
      appBar: AppBar(
        title: Text('Welcome ${widget.userName}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () async {
              discovery.refresh();
              // give a moment for peers to respond then update UI
              await Future.delayed(const Duration(seconds: 1));
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          discovery.refresh();
          // allow a short time for responses
          await Future.delayed(const Duration(seconds: 1));
          if (mounted) setState(() {});
        },
        child: ListView.builder(
          itemCount: peers.length,
          itemBuilder: (_, i) {
            final p = peers[i];
            return ListTile(
              title: Text(p['name']),
              subtitle: Text(p['ip']),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ChatScreen(
                      peerName: p['name'],
                      peerIp: p['ip'],
                      myName: widget.userName,
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
