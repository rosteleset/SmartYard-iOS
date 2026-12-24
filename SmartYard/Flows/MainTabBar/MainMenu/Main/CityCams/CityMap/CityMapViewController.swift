//
//  CityMapViewController.swift
//  SmartYard
//
//  Created by Александр Васильев on 14.02.2021.
//  Copyright © 2021 Sesameware. All rights reserved.
//

import UIKit
import MapboxMaps
import JGProgressHUD
import RxSwift
import RxCocoa

final class CityMapViewController: BaseViewController, LoaderPresentable {
    
    @IBOutlet private weak var headerView: HeaderView!
    @IBOutlet private weak var containerView: UIView!
    @IBOutlet private weak var fakeNavBar: FakeNavBar!
    private var mapView: MapView!
    
    var loader: JGProgressHUD?
    
    private let viewModel: CityMapViewModel
    
    private let cameraSelectedTrigger = PublishSubject<Int>()
    private var annotationManager: PointAnnotationManager!
    private var parkingAnnotations: PointAnnotationManager!
    private var parkingTransitionDuration: TimeInterval { UIAccessibility.isReduceMotionEnabled ? 0 : 0.3 }
    private var cameras: [CityCameraObject] = []
    private let parkingButton = UIButton(type: .custom)
    private let parkingButtonHeight: CGFloat = 44
    private let parkingButtonBottomInset: CGFloat = 32
    private var styleLoadedSubscription: AnyCancelable?
    
    init(viewModel: CityMapViewModel) {
        self.viewModel = viewModel
        super.init(nibName: nil, bundle: nil)
    }
    
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    fileprivate func configureUI() {
        fakeNavBar.setText(L10n.Tab.menu)

        headerView.setText(L10n.Camera.City.publicCamerasTitle)
        configureParkingButton()
    }

    fileprivate func configureMapBox() {
        let cameraOptions = CameraOptions(
            center: Constants.defaultMapCenterCoordinates,
            zoom: 8,
            bearing: .zero,
            pitch: .zero
        )
        let styleURI: StyleURI
        if traitCollection.userInterfaceStyle == .dark {
            styleURI = StyleURI(url: URL(string: "mapbox://styles/mapbox/dark-v11")!)!
        } else {
            styleURI = StyleURI(url: URL(string: "mapbox://styles/mapbox/streets-v11")!)!
        }
        let options = MapInitOptions(
            cameraOptions: cameraOptions,
            styleURI: styleURI
        )
        mapView = MapView(frame: containerView.bounds, mapInitOptions: options)
        styleLoadedSubscription = mapView.mapboxMap.onStyleLoaded.observe { [weak self] _ in
            self?.localizeMapLabels()
        }
        annotationManager = mapView.annotations.makePointAnnotationManager()
        parkingAnnotations = mapView.annotations.makePointAnnotationManager(
            layerPosition: .above(annotationManager.layerId)
        )
        annotationManager.iconAllowOverlap = true
        parkingAnnotations.iconAllowOverlap = true
        parkingAnnotations.iconOpacity = parkingButton.isSelected ? 1 : 0
        mapView.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(mapView)
        mapView.alignToView(containerView)
    }

    private func localizeMapLabels() {
        let language = Bundle.main.preferredLocalizations.first ?? "ru"

        do {
            // Reapply after every style load, preserving the style's fallback to local names.
            try mapView.mapboxMap.localizeLabels(into: Locale(identifier: language))
        } catch {
            print("Mapbox label localization failed for \(language): \(error)")
        }
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        configureUI()
        configureMapBox()
        bind()

        registerForTraitChanges(
            UITraitCollection.systemTraitsAffectingColorAppearance,
            action: #selector(handleColorAppearanceChange)
        )
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if !parkingButton.isHidden { updateAnnotations() }
    }

    private func getCityCamImage() -> UIImage {
        let style = CircleIconStyle.Others.cam
        let bounds = CGRect(x: 0, y: 0, width: 30, height: 30)
        let inset = style.borderWidth / 2
        let circle = UIBezierPath(ovalIn: bounds.insetBy(dx: inset, dy: inset))
        let iconColor = style.iconColor.resolvedColor(with: traitCollection)
        let icon = style.image?.withTintColor(iconColor, renderingMode: .alwaysOriginal)
        return UIGraphicsImageRenderer(size: bounds.size).image { _ in
            style.circleColor.resolvedColor(with: traitCollection).setFill()
            circle.fill()
            if let border = style.borderColor {
                border.resolvedColor(with: traitCollection).setStroke()
                circle.lineWidth = style.borderWidth
                circle.stroke()
            }
            if let icon {
                icon.draw(at: CGPoint(x: bounds.midX - icon.size.width / 2, y: bounds.midY - icon.size.height / 2))
            }
        }
    }

    private func setParkingOpacity(duration: TimeInterval) {
        // Mapbox interpolates the overlay while both sets of markers stay anchored to the map.
        try? mapView.mapboxMap.setLayerProperty(
            for: parkingAnnotations.layerId,
            property: "icon-opacity-transition",
            value: ["duration": Int(duration * 1_000)]
        )
        parkingAnnotations.iconOpacity = parkingButton.isSelected ? 1 : 0
    }

    private func updateAnnotations() {
        parkingButton.isHidden = !cameras.contains { $0.parking != nil }
        var counts: [PointAnnotation] = []
        let image = getCityCamImage()
        let imageName = "CityCamResolved-\(traitCollection.userInterfaceStyle.rawValue)"
        
        var markers: [String: UIImage] = [:]
        let points = cameras.map { camera -> PointAnnotation in
            var point = PointAnnotation(coordinate: camera.position)
            point.tapHandler = { [weak self] _ -> Bool in
                self?.cameraSelectedTrigger.onNext(camera.cameraNumber)
                return true
            }
            point.iconAnchor = .center
            point.image = .init(image: image, name: imageName)
            if let parking = camera.parking {
                let load = parking.load
                let key = parking.markerKey(for: load)
                let marker = markers[key] ?? parking.markerImage(for: load)
                markers[key] = marker
                var count = point
                count.image = .init(image: marker, name: key)
                counts.append(count)
            }
            return point
        }
        
        annotationManager.annotations = points
        parkingAnnotations.annotations = counts
    }
    
    private var cameraPadding: UIEdgeInsets {
        let bottom = parkingButton.isHidden
            ? 50
            : view.safeAreaInsets.bottom + parkingButtonBottomInset + parkingButtonHeight + 24
        return UIEdgeInsets(top: 50, left: 50, bottom: bottom, right: 50)
    }

    func bind() {
        let reload = rx.isVisible
            .distinctUntilChanged()
            .flatMapLatest { visible -> Observable<Void> in
                guard visible else { return .empty() }
                return NotificationCenter.default.rx.notification(UIApplication.willEnterForegroundNotification)
                    .map { _ in () }
                    .startWith(())
            }
        let input = CityMapViewModel.Input(
            reload: reload.asDriverOnErrorJustComplete(),
            cameraSelected: cameraSelectedTrigger.asDriverOnErrorJustComplete(),
            backTrigger: fakeNavBar.rx.backButtonTap.asDriver()
        )
        
        let output = viewModel.transform(input)
        
        output.cameras
            .drive(
                onNext: { [weak self] cameras in
                    guard let self = self else {
                        return
                    }
                    
                    let shouldFitMap = self.cameras.isEmpty
                    self.cameras = cameras
                    self.updateAnnotations()
                    guard shouldFitMap else { return }
                    
                    let annotationCoordinates = cameras
                        .map { $0.position }
                    
                    switch annotationCoordinates.withoutDuplicates().count {
                    case 1:
                        let camera = CameraOptions(center: annotationCoordinates.first!, zoom: 17)
                        self.mapView.mapboxMap.setCamera(to: camera)
                    case let count where count > 1:
                        let camera = self.mapView.mapboxMap.camera(
                            for: annotationCoordinates,
                            padding: self.cameraPadding,
                            bearing: .none,
                            pitch: .none
                        )
                        self.mapView.mapboxMap.setCamera(to: camera)
                    default: break
                    }
                }
            )
            .disposed(by: disposeBag)
        
        output.isLoading
            .debounce(.milliseconds(25))
            .drive(
                onNext: { [weak self] isLoading in
                    guard let self = self else {
                        return
                    }
                    self.updateLoader(isEnabled: isLoading, detailText: nil, loaderContainer: self.mapView)
                }
            )
            .disposed(by: disposeBag)
    }
}

extension CityMapViewController {
    
    @objc private func handleColorAppearanceChange() {
        updateMapStyle()
        updateAnnotations()
    }
    
    private func updateMapStyle() {
        let styleURI: StyleURI
        if traitCollection.userInterfaceStyle == .dark {
            styleURI = StyleURI(url: URL(string: "mapbox://styles/mapbox/dark-v11")!)!
        } else {
            styleURI = StyleURI(url: URL(string: "mapbox://styles/mapbox/streets-v11")!)!
        }
        mapView.mapboxMap.loadStyle(styleURI)
    }

}

private extension CityMapViewController {
    func configureParkingButton() {
        let title = UILabel()
        title.text = L10n.Camera.City.Parking.mapButton
        title.font = .SourceSansPro.semibold(size: 18)
        let icon = UIImageView(image: UIImage(systemName: "parkingsign.square"))
        icon.preferredSymbolConfiguration = .init(pointSize: 18, weight: .semibold)
        let content = UIStackView.horizontal(
            paddings: .init(top: 0, leading: 18, bottom: 0, trailing: 18),
            spacing: 7,
            alignment: .center
        )
        content.add {
            icon
            title
        }
        content.isUserInteractionEnabled = false
        setupParkingButton(content: content, label: title.text)
        func applySelection(_ selected: Bool, duration: TimeInterval) {
            let foreground: UIColor = selected ? .white : .SmartYard.semiBlack
            let options: UIView.AnimationOptions = [.beginFromCurrentState, .allowUserInteraction]
            UIView.animate(withDuration: duration, delay: 0, options: options) {
                content.backgroundColor = selected ? .SmartYard.blue : .SmartYard.secondBackgroundColor
            }
            UIView.transition(with: title, duration: duration, options: options.union(.transitionCrossDissolve)) {
                title.textColor = foreground
            }
            UIView.transition(with: icon, duration: duration, options: options.union(.transitionCrossDissolve)) {
                icon.tintColor = foreground
            }
        }
        applySelection(parkingButton.isSelected, duration: 0)
        parkingButton.rx.tap
            .subscribe(with: self) { owner, _ in
                owner.parkingButton.isSelected.toggle()
                UserDefaults.standard.showsParkingOnCityMap = owner.parkingButton.isSelected
                let duration = owner.parkingTransitionDuration
                owner.setParkingOpacity(duration: duration)
                applySelection(owner.parkingButton.isSelected, duration: duration)
            }
            .disposed(by: disposeBag)
    }

    func setupParkingButton(content: UIStackView, label: String?) {
        parkingButton.pinSubview(content)
        parkingButton.accessibilityIdentifier = "city.map.parking"
        parkingButton.accessibilityLabel = label
        content.addBackground(color: .SmartYard.secondBackgroundColor, cornerRadius: parkingButtonHeight / 2)
        parkingButton.layer.shadowColor = UIColor.black.cgColor
        parkingButton.layer.shadowOffset = CGSize(width: 0, height: 3)
        parkingButton.layer.shadowOpacity = 0.2
        parkingButton.layer.shadowRadius = 8
        parkingButton.isSelected = UserDefaults.standard.showsParkingOnCityMap
        parkingButton.isHidden = true
        view.addSubview(parkingButton) { make in
            make.height.equalTo(parkingButtonHeight)
            make.centerX.equalTo(containerView)
            make.width.lessThanOrEqualTo(containerView).offset(-32)
            make.bottom.equalTo(view.safeAreaLayoutGuide.snp.bottom).inset(parkingButtonBottomInset)
        }
    }
}

extension ParkingSummary {
    func markerImage(for load: ParkingLoad) -> UIImage {
        let size = CGSize(width: 30, height: 30)
        return UIGraphicsImageRenderer(size: size).image { _ in
            let circle = UIBezierPath(ovalIn: CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5))
            load.color.setFill()
            circle.fill()
            UIColor.white.setStroke()
            circle.stroke()
            let text = NSAttributedString(
                string: markerLabel,
                attributes: [
                    .foregroundColor: UIColor(white: 0.06, alpha: 1),
                    .font: UIFont.boldSystemFont(ofSize: free > 99 ? 12 : 15)
                ]
            )
            let bounds = text.size()
            text.draw(at: CGPoint(x: (size.width - bounds.width) / 2, y: (size.height - bounds.height) / 2))
        }
    }
}
