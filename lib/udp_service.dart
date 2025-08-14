// lib/udp_service.dart

import 'dart:async';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'bell_player.dart';

typedef ConnectionCallback = void Function(bool isListening);
typedef BellCallback = void Function();

class UDPService {
  static const int _port = 1100;
  RawDatagramSocket? _socket;
  final ConnectionCallback onConnectionStatusChange;
  final BellCallback onBell;
  late final StreamSubscription<ConnectivityResult> _connectivitySub;
  bool _isCurrentlyListening = false;

  UDPService({
    required this.onConnectionStatusChange,
    required this.onBell,
  }) {
    _connectivitySub =
        Connectivity().onConnectivityChanged.listen(_handleConnectivityChange);
    _checkAndBind();
  }

  Future<void> start() async {}

  void stop() {
    _connectivitySub.cancel();
    _unbindSocket();
    onConnectionStatusChange(false);
  }

  Future<void> refresh() async {
    await _checkAndBind();
  }

  Future<void> _checkAndBind() async {
    final conn = await Connectivity().checkConnectivity();
    if (conn == ConnectivityResult.none) {
      if (_isCurrentlyListening) {
        _unbindSocket();
      }
      onConnectionStatusChange(false);
    } else {
      _bindUdpSocket();
    }
  }

  Future<void> _bindUdpSocket() async {
    if (_isCurrentlyListening) return;
    try {
      _socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, _port);
      _isCurrentlyListening = true;
      onConnectionStatusChange(true);
      _socket!.listen(_onData, onError: _onError, onDone: _onDone);
    } catch (_) {
      _isCurrentlyListening = false;
      onConnectionStatusChange(false);
    }
  }

  void _unbindSocket() {
    if (_socket != null) {
      _socket!.close();
      _socket = null;
    }
    _isCurrentlyListening = false;
  }

  void _onData(RawSocketEvent event) {
    if (event == RawSocketEvent.read) {
      final dg = _socket?.receive();
      if (dg == null) return;
      final message = String.fromCharCodes(dg.data).trim();
      if (message.toLowerCase() == 'bell') {
        // Changed from playBellLoop() to playBell()
        BellPlayer.playBell();
        onBell();
      }
    }
  }

  void _onError(Object _) {
    onConnectionStatusChange(false);
    _unbindSocket();
  }

  void _onDone() {
    onConnectionStatusChange(false);
    _unbindSocket();
  }

  Future<void> _handleConnectivityChange(ConnectivityResult result) async {
    if (result == ConnectivityResult.none) {
      _unbindSocket();
      onConnectionStatusChange(false);
    } else {
      _bindUdpSocket();
    }
  }
}
