import BluetoothAccess
import Combine
import RxSwift
import RxCocoa
import UIKit

@preconcurrency
@MainActor
final class SYBluetoothShortcutStore: ObservableObject {
    enum KeyState { case loading, missing, issued, failed, disabled }

    private struct Preferences: Codable {
        var session: String
        var configured = false
        var automatic = true
        var distance = 50
        var showOnHome = false
    }

    @Published private(set) var keyState: KeyState = .loading
    @Published private(set) var status = SYBluetoothAvailabilityStore.Status.checking
    @Published private(set) var opensAutomatically = true
    @Published private(set) var activationDistance = 50
    @Published private(set) var prepared = false
    @Published private(set) var sending = false
    @Published private(set) var showsOpenOnHome = false
    @Published var isAddressesVisible = false
    @Published var message: String?

    private let api: APIWrapper
    private let access: AccessService
    private let session: BluetoothSession?
    private let availability = SYBluetoothAvailabilityStore()
    private let cache = SYBluetoothKeyCache()
    private let bag = DisposeBag()
    private let preferenceKey = "bluetooth.openingPreferences"
    private var preferences: Preferences?
    private var key: String?
    private var refreshTask: Task<Void, Never>?
    private var screenVisible = false
    private var requestedPermissions = false
    private var lastRefresh: Date?
    private var lastBackground: Date?

    #if DEBUG && targetEnvironment(simulator)
    private let preview = ProcessInfo.processInfo.arguments.contains("-bluetoothKeyEnabled")
    let previewsShortcutAsTab = ProcessInfo.processInfo.arguments.contains("-previewBluetoothTab")
    #else
    private let preview = false
    let previewsShortcutAsTab = false
    #endif

    var hasIssuedKey: Bool { keyState == .issued }
    var canRequestKey: Bool { !preview && keyState == .missing && access.isBluetoothKeyAvailable }
    var ready: Bool { hasIssuedKey && status == .ready }

    init(api: APIWrapper, access: AccessService) {
        self.api = api
        self.access = access
        session = BluetoothModule.device.map(BluetoothSession.init)
        access.bluetoothModuleAvailable = session != nil || preview
    }

    func start() {
        guard access.bluetoothModuleAvailable else { return }
        availability.onChange = { [weak self] status in
            guard let self, self.key != nil, self.preferences?.configured == true else { return }
            self.status = status
            self.apply()
        }
        session?.onReady = { [weak self] in self?.prepared = true }
        session?.onFailure = { [weak self] error in self?.handleDeviceFailure(error) }
        Observable.merge(access.optionsUpdated.asObservable(), access.bluetoothSessionChanged.asObservable())
            .observe(on: MainScheduler.instance)
            .subscribe(with: self) { owner, _ in owner.refresh() }
            .disposed(by: bag)
        let notifications = NotificationCenter.default.rx
        notifications.notification(UIApplication.didEnterBackgroundNotification)
            .subscribe(with: self) { owner, _ in
                owner.lastBackground = Date()
                owner.session?.didEnterBackground()
            }
            .disposed(by: bag)
        notifications.notification(UIApplication.willEnterForegroundNotification)
            .subscribe(with: self) { owner, _ in
                owner.session?.willEnterForeground()
                if let date = owner.lastBackground, Date().timeIntervalSince(date) >= 30 {
                    owner.refresh(force: true)
                }
                owner.lastBackground = nil
            }
            .disposed(by: bag)
        notifications.notification(UIApplication.didBecomeActiveNotification)
            .subscribe(with: self) { owner, _ in owner.checkAvailability() }
            .disposed(by: bag)
        refresh()
    }

    func setScreenVisible(_ visible: Bool) {
        screenVisible = visible
        if visible {
            refresh(force: true)
            checkAvailability()
        }
    }

    func refresh(force: Bool = false) {
        guard let scope = access.bluetoothSession else {
            clearSession()
            return
        }
        if preferences?.session != scope { loadSession(scope) }
        guard !preview, refreshTask == nil else { return }
        if !force, let lastRefresh, Date().timeIntervalSince(lastRefresh) < 5 { return }
        if keyState == .failed { keyState = .loading }
        refreshTask = Task { [weak self, api] in
            do {
                let keys = try await api.getBluetoothKeys().value
                guard !Task.isCancelled, let self, self.access.bluetoothSession == scope else { return }
                self.refreshTask = nil
                self.lastRefresh = Date()
                self.receive(keys, scope: scope)
            } catch {
                guard !Task.isCancelled, let self, self.access.bluetoothSession == scope else { return }
                self.refreshTask = nil
                self.handleRefreshFailure(error)
            }
        }
    }

    private func handleRefreshFailure(_ error: Error) {
        if error as? BluetoothKeysResponse.Failure == .accessDenied {
            invalidateKey(state: .failed)
        } else if key == nil {
            keyState = .failed
        } else if screenVisible {
            message = L10n.Settings.BluetoothKey.refreshFailed
        }
    }

    private func handleDeviceFailure(_ error: Error) {
        guard ready, let session else { return }
        if BluetoothModule.needsLocation(error) {
            status = .blocked(.locationDenied)
            apply()
            return
        }
        if let applied = session.appliedConfiguration {
            opensAutomatically = applied.automatic
            activationDistance = applied.distance
            savePreferences()
            prepared = true
        }
        if screenVisible { message = L10n.Settings.BluetoothKey.applyFailed }
    }

    func setShowOnHome(_ value: Bool) {
        guard ready else { return }
        showsOpenOnHome = value
        savePreferences()
    }

    func setAutomatic(_ value: Bool) {
        guard ready else { return }
        opensAutomatically = value
        savePreferences()
        apply()
    }

    func setDistance(_ value: Int) {
        guard ready, (1...100).contains(value), value != activationDistance else { return }
        activationDistance = value
        savePreferences()
        apply()
    }

    func open(report: @escaping (String) -> Void) {
        guard !sending else { return }
        guard ready, prepared, let scope = preferences?.session, access.bluetoothSession == scope, let session else {
            report(unavailableMessage)
            return
        }
        sending = true
        Task {
            defer { sending = false }
            do {
                try await session.open()
                if access.bluetoothSession == scope { report(L10n.Settings.BluetoothKey.sent) }
            } catch {
                if access.bluetoothSession == scope { report(unavailableMessage) }
            }
        }
    }

    private var unavailableMessage: String {
        switch status {
        case .blocked(.bluetoothOff): return L10n.Settings.BluetoothKey.bluetoothOffMessage
        case .blocked(.accessDenied): return L10n.Settings.BluetoothKey.bluetoothDeniedMessage
        case .blocked(.locationDenied): return L10n.Settings.BluetoothKey.locationDeniedMessage
        default: return L10n.Settings.BluetoothKey.manualOpeningUnavailable
        }
    }
}

private extension SYBluetoothShortcutStore {
    func receive(_ keys: [String], scope: String) {
        guard keys.count == 1, let incoming = keys.first else {
            invalidateKey(state: keys.isEmpty ? .missing : .failed)
            return
        }
        if incoming != key {
            cache.save(incoming, session: scope)
            key = incoming
        }
        keyState = .issued
        checkAvailability()
    }

    func loadSession(_ scope: String) {
        if preferences != nil { clearSession() }
        var values = Preferences(session: scope)
        if !preview, let data = UserDefaults.standard.data(forKey: preferenceKey),
           let saved = try? JSONDecoder().decode(Preferences.self, from: data),
           saved.session == scope, (1...100).contains(saved.distance) {
            values = saved
        }
        preferences = values
        showsOpenOnHome = values.showOnHome
        opensAutomatically = values.automatic
        activationDistance = values.distance
        if preview {
            prepared = true
            keyState = ProcessInfo.processInfo.arguments.contains("-previewIssuedBluetoothKey") ? .issued : .missing
            let warning = UserDefaults.standard.string(forKey: "previewBluetoothWarning")
            status = warning.flatMap(SYBluetoothAvailabilityStore.Warning.init).map { .blocked($0) } ?? .ready
            return
        }
        key = cache.read(session: scope)
        keyState = key == nil ? .loading : .issued
        checkAvailability()
    }

    func checkAvailability() {
        guard !preview, key != nil, let session else { return }
        if screenVisible, !requestedPermissions, UIApplication.shared.applicationState == .active {
            requestedPermissions = true
            do {
                try session.requestPermissions()
                preferences?.configured = true
                savePreferences()
            } catch {
                message = L10n.Settings.BluetoothKey.applyFailed
            }
        }
        if preferences?.configured == true { availability.refresh() }
    }

    func apply() {
        guard !preview else { return }
        prepared = false
        guard let key, ready, preferences?.session == access.bluetoothSession else {
            session?.apply(nil)
            return
        }
        session?.apply(.init(key: key, distance: activationDistance, automatic: opensAutomatically))
    }

    func savePreferences() {
        guard !preview, var values = preferences else { return }
        values.automatic = opensAutomatically
        values.distance = activationDistance
        values.showOnHome = showsOpenOnHome
        preferences = values
        UserDefaults.standard.set(try? JSONEncoder().encode(values), forKey: preferenceKey)
    }

    func invalidateKey(state: KeyState) {
        prepared = false
        key = nil
        keyState = state
        status = .checking
        session?.apply(nil)
        if !preview { cache.clear() }
    }

    func clearSession() {
        refreshTask?.cancel()
        refreshTask = nil
        lastRefresh = nil
        preferences = nil
        requestedPermissions = false
        showsOpenOnHome = false
        message = nil
        invalidateKey(state: .disabled)
        if !preview { UserDefaults.standard.removeObject(forKey: preferenceKey) }
    }
}
