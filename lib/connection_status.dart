import 'package:flutter/material.dart';

class ConnectionStatus extends StatelessWidget {
  final bool isListening;
  final bool hasNetwork;

  ConnectionStatus({
    required this.isListening,
    required this.hasNetwork,
  });

  @override
  Widget build(BuildContext context) {
    IconData icon;
    Color iconColor;
    String text;

    if (!hasNetwork) {
      icon = Icons.wifi_off;
      iconColor = Colors.red;
      text = 'Offline (no Wi-Fi)';
    } else if (!isListening) {
      icon = Icons.cloud_off;
      iconColor = Colors.orange;
      text = 'Connecting…';
    } else {
      icon = Icons.wifi;
      iconColor = Colors.green;
      text = 'Listening on UDP 1100';
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: iconColor),
        SizedBox(width: 8),
        Text(
          text,
          style: TextStyle(
            color: iconColor,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
