import Foundation
import CoreLocation
import SwiftSignalKit

public struct DeviceLocationSpoofState: Equatable {
    public var coordinate: CLLocationCoordinate2D
    public var horizontalAccuracy: Double
    public var walkMode: Bool
    public var spoofWithoutPermission: Bool

    public init(
        coordinate: CLLocationCoordinate2D,
        horizontalAccuracy: Double = 6.5,
        walkMode: Bool = false,
        spoofWithoutPermission: Bool = true
    ) {
        self.coordinate = coordinate
        self.horizontalAccuracy = horizontalAccuracy
        self.walkMode = walkMode
        self.spoofWithoutPermission = spoofWithoutPermission
    }

    public static func ==(lhs: DeviceLocationSpoofState, rhs: DeviceLocationSpoofState) -> Bool {
        return lhs.coordinate.latitude == rhs.coordinate.latitude
            && lhs.coordinate.longitude == rhs.coordinate.longitude
            && lhs.horizontalAccuracy == rhs.horizontalAccuracy
            && lhs.walkMode == rhs.walkMode
            && lhs.spoofWithoutPermission == rhs.spoofWithoutPermission
    }

    /// Computes a synthetic location; when `walkMode` is enabled, moves smoothly along a ~35 m loop at ~1.25 m/s.
    public func makeLocation(at timestamp: TimeInterval = CFAbsoluteTimeGetCurrent()) -> (CLLocation, Double?) {
        var lat = self.coordinate.latitude
        var lon = self.coordinate.longitude
        var course: Double = -1.0
        var speed: Double = 0.0
        var heading: Double? = nil

        if self.walkMode {
            let radiusMeters = 35.0
            let walkSpeed = 1.25
            let angularSpeed = walkSpeed / radiusMeters
            let angle = (timestamp * angularSpeed).truncatingRemainder(dividingBy: 2.0 * .pi)
            let latOffset = (radiusMeters * cos(angle)) / 111_320.0
            let cosLat = max(0.01, cos(lat * .pi / 180.0))
            let lonOffset = (radiusMeters * sin(angle)) / (111_320.0 * cosLat)
            lat = max(-89.9999, min(89.9999, lat + latOffset))
            lon += lonOffset
            if lon > 180.0 { lon -= 360.0 }
            if lon < -180.0 { lon += 360.0 }
            let bearing = (angle * 180.0 / .pi + 90.0).truncatingRemainder(dividingBy: 360.0)
            course = bearing >= 0.0 ? bearing : bearing + 360.0
            speed = walkSpeed
            heading = course
        }

        let location = CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
            altitude: 15.0,
            horizontalAccuracy: max(1.0, self.horizontalAccuracy),
            verticalAccuracy: 10.0,
            course: course,
            speed: speed,
            timestamp: Date()
        )
        return (location, heading)
    }
}

public enum DeviceLocationMode: Int32 {
    case preciseForeground = 0
    case preciseAlways = 1
}

private final class DeviceLocationSubscriber {
    let id: Int32
    let mode: DeviceLocationMode
    let update: (CLLocation, Double?) -> Void
    
    init(id: Int32, mode: DeviceLocationMode, update: @escaping (CLLocation, Double?) -> Void) {
        self.id = id
        self.mode = mode
        self.update = update
    }
}

private func getTopMode(subscribers: [DeviceLocationSubscriber]) -> DeviceLocationMode? {
    var mode: DeviceLocationMode?
    for subscriber in subscribers {
        if mode == nil || subscriber.mode.rawValue > mode!.rawValue {
            mode = subscriber.mode
        }
    }
    return mode
}

public final class DeviceLocationManager: NSObject {
    public static var spoofProvider: (() -> DeviceLocationSpoofState?)?
    public static let spoofStateUpdatedPipe = ValuePipe<Void>()

    public static func notifySpoofStateUpdated() {
        DeviceLocationManager.spoofStateUpdatedPipe.putNext(Void())
    }

    private let queue: Queue
    private let log: ((String) -> Void)?
    
    private let manager: CLLocationManager
    private var requestedAuthorization = false
    private var isHardwareUpdating = false
    private var spoofTimer: SwiftSignalKit.Timer?
    private let spoofUpdateDisposable = MetaDisposable()
    
    private var nextSubscriberId: Int32 = 0
    private var subscribers: [DeviceLocationSubscriber] = []
    private var currentTopMode: DeviceLocationMode?
    
    private var currentLocation: CLLocation?
    private var currentHeading: CLHeading?
    
    public init(queue: Queue, log: ((String) -> Void)? = nil) {
        assert(queue.isCurrent())
        
        self.queue = queue
        self.log = log
        self.manager = CLLocationManager()
        
        super.init()
        
        self.manager.delegate = self
        self.manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        self.manager.distanceFilter = kCLDistanceFilterNone
        self.manager.activityType = .other
        self.manager.pausesLocationUpdatesAutomatically = false
        self.manager.headingFilter = 2.0
        if #available(iOS 11.0, *) {
            self.manager.showsBackgroundLocationIndicator = true
        }
        self.spoofUpdateDisposable.set((DeviceLocationManager.spoofStateUpdatedPipe.signal()
        |> deliverOn(queue)).start(next: { [weak self] _ in
            self?.refreshLocationSource()
        }))
    }

    deinit {
        self.spoofTimer?.invalidate()
        self.spoofUpdateDisposable.dispose()
    }
    
    public func push(mode: DeviceLocationMode, updated: @escaping (CLLocation, Double?) -> Void) -> Disposable {
        assert(self.queue.isCurrent())
        
        let id = self.nextSubscriberId
        self.nextSubscriberId += 1
        self.subscribers.append(DeviceLocationSubscriber(id: id, mode: mode, update: updated))
        
        if let spoof = DeviceLocationManager.spoofProvider?() {
            let (location, heading) = spoof.makeLocation()
            self.currentLocation = location
            updated(location, heading)
        } else if let currentLocation = self.currentLocation {
            updated(currentLocation, self.currentHeading?.effectiveHeading)
        }
        
        self.updateTopMode()
        
        let queue = self.queue
        return ActionDisposable { [weak queue, weak self] in
            if let queue = queue {
                queue.async {
                    if let strongSelf = self {
                        loop: for i in 0 ..< strongSelf.subscribers.count {
                            if strongSelf.subscribers[i].id == id {
                                strongSelf.subscribers.remove(at: i)
                                break loop
                            }
                        }
                        
                        strongSelf.updateTopMode()
                    }
                }
            }
        }
    }
    
    private func updateTopMode() {
        assert(self.queue.isCurrent())
        
        let previousTopMode = self.currentTopMode
        let topMode = getTopMode(subscribers: self.subscribers)
        if topMode != previousTopMode {
            self.currentTopMode = topMode
            if let topMode = topMode {
                self.log?("setting mode \(topMode)")
                switch topMode {
                case .preciseForeground:
                    self.manager.allowsBackgroundLocationUpdates = false
                case .preciseAlways:
                    self.manager.allowsBackgroundLocationUpdates = true
                }
            } else {
                self.currentLocation = nil
                self.log?("stopped")
            }
            self.refreshLocationSource()
        }
    }

    private func emitSpoofLocation(_ spoof: DeviceLocationSpoofState) {
        let (location, heading) = spoof.makeLocation()
        self.currentLocation = location
        for subscriber in self.subscribers {
            subscriber.update(location, heading)
        }
    }

    private func refreshLocationSource() {
        assert(self.queue.isCurrent())
        self.spoofTimer?.invalidate()
        self.spoofTimer = nil

        guard self.currentTopMode != nil else {
            if self.isHardwareUpdating {
                self.isHardwareUpdating = false
                self.manager.stopUpdatingLocation()
                self.manager.stopUpdatingHeading()
            }
            return
        }

        if let spoof = DeviceLocationManager.spoofProvider?() {
            if self.isHardwareUpdating {
                self.isHardwareUpdating = false
                self.manager.stopUpdatingLocation()
                self.manager.stopUpdatingHeading()
            }
            self.emitSpoofLocation(spoof)
            if spoof.walkMode {
                let timer = SwiftSignalKit.Timer(timeout: 2.0, repeat: true, completion: { [weak self] in
                    guard let self, self.currentTopMode != nil, let activeSpoof = DeviceLocationManager.spoofProvider?() else {
                        return
                    }
                    self.emitSpoofLocation(activeSpoof)
                }, queue: self.queue)
                self.spoofTimer = timer
                timer.start()
            }
        } else if !self.isHardwareUpdating {
            if !self.requestedAuthorization {
                self.requestedAuthorization = true
                self.manager.requestAlwaysAuthorization()
            }
            self.isHardwareUpdating = true
            self.manager.startUpdatingLocation()
            self.manager.startUpdatingHeading()
        }
    }
}

extension CLHeading {
    var effectiveHeading: Double? {
        if self.headingAccuracy < 0.0 {
            return nil
        }
        if self.trueHeading > 0.0 {
            return self.trueHeading
        } else {
            return self.magneticHeading
        }
    }
}

extension DeviceLocationManager: CLLocationManagerDelegate {
    public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        assert(self.queue.isCurrent())
        
        if DeviceLocationManager.spoofProvider?() != nil {
            return
        }
        if let location = locations.first {
            if self.currentTopMode != nil {
                self.currentLocation = location
                for subscriber in self.subscribers {
                    subscriber.update(location, self.currentHeading?.effectiveHeading)
                }
            }
        }
    }
    
    public func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        assert(self.queue.isCurrent())
        
        if DeviceLocationManager.spoofProvider?() != nil {
            return
        }
        if self.currentTopMode != nil {
            self.currentHeading = newHeading
            if let currentLocation = self.currentLocation {
                for subscriber in self.subscribers {
                    subscriber.update(currentLocation, newHeading.effectiveHeading)
                }
            }
        }
    }
}

public func currentLocationManagerCoordinate(manager: DeviceLocationManager, timeout timeoutValue: Double) -> Signal<CLLocationCoordinate2D?, NoError> {
    return (
        Signal { subscriber in
            let disposable = manager.push(mode: .preciseForeground, updated: { location, _ in
                subscriber.putNext(location.coordinate)
                subscriber.putCompletion()
            })
            return disposable
        }
        |> runOn(Queue.mainQueue())
    )
    |> timeout(timeoutValue, queue: Queue.mainQueue(), alternate: .single(nil))
}
