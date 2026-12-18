import Foundation
import IOKit.ps

public final class ThermalBatteryMonitor: Sendable {
    public init() {}

    public func sample() -> ThermalBatteryMetrics {
        let thermalState = ProcessInfo.processInfo.thermalState

        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef],
              !sources.isEmpty
        else {
            return ThermalBatteryMetrics(
                thermalState: thermalState,
                hasBattery: false,
                batteryPercent: nil,
                isCharging: false,
                isPluggedIn: true,
                timeRemainingMinutes: nil
            )
        }

        for source in sources {
            guard let desc = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }
            if let type = desc[kIOPSTypeKey as String] as? String, type == kIOPSInternalBatteryType as String {
                let current = desc[kIOPSCurrentCapacityKey as String] as? Int ?? 0
                let maxCap = desc[kIOPSMaxCapacityKey as String] as? Int ?? 100
                let pct = maxCap > 0 ? Int((Double(current) / Double(maxCap)) * 100.0) : current
                let isCharging = (desc[kIOPSIsChargingKey as String] as? Bool) ?? false
                let powerSourceState = desc[kIOPSPowerSourceStateKey as String] as? String ?? ""
                let isPluggedIn = (powerSourceState == (kIOPSACPowerValue as String))
                let timeToEmpty = desc[kIOPSTimeToEmptyKey as String] as? Int
                let validMinutes = (timeToEmpty ?? -1) > 0 ? timeToEmpty : nil

                return ThermalBatteryMetrics(
                    thermalState: thermalState,
                    hasBattery: true,
                    batteryPercent: min(100, max(0, pct)),
                    isCharging: isCharging,
                    isPluggedIn: isPluggedIn,
                    timeRemainingMinutes: validMinutes
                )
            }
        }

        return ThermalBatteryMetrics(
            thermalState: thermalState,
            hasBattery: false,
            batteryPercent: nil,
            isCharging: false,
            isPluggedIn: true,
            timeRemainingMinutes: nil
        )
    }
}
