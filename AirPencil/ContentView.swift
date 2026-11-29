import SwiftUI

struct ContentView: View {
    @Bindable var bluetooth: PencilBluetoothManager
    @State private var telemetry = PencilTelemetry()
    @State private var clearToken = 0

    var body: some View {
        NavigationSplitView {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Circle()
                                .fill(bluetooth.connectedID != nil ? .green : (bluetooth.isScanning ? .blue : .orange))
                                .frame(width: 9, height: 9)
                            Text(bluetooth.connectionStatus)
                                .font(.subheadline.weight(.semibold))
                        }
                        if let battery = bluetooth.batteryLevel {
                            Label("Battery: \(battery)%", systemImage: "battery.75")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if let fw = bluetooth.firmwareVersion {
                            Label("Firmware: \(fw)", systemImage: "cpu")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text("Pairing PIN: 1234 — plug Pencil into an adapter briefly to wake its BLE beacon, then tap Connect.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)

                    HStack {
                        if bluetooth.isScanning {
                            Button("Stop Scan", systemImage: "stop.circle") { bluetooth.stopScan() }
                        } else {
                            Button("Scan BLE", systemImage: "dot.radiowaves.left.and.right") { bluetooth.startScan() }
                        }
                        Spacer()
                        if bluetooth.connectedID != nil {
                            Button("Disconnect", role: .destructive) { bluetooth.disconnect() }
                        }
                    }

                    Toggle("Show all BLE devices", isOn: $bluetooth.showAllDevices)
                        .font(.subheadline)
                } header: {
                    Text("Apple Pencil 1st Gen")
                }

                Section("Nearby Devices (\(bluetooth.filteredDevices.count))") {
                    if bluetooth.filteredDevices.isEmpty {
                        Text("No Apple BLE devices found yet. Wake your Apple Pencil with a Lightning/USB-C adapter.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(bluetooth.filteredDevices) { device in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(device.name)
                                            .font(.subheadline.weight(device.isLikelyApplePencil ? .semibold : .regular))
                                        if device.isLikelyApplePencil {
                                            Text("PENCIL")
                                                .font(.caption2.weight(.bold))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.accentColor.opacity(0.18), in: Capsule())
                                        }
                                    }
                                    Text("RSSI: \(device.rssi) dBm" + (device.manufacturerHex.isEmpty ? "" : " · 0x004C: \(device.manufacturerHex)"))
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                if bluetooth.connectedID == device.id {
                                    Text("Connected")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.green)
                                } else {
                                    Button("Connect") { bluetooth.connect(to: device) }
                                        .buttonStyle(.borderedProminent)
                                        .controlSize(.small)
                                }
                            }
                        }
                    }
                }

                if !bluetooth.services.isEmpty {
                    Section("GATT Services (\(bluetooth.services.count))") {
                        ForEach(bluetooth.services) { svc in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(svc.uuid).font(.caption.monospaced().weight(.semibold))
                                Text(svc.characteristics.joined(separator: ", "))
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("BLE Log") {
                    ForEach(Array(bluetooth.logs.prefix(15).enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("AirPencil")
        } detail: {
            VStack(spacing: 14) {
                HStack(spacing: 16) {
                    Label(telemetry.isPencil ? "Apple Pencil Touch" : "Finger / Waiting",
                          systemImage: telemetry.isPencil ? "pencil.tip" : "hand.draw")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(telemetry.isPencil ? .green : .secondary)
                    Text(String(format: "Force: %.2f / %.2f", telemetry.force, telemetry.maxForce))
                        .font(.caption.monospaced())
                    Text(String(format: "Tilt: %.0f°", telemetry.altitudeDegrees))
                        .font(.caption.monospaced())
                    Text(String(format: "Azimuth: %.0f°", telemetry.azimuthDegrees))
                        .font(.caption.monospaced())
                    Spacer()
                    Button("Clear", systemImage: "trash") { clearToken += 1 }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                PencilCanvasView(telemetry: $telemetry, clearToken: $clearToken)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.primary.opacity(0.1), lineWidth: 1)
                    )
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
            }
            .navigationTitle("Pencil Test Canvas")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
