import CoreLocation
import Observation

/// While-in-use location, only to show how far each place is.
@MainActor
@Observable
final class LocationModel: NSObject, CLLocationManagerDelegate {
    var location: CLLocation?
    var denied = false
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.distanceFilter = 40
    }

    func start() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways: manager.startUpdatingLocation()
        default: denied = true
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        let status = m.authorizationStatus
        Task { @MainActor in
            denied = status == .denied || status == .restricted
            if status == .authorizedWhenInUse || status == .authorizedAlways { manager.startUpdatingLocation() }
        }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didUpdateLocations locs: [CLLocation]) {
        guard let last = locs.last else { return }
        Task { @MainActor in location = last }
    }

    nonisolated func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {}

    /// Meters from the user to a place, if both are known.
    func meters(to p: Place) -> Double? {
        guard let here = location, let lat = p.lat, let lng = p.lng else { return nil }
        return here.distance(from: CLLocation(latitude: lat, longitude: lng))
    }

    /// "6 min" walking, estimated: straight line x 1.3 for paths, at 80 m/min.
    /// Off campus it switches to miles; far away it says nothing.
    func walkLabel(to p: Place) -> String? {
        guard let m = meters(to: p) else { return nil }
        let minutes = Int((m * 1.3 / 80).rounded(.up))
        if minutes <= 1 { return "1 min" }
        if minutes <= 45 { return "\(minutes) min" }
        let miles = m / 1609.34
        return miles < 30 ? String(format: "%.1f mi", miles) : nil
    }
}
