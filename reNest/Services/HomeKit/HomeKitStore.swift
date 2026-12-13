//
//  HomeKitStore.swift
//  reNest
//
//  Reads Nest devices through Apple's HomeKit framework. This is how reNest covers cameras,
//  Nest Protect and any Nest thermostat that NoLongerEvil doesn't handle:
//
//    Nest account --(Nest Accfactory plugin in Homebridge)--> HomeKit accessories --> reNest
//
//  Accfactory does the hard part (signing in to your Google/Nest account and speaking Nest's
//  cloud protocols) and exposes each device to Apple Home. reNest then uses HomeKit's own
//  camera snapshot and live-stream APIs, so nothing here imitates another app.
//
//  Needs the HomeKit capability in Xcode and a "Privacy - HomeKit Description" Info entry.
//

import HomeKit
import Observation

@Observable
final class HomeKitStore: NSObject, HMHomeManagerDelegate {
    enum Status { case off, waiting, denied, ready }

    struct Protect: Identifiable, Equatable {
        let id: String
        var name: String
        var smoke = false
        var carbonMonoxide = false
        var lowBattery = false
        var reachable = true
    }

    struct Camera: Identifiable, Equatable {
        let id: String
        var name: String
        var reachable = true
    }

    private(set) var status: Status = .off
    private(set) var thermostats: [Thermostat] = []
    private(set) var protects: [Protect] = []
    private(set) var cameras: [Camera] = []
    private(set) var homeCount = 0

    var isEnabled: Bool { status != .off }

    /// Called whenever the list of accessories or their values changed.
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private var manager: HMHomeManager?
    private static let enabledKey = "homekit.enabled"

    enum HomeKitError: LocalizedError {
        case notFound
        var errorDescription: String? { "That device isn't available in Apple Home right now." }
    }

    override init() {
        super.init()
        if UserDefaults.standard.bool(forKey: Self.enabledKey) { start() }
    }

    // MARK: Turning it on and off

    /// Starting the manager is what makes iOS ask for Home access.
    func enable() {
        UserDefaults.standard.set(true, forKey: Self.enabledKey)
        if manager == nil { start() }
    }

    func disable() {
        UserDefaults.standard.set(false, forKey: Self.enabledKey)
        manager?.delegate = nil
        manager = nil
        status = .off
        thermostats = []
        protects = []
        cameras = []
        homeCount = 0
        onChange?()
    }

    private func start() {
        status = .waiting
        let created = HMHomeManager()
        created.delegate = self
        manager = created
    }

    // MARK: HMHomeManagerDelegate

    func homeManagerDidUpdateHomes(_ manager: HMHomeManager) {
        status = .ready
        rebuild()
    }

    func homeManager(_ manager: HMHomeManager, didUpdate status: HMHomeManagerAuthorizationStatus) {
        if status.contains(.determined) && !status.contains(.authorized) {
            self.status = .denied
        }
    }

    // MARK: Reading

    /// Asks each relevant accessory for fresh values, then rebuilds the lists.
    func refresh() async {
        guard status == .ready else { return }
        let wanted: Set<String> = [
            HMCharacteristicTypeCurrentTemperature, HMCharacteristicTypeTargetTemperature,
            HMCharacteristicTypeCurrentHeatingCooling, HMCharacteristicTypeTargetHeatingCooling,
            HMCharacteristicTypeCurrentRelativeHumidity,
            HMCharacteristicTypeSmokeDetected, HMCharacteristicTypeCarbonMonoxideDetected,
            HMCharacteristicTypeStatusLowBattery,
        ]
        for accessory in allAccessories where accessory.isReachable {
            for service in accessory.services {
                for characteristic in service.characteristics
                where wanted.contains(characteristic.characteristicType) && characteristic.properties.contains(HMCharacteristicPropertyReadable) {
                    await read(characteristic)
                }
            }
        }
        // No change notification here: the caller is the one asking for the refresh.
        rebuild(notify: false)
    }

    private func read(_ characteristic: HMCharacteristic) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            characteristic.readValue { _ in continuation.resume() }
        }
    }

    private var allAccessories: [HMAccessory] {
        manager?.homes.flatMap(\.accessories) ?? []
    }

    func accessory(id: String) -> HMAccessory? {
        allAccessories.first { $0.uniqueIdentifier.uuidString == id }
    }

    private func number(_ service: HMService, _ type: String) -> Double? {
        (service.characteristics.first { $0.characteristicType == type }?.value as? NSNumber)?.doubleValue
    }

    private func rebuild(notify: Bool = true) {
        homeCount = manager?.homes.count ?? 0

        var newThermostats: [Thermostat] = []
        var newProtects: [String: Protect] = [:]
        var newCameras: [Camera] = []

        for accessory in allAccessories {
            let id = accessory.uniqueIdentifier.uuidString

            if accessory.cameraProfiles?.isEmpty == false {
                newCameras.append(Camera(id: id, name: accessory.name, reachable: accessory.isReachable))
            }

            for service in accessory.services {
                switch service.serviceType {
                case HMServiceTypeThermostat:
                    if let thermostat = thermostat(from: accessory, service: service) { newThermostats.append(thermostat) }
                case HMServiceTypeSmokeSensor:
                    var item = newProtects[id] ?? Protect(id: id, name: accessory.name, reachable: accessory.isReachable)
                    item.smoke = (number(service, HMCharacteristicTypeSmokeDetected) ?? 0) != 0
                    item.lowBattery = item.lowBattery || (number(service, HMCharacteristicTypeStatusLowBattery) ?? 0) != 0
                    newProtects[id] = item
                case HMServiceTypeCarbonMonoxideSensor:
                    var item = newProtects[id] ?? Protect(id: id, name: accessory.name, reachable: accessory.isReachable)
                    item.carbonMonoxide = (number(service, HMCharacteristicTypeCarbonMonoxideDetected) ?? 0) != 0
                    item.lowBattery = item.lowBattery || (number(service, HMCharacteristicTypeStatusLowBattery) ?? 0) != 0
                    newProtects[id] = item
                default:
                    break
                }
            }
        }

        thermostats = newThermostats
        protects = newProtects.values.sorted { $0.name < $1.name }
        cameras = newCameras
        if notify { onChange?() }
    }

    private func thermostat(from accessory: HMAccessory, service: HMService) -> Thermostat? {
        guard let currentC = number(service, HMCharacteristicTypeCurrentTemperature) else { return nil }
        let targetC = number(service, HMCharacteristicTypeTargetTemperature) ?? currentC

        // HomeKit's display units: 0 = Celsius, 1 = Fahrenheit. Fall back to the phone's region.
        let scale: TemperatureScale
        if let units = number(service, HMCharacteristicTypeTemperatureUnits) {
            scale = units == 1 ? .fahrenheit : .celsius
        } else {
            scale = Locale.current.measurementSystem == .us ? .fahrenheit : .celsius
        }

        let mode: Thermostat.Mode
        switch Int(number(service, HMCharacteristicTypeTargetHeatingCooling) ?? 0) {
        case 1: mode = .heat
        case 2: mode = .cool
        case 3: mode = .range
        default: mode = .off
        }
        let running = Int(number(service, HMCharacteristicTypeCurrentHeatingCooling) ?? 0)

        var thermostat = Thermostat(
            id: accessory.uniqueIdentifier.uuidString,
            name: accessory.name,
            source: .homeKit,
            scale: scale,
            mode: mode,
            ambient: scale.display(fromCelsius: currentC),
            target: scale.display(fromCelsius: targetC)
        )
        thermostat.humidity = number(service, HMCharacteristicTypeCurrentRelativeHumidity).map { Int($0.rounded()) }
        thermostat.isHeating = running == 1
        thermostat.isCooling = running == 2
        thermostat.isOnline = accessory.isReachable
        return thermostat
    }

    // MARK: Changing things

    private func thermostatCharacteristic(id: String, _ type: String) throws -> HMCharacteristic {
        guard let accessory = accessory(id: id),
              let service = accessory.services.first(where: { $0.serviceType == HMServiceTypeThermostat }),
              let characteristic = service.characteristics.first(where: { $0.characteristicType == type })
        else { throw HomeKitError.notFound }
        return characteristic
    }

    func setTarget(id: String, celsius: Double) async throws {
        try await thermostatCharacteristic(id: id, HMCharacteristicTypeTargetTemperature).writeValue(celsius)
    }

    func setMode(id: String, to mode: Thermostat.Mode) async throws {
        let state: Int
        switch mode {
        case .off: state = 0
        case .heat: state = 1
        case .cool: state = 2
        case .range: state = 3
        }
        try await thermostatCharacteristic(id: id, HMCharacteristicTypeTargetHeatingCooling).writeValue(state)
    }
}
