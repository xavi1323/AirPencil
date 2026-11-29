# AirPencil

Native SwiftUI iPad app for discovering, pairing, and testing **Apple Pencil (1st generation)** over Bluetooth Low Energy (`CoreBluetooth`) on USB-C / M-series iPads.

## How it works
1. Briefly plug your Apple Pencil (1st generation) into a Lightning/USB-C adapter (or charger) to wake its BLE pairing beacon.
2. Open **AirPencil** on your iPad and tap **Connect** next to `Apple Pencil`.
3. When iPadOS shows the Bluetooth pairing dialog, enter **`1234`** and tap **Pair**.
4. AirPencil reads battery level & GATT services, keeps the BLE link alive, and provides a built-in **Pencil Test Canvas** with live force, tilt (altitude), and azimuth telemetry.

## Build
Every push to `main` builds an unsigned `AirPencil.ipa` on GitHub Actions (`macos-26`, Xcode 26.6) and uploads it as the `AirPencil-ipa` artifact for LiveContainer / sideloading.
