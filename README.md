# WiFi Doorbell Flutter App

## What this does
- Connects your phone to the ESP8266’s Wi-Fi AP (“WiFiDoorBell” SSID)
- Listens for UDP broadcasts on port 1100
- When the ESP8266 sends the string "bell", plays bell.mp3 & shows an alert.

## How to run
1. `flutter pub get`  
2. Make sure your phone is connected to “WiFiDoorBell” SSID (the ESP8266 must be in AP Mode).  
3. `flutter run` on a real device (UDP requires a real network interface).  
4. Press the physical doorbell switch; the ESP8266 will broadcast “bell” → your app picks it up.

## Folder structure
<as shown above>
# wifi_doorbell_flutter
