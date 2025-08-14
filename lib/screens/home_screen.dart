import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:wifi_iot/wifi_iot.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../connection_status.dart';
import '../bell_player.dart';

class HomeScreen extends StatefulWidget {
  final bool isListening;
  final bool bellRang;
  final VoidCallback onBellAcknowledged;
  final VoidCallback onRefresh;

  HomeScreen({
    required this.isListening,
    required this.bellRang,
    required this.onBellAcknowledged,
    required this.onRefresh,
  });

  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _hasShownToast = false;
  bool _hasNetwork = false;
  String _currentSSID = '<unknown>';
  List<String> _availableSSIDs = [];
  List<Map<String, String>> _history = [];
  late final StreamSubscription<ConnectivityResult> _connectivitySub;

  @override
  void initState() {
    super.initState();
    _connectivitySub = Connectivity()
        .onConnectivityChanged
        .listen((ConnectivityResult result) {
      final connected = (result != ConnectivityResult.none);
      if (connected != _hasNetwork) {
        setState(() => _hasNetwork = connected);
      }
      if (!connected) {
        setState(() {
          _currentSSID = '<no Wi-Fi>';
          _availableSSIDs = [];
        });
      }
    });
    _checkInitialConnectivity();
    _loadHistoryFromPrefs();
    _loadCurrentSSID();
  }

  Future<void> _checkInitialConnectivity() async {
    final result = await Connectivity().checkConnectivity();
    setState(() => _hasNetwork = (result != ConnectivityResult.none));
  }

  @override
  void dispose() {
    _connectivitySub.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.bellRang && !_hasShownToast) {
      _showBellToast();
      _hasShownToast = true;
    }
  }

  void _showBellToast() {
    Fluttertoast.showToast(
      msg: "🔔 Doorbell! Someone’s at the door.",
      toastLength: Toast.LENGTH_LONG,
      gravity: ToastGravity.BOTTOM,
      backgroundColor: Colors.teal.shade700,
      textColor: Colors.white,
      fontSize: 16.0,
    );
    Future.delayed(Duration(milliseconds: 500), () {
      widget.onBellAcknowledged();
      setState(() => _hasShownToast = false);
    });
  }

  Future<void> _loadCurrentSSID() async {
    try {
      String? ssid = await WiFiForIoTPlugin.getSSID();
      setState(() => _currentSSID = ssid ?? '<none>');
    } catch (_) {
      setState(() => _currentSSID = '<error>');
    }
  }

  Future<void> _loadHistoryFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final jsonStr = prefs.getString('wifi_history') ?? '[]';
    try {
      final List decoded = json.decode(jsonStr);
      setState(() {
        _history = decoded
            .map((e) => {
                  'ssid': e['ssid'] as String,
                  'password': e['password'] as String,
                })
            .toList();
      });
    } catch (_) {
      setState(() => _history = []);
    }
  }

  Future<void> _saveHistoryToPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = json.encode(_history);
    await prefs.setString('wifi_history', encoded);
  }

  Future<void> _scanWifi() async {
    if (!await Permission.location.request().isGranted) {
      setState(() => _availableSSIDs = []);
      return;
    }
    try {
      List<WifiNetwork>? networks = await WiFiForIoTPlugin.loadWifiList();
      if (networks == null || networks.isEmpty) {
        setState(() => _availableSSIDs = []);
      } else {
        final ssids = networks
            .map((n) =>
                (n.ssid != null && n.ssid!.isNotEmpty) ? n.ssid! : '<hidden>')
            .toSet()
            .toList();
        setState(() => _availableSSIDs = ssids);
      }
    } catch (_) {
      setState(() => _availableSSIDs = []);
    }
  }

  Future<void> _onTapSSID(String ssid) async {
    if (_currentSSID == ssid) {
      Fluttertoast.showToast(
        msg: "✅ Already connected to $ssid",
        toastLength: Toast.LENGTH_SHORT,
        gravity: ToastGravity.BOTTOM,
        backgroundColor: Colors.green.shade700,
        textColor: Colors.white,
      );
      return;
    }
    final existing = _history.firstWhere(
      (entry) => entry['ssid'] == ssid,
      orElse: () => {},
    );
    if (existing.isNotEmpty) {
      final pw = existing['password']!;
      _attemptConnect(ssid, pw);
      return;
    }
    final TextEditingController _pwController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          title: Text(
            "Connect to '$ssid'",
            style: TextStyle(
              color: Colors.teal.shade700,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: _pwController,
              decoration: InputDecoration(
                labelText: 'Password',
                filled: true,
                fillColor: Colors.grey.shade100,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              obscureText: true,
              validator: (v) {
                if (v == null || v.isEmpty) return 'Please enter password';
                return null;
              },
            ),
          ),
          actions: [
            TextButton(
              child: Text('CANCEL', style: TextStyle(color: Colors.grey)),
              onPressed: () => Navigator.of(context).pop(),
            ),
            ElevatedButton(
              child: Text('CONNECT'),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal.shade700,
              ),
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.of(context).pop();
                }
              },
            ),
          ],
        );
      },
    );

    if (_pwController.text.isEmpty) return;
    final enteredPassword = _pwController.text.trim();
    _attemptConnect(ssid, enteredPassword);
  }

  Future<void> _attemptConnect(String ssid, String password) async {
    try {
      final success = await WiFiForIoTPlugin.connect(
        ssid,
        password: password,
        security: NetworkSecurity.WPA,
      );
      if (success == true) {
        Fluttertoast.showToast(
          msg: "Connected to $ssid",
          toastLength: Toast.LENGTH_SHORT,
          gravity: ToastGravity.BOTTOM,
          backgroundColor: Colors.green.shade700,
          textColor: Colors.white,
        );
        setState(() => _currentSSID = ssid);
        final existingIndex =
            _history.indexWhere((entry) => entry['ssid'] == ssid);
        if (existingIndex < 0) {
          setState(() => _history.add({'ssid': ssid, 'password': password}));
          await _saveHistoryToPrefs();
        }
      } else {
        Fluttertoast.showToast(
          msg: "Failed to connect to $ssid",
          toastLength: Toast.LENGTH_LONG,
          gravity: ToastGravity.BOTTOM,
          backgroundColor: Colors.orange.shade700,
          textColor: Colors.white,
        );
      }
    } catch (e) {
      Fluttertoast.showToast(
        msg: "Error: $e",
        toastLength: Toast.LENGTH_LONG,
        gravity: ToastGravity.BOTTOM,
        backgroundColor: Colors.red.shade700,
        textColor: Colors.white,
      );
    }
  }

  Future<void> _onTapRecent(int index) async {
    final entry = _history[index];
    final ssid = entry['ssid']!;
    final pw = entry['password']!;
    if (_currentSSID == ssid) {
      Fluttertoast.showToast(
        msg: "✅ Already connected to $ssid",
        toastLength: Toast.LENGTH_SHORT,
        gravity: ToastGravity.BOTTOM,
        backgroundColor: Colors.green.shade700,
        textColor: Colors.white,
      );
      return;
    }
    _attemptConnect(ssid, pw);
  }

  @override
  Widget build(BuildContext context) {
    final iconColor =
        widget.bellRang ? Colors.red.shade700 : Colors.grey.shade600;

    return Scaffold(
      appBar: AppBar(
        title: Text('Wi-Fi Doorbell'),
        backgroundColor: Colors.teal.shade700,
        elevation: 4,
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(48),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                color: Colors.teal.shade900,
                padding: EdgeInsets.symmetric(vertical: 6, horizontal: 16),
                child: Text(
                  'Current SSID: $_currentSSID',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 4.0),
                child: ConnectionStatus(
                  isListening: widget.isListening,
                  hasNetwork: _hasNetwork,
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.wifi, color: Colors.white),
            onPressed: _scanWifi,
            tooltip: 'Scan Wi-Fi',
          ),
          IconButton(
            icon: Icon(Icons.refresh, color: Colors.white),
            onPressed: () {
              widget.onRefresh();
              Fluttertoast.showToast(
                msg: "🔄 Rebinding UDP…",
                toastLength: Toast.LENGTH_SHORT,
                gravity: ToastGravity.BOTTOM,
                backgroundColor: Colors.teal.shade700,
                textColor: Colors.white,
              );
            },
            tooltip: 'Refresh UDP',
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Colors.grey.shade50, Colors.white],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SingleChildScrollView(
          physics: BouncingScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(height: 24),
              // Bell Icon + Title
              Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.notifications_active,
                      size: 88,
                      color: iconColor,
                    ),
                    SizedBox(height: 12),
                    Text(
                      widget.bellRang ? 'Bell rang! 🛎️' : 'Waiting for ring…',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color:
                            widget.bellRang ? Colors.red.shade700 : Colors.grey,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: 20),
              // Acknowledge Button
              Center(
                child: ElevatedButton.icon(
                  onPressed: widget.bellRang
                      ? () {
                          widget.onBellAcknowledged();
                          _hasShownToast = false;
                        }
                      : null,
                  icon: Icon(Icons.check_circle_outline, size: 20),
                  label: Text(
                    'Acknowledge Bell',
                    style: TextStyle(fontSize: 16),
                  ),
                ),
              ),
              SizedBox(height: 28),
              Divider(thickness: 1),
              // Nearby Wi-Fi Section
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Text(
                  'Nearby Wi-Fi Networks',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade800,
                  ),
                ),
              ),
              if (_availableSSIDs.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      'Tap the Wi-Fi icon to scan…',
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 16,
                      ),
                    ),
                  ),
                )
              else
                ListView.builder(
                  physics: NeverScrollableScrollPhysics(),
                  shrinkWrap: true,
                  itemCount: _availableSSIDs.length,
                  itemBuilder: (context, index) {
                    final ssid = _availableSSIDs[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 6),
                      child: Card(
                        elevation: 2,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: ListTile(
                          leading:
                              Icon(Icons.wifi, color: Colors.teal.shade700),
                          title: Text(ssid),
                          trailing: (_currentSSID == ssid)
                              ? Icon(Icons.check_circle, color: Colors.green)
                              : null,
                          onTap: () => _onTapSSID(ssid),
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        ),
                      ),
                    );
                  },
                ),
              SizedBox(height: 12),
              Divider(thickness: 1),
              // Recently Connected Section
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                child: Text(
                  'Recently Connected',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade800,
                  ),
                ),
              ),
              if (_history.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                    child: Text(
                      'No history saved.',
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 16,
                      ),
                    ),
                  ),
                )
              else
                ListView.builder(
                  physics: NeverScrollableScrollPhysics(),
                  shrinkWrap: true,
                  itemCount: _history.length,
                  itemBuilder: (context, index) {
                    final entry = _history[index];
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 6),
                      child: Card(
                        color: Colors.grey.shade100,
                        elevation: 1,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: ListTile(
                          leading:
                              Icon(Icons.history, color: Colors.teal.shade700),
                          title: Text(entry['ssid']!),
                          subtitle: Text('••••••••'),
                          onTap: () => _onTapRecent(index),
                          contentPadding:
                              EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        ),
                      ),
                    );
                  },
                ),
              SizedBox(height: 48),
            ],
          ),
        ),
      ),
    );
  }
}
