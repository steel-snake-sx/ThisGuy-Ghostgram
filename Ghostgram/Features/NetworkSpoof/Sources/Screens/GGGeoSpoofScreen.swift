import Foundation
import UIKit
import MapKit
import CoreLocation
import Display
import SwiftSignalKit
import AccountContext
import TelegramPresentationData
import AlertUI
import PresentationDataUtils
import GGCore

func ggSpoofMakeGeoController(context: AccountContext) -> ViewController {
    weak var weakController: ViewController?
    let latDraft = Atomic<String?>(value: nil)
    let lonDraft = Atomic<String?>(value: nil)
    let draftVersion = ValuePromise<Int>(0, ignoreRepeated: false)
    let bumpDraft: () -> Void = {
        draftVersion.set(Int.random(in: 1 ... Int.max))
    }

    let model = combineLatest(
        queue: .mainQueue(),
        GGNetworkSpoofSettings.geoSpoofEnabled.signal,
        GGNetworkSpoofSettings.geoSpoofLatitude.signal,
        GGNetworkSpoofSettings.geoSpoofLongitude.signal,
        GGNetworkSpoofSettings.geoSpoofPreset.signal,
        GGNetworkSpoofSettings.geoSpoofWalkMode.signal,
        GGNetworkSpoofSettings.geoSpoofWithoutPermission.signal,
        draftVersion.get(),
        GGLocalization.shared.languageCodeSignal
    )
    |> map { enabled, lat, lon, presetId, walkMode, withoutPermission, _, _ -> GGSpoofScreenModel in
        var screen = GGSpoofScreenModel(title: GGStrings.NetworkSpoof.Geo.title)
        screen.sections.append([
            GGSpoofRow(id: "enabled", kind: .toggle(title: GGStrings.NetworkSpoof.Geo.enable, value: enabled, enabled: true)),
            GGSpoofRow(id: "walk", kind: .toggle(title: GGStrings.NetworkSpoof.Geo.walkMode, value: walkMode, enabled: true)),
            GGSpoofRow(id: "withoutPerm", kind: .toggle(title: GGStrings.NetworkSpoof.Geo.withoutPermission, value: withoutPermission, enabled: true)),
            GGSpoofRow(id: "options.footer", kind: .footer(GGStrings.NetworkSpoof.Geo.footer))
        ])
        screen.toggle["enabled"] = { GGNetworkSpoofSettings.geoSpoofEnabled.set($0) }
        screen.toggle["walk"] = { GGNetworkSpoofSettings.geoSpoofWalkMode.set($0) }
        screen.toggle["withoutPerm"] = { GGNetworkSpoofSettings.geoSpoofWithoutPermission.set($0) }

        let latText = latDraft.with { $0 } ?? GGGeoSpoof.formatCoordinate(lat)
        let lonText = lonDraft.with { $0 } ?? GGGeoSpoof.formatCoordinate(lon)
        screen.sections.append([
            GGSpoofRow(id: "coords.header", kind: .header(GGStrings.NetworkSpoof.Geo.coordsHeader)),
            GGSpoofRow(id: "coords.map", kind: .action(title: GGStrings.NetworkSpoof.Geo.pickOnMap, destructive: false, enabled: true)),
            GGSpoofRow(id: "coords.lat", kind: .numberInput(title: GGStrings.NetworkSpoof.Geo.latLabel, text: latText, placeholder: "55.75580")),
            GGSpoofRow(id: "coords.lon", kind: .numberInput(title: GGStrings.NetworkSpoof.Geo.lonLabel, text: lonText, placeholder: "37.61730"))
        ])
        screen.tap["coords.map"] = {
            let picker = GGGeoMapPickerController(
                context: context,
                initialCoordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                onSelect: { coord in
                    let _ = latDraft.swap(nil)
                    let _ = lonDraft.swap(nil)
                    GGNetworkSpoofSettings.geoSpoofLatitude.set(coord.latitude)
                    GGNetworkSpoofSettings.geoSpoofLongitude.set(coord.longitude)
                    GGNetworkSpoofSettings.geoSpoofPreset.set(GGGeoSpoof.customPresetId)
                    bumpDraft()
                }
            )
            (weakController?.navigationController as? NavigationController)?.pushViewController(picker)
        }
        screen.text["coords.lat"] = { value in
            let _ = latDraft.swap(value)
            bumpDraft()
        }
        screen.text["coords.lon"] = { value in
            let _ = lonDraft.swap(value)
            bumpDraft()
        }

        let hasDraft = latDraft.with { $0 != nil } || lonDraft.with { $0 != nil }
        if hasDraft {
            screen.rightButton = (GGStrings.NetworkSpoof.done, {
                let rawLat = latDraft.with { $0 } ?? GGGeoSpoof.formatCoordinate(lat)
                let rawLon = lonDraft.with { $0 } ?? GGGeoSpoof.formatCoordinate(lon)
                guard let parsedLat = GGGeoSpoof.parseCoordinate(rawLat, min: -90.0, max: 90.0),
                      let parsedLon = GGGeoSpoof.parseCoordinate(rawLon, min: -180.0, max: 180.0) else {
                    let presentationData = context.sharedContext.currentPresentationData.with { $0 }
                    let alert = textAlertController(context: context, title: GGStrings.NetworkSpoof.Geo.title, text: GGStrings.NetworkSpoof.Geo.invalidCoords, actions: [
                        TextAlertAction(type: .defaultAction, title: presentationData.strings.Common_OK, action: {})
                    ])
                    weakController?.present(alert, in: .window(.root))
                    return
                }
                let _ = latDraft.swap(nil)
                let _ = lonDraft.swap(nil)
                GGNetworkSpoofSettings.geoSpoofLatitude.set(parsedLat)
                GGNetworkSpoofSettings.geoSpoofLongitude.set(parsedLon)
                GGNetworkSpoofSettings.geoSpoofPreset.set(GGGeoSpoof.customPresetId)
                bumpDraft()
                weakController?.view.endEditing(true)
            })
        }

        var presetRows: [GGSpoofRow] = [GGSpoofRow(id: "presets.header", kind: .header(GGStrings.NetworkSpoof.Geo.presetsHeader))]
        for preset in GGGeoSpoof.presets {
            let rowId = "preset.\(preset.id)"
            let label = "\(GGGeoSpoof.formatCoordinate(preset.latitude)), \(GGGeoSpoof.formatCoordinate(preset.longitude))"
            presetRows.append(GGSpoofRow(id: rowId, kind: .check(title: GGGeoSpoof.presetTitle(preset.id), label: label, checked: presetId == preset.id)))
            screen.tap[rowId] = {
                let _ = latDraft.swap(nil)
                let _ = lonDraft.swap(nil)
                GGNetworkSpoofSettings.geoSpoofLatitude.set(preset.latitude)
                GGNetworkSpoofSettings.geoSpoofLongitude.set(preset.longitude)
                GGNetworkSpoofSettings.geoSpoofPreset.set(preset.id)
                bumpDraft()
            }
        }
        screen.sections.append(presetRows)
        return screen
    }

    let controller = ggSpoofMakeListController(context: context, model: model)
    weakController = controller
    return controller
}

private final class GGGeoMapPickerController: ViewController, MKMapViewDelegate {
    private let presentationData: PresentationData
    private let initialCoordinate: CLLocationCoordinate2D
    private let onSelect: (CLLocationCoordinate2D) -> Void

    private let mapView = MKMapView()
    private let pinImageView = UIImageView()
    private let coordLabel = UILabel()

    init(context: AccountContext, initialCoordinate: CLLocationCoordinate2D, onSelect: @escaping (CLLocationCoordinate2D) -> Void) {
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }
        self.initialCoordinate = initialCoordinate
        self.onSelect = onSelect
        super.init(navigationBarPresentationData: NavigationBarPresentationData(presentationData: self.presentationData))
        self.title = GGStrings.NetworkSpoof.Geo.pickOnMap
        self.navigationItem.rightBarButtonItem = UIBarButtonItem(title: GGStrings.NetworkSpoof.done, style: .done, target: self, action: #selector(self.donePressed))
    }

    required init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func loadDisplayNode() {
        self.displayNode = ViewControllerTracingNode()
        self.displayNode.backgroundColor = self.presentationData.theme.list.blocksBackgroundColor
        self.displayNodeDidLoad()
    }

    override func displayNodeDidLoad() {
        super.displayNodeDidLoad()
        // Never activate real GPS inside the spoof picker.
        self.mapView.showsUserLocation = false
        self.mapView.delegate = self
        self.displayNode.view.addSubview(self.mapView)

        let pin = UIView()
        pin.backgroundColor = self.presentationData.theme.list.itemAccentColor
        pin.layer.cornerRadius = 8.0
        pin.layer.borderColor = UIColor.white.cgColor
        pin.layer.borderWidth = 2.5
        self.pinImageView.frame = CGRect(x: 0.0, y: 0.0, width: 16.0, height: 16.0)
        pin.frame = self.pinImageView.bounds
        self.pinImageView.addSubview(pin)
        self.pinImageView.isUserInteractionEnabled = false
        self.displayNode.view.addSubview(self.pinImageView)

        self.coordLabel.font = Font.semibold(14.0)
        self.coordLabel.textAlignment = .center
        self.coordLabel.textColor = .white
        self.coordLabel.backgroundColor = UIColor(white: 0.0, alpha: 0.65)
        self.coordLabel.layer.cornerRadius = 10.0
        self.coordLabel.clipsToBounds = true
        self.displayNode.view.addSubview(self.coordLabel)

        let region = MKCoordinateRegion(center: self.initialCoordinate, latitudinalMeters: 2500.0, longitudinalMeters: 2500.0)
        self.mapView.setRegion(region, animated: false)
        self.updateLabel(self.initialCoordinate)
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        let bounds = CGRect(origin: .zero, size: layout.size)
        self.mapView.frame = bounds
        let topOffset = layout.insets(options: [.statusBar]).top + (self.navigationBar?.frame.height ?? 44.0)
        let bottomOffset = layout.safeInsets.bottom
        let centerY = topOffset + (layout.size.height - topOffset - bottomOffset) / 2.0
        self.pinImageView.center = CGPoint(x: layout.size.width / 2.0, y: centerY)
        self.coordLabel.frame = CGRect(x: 24.0, y: layout.size.height - bottomOffset - 56.0, width: layout.size.width - 48.0, height: 36.0)
    }

    func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
        self.updateLabel(mapView.centerCoordinate)
    }

    private func updateLabel(_ coordinate: CLLocationCoordinate2D) {
        self.coordLabel.text = "\(GGGeoSpoof.formatCoordinate(coordinate.latitude)), \(GGGeoSpoof.formatCoordinate(coordinate.longitude))"
    }

    @objc private func donePressed() {
        let coordinate = self.mapView.centerCoordinate
        self.onSelect(coordinate)
        let _ = (self.navigationController as? NavigationController)?.popViewController(animated: true)
    }
}
