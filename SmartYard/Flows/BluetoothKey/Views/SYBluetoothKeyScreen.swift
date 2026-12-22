//
//  SYBluetoothKeyScreen.swift
//  SmartYard
//
//  Created by Александр Попов.
//  Copyright © 2026 Sesameware. All rights reserved.
//

import SwiftUI

final class SYBluetoothKeyViewController: UIHostingController<SYBluetoothKeyScreen> {
    override var preferredStatusBarStyle: UIStatusBarStyle { .lightContent }
}

private struct SYBluetoothKeyOpenButton: UIViewRepresentable {
    let action: () -> Void

    func makeUIView(context: Context) -> SmartYardActionModeButton {
        let button = SmartYardActionModeButton()
        let openAction = UIAction { [weak button] _ in
            guard button?.isActionAvailable == true else { return }
            action()
        }
        button.addAction(openAction, for: .touchUpInside)
        return button
    }

    func updateUIView(_ button: SmartYardActionModeButton, context: Context) {
        button.isActionAvailable = context.environment.isEnabled
    }
}

private struct SYBluetoothKeyWarningCard: View {
    let warning: SYBluetoothAvailabilityStore.Warning

    @Environment(\.openURL)
    private var openURL

    private var title: String {
        switch warning {
        case .bluetoothOff: return L10n.Settings.BluetoothKey.bluetoothOffTitle
        case .accessDenied: return L10n.Settings.BluetoothKey.bluetoothDeniedTitle
        case .locationDenied: return L10n.Settings.BluetoothKey.locationDeniedTitle
        }
    }

    private var message: String {
        switch warning {
        case .bluetoothOff: return L10n.Settings.BluetoothKey.bluetoothOffMessage
        case .accessDenied: return L10n.Settings.BluetoothKey.bluetoothDeniedMessage
        case .locationDenied: return L10n.Settings.BluetoothKey.locationDeniedMessage
        }
    }

    var body: some View {
        let isDenied = warning != .bluetoothOff
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.circle.fill")
                .resizable()
                .scaledToFit()
                .frame(width: 24, height: 24)
                .foregroundStyle(.orange)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: title)
                    .font(SYFont.semibold(size: 16))
                    .foregroundStyle(SYColor.semiBlack)
                    .accessibilityAddTraits(.isHeader)

                Text(verbatim: message)
                    .font(SYFont.regular(size: 14))
                    .foregroundStyle(SYColor.gray)

                if isDenied {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    } label: {
                        Text(verbatim: L10n.Settings.BluetoothKey.openSettings)
                            .font(SYFont.semibold(size: 16))
                            .frame(minHeight: 44, alignment: .leading)
                            .contentShape(SwiftUI.Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(SYColor.blue)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, isDenied ? 4 : 16)
        .background(SYColor.secondBackground, in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color(uiColor: .SmartYard.grayBorder), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }
}

struct SYBluetoothKeyScreen: View {
    @ObservedObject var shortcut: SYBluetoothShortcutStore
    let goBack: () -> Void
    let requestKey: () async throws -> Void

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    @State private var draftDistance: Double?
    @State private var confirmingRequest = false
    @State private var requesting = false

    private var layoutAnimation: Animation? {
        reduceMotion ? nil : .easeInOut(duration: SYFormModal.layoutAnimationDuration)
    }

    private var isBluetoothReady: Bool { shortcut.ready }
    private var distance: Double { draftDistance ?? Double(shortcut.activationDistance) }

    var body: some View {
        VStack(spacing: 0) {
            header
            content
        }
        .onAppear { shortcut.setScreenVisible(true) }
        .onDisappear { shortcut.setScreenVisible(false) }
        .onChange(of: shortcut.keyState) { _, state in
            if state == .disabled { goBack() }
        }
        .alert(shortcut.message ?? "", isPresented: Binding(
            get: { shortcut.message != nil },
            set: { if !$0 { shortcut.message = nil } }
        )) {
            Button(L10n.Common.ok, role: .cancel) {}
        }
        .background {
            GeometryReader { geometry in
                Image("MainBackground")
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: goBack) {
                HStack(spacing: 8) {
                    Image("BackArrowIcon").renderingMode(.template)
                    Text(verbatim: L10n.Common.back)
                        .font(.system(size: 17))
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .contentShape(SwiftUI.Rectangle())
            }
            .buttonStyle(.plain)

            Text(verbatim: L10n.Settings.BluetoothKey.title)
                .font(SYFont.bold(size: 32))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, SYScreenHeaderLayout.titleTopSpacing)
                .padding([.horizontal, .bottom], 16)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var content: some View {
        Group {
            switch shortcut.keyState {
            case .issued: issuedKeySettings
            case .missing: requestKeyContent
            case .loading, .disabled: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                VStack(spacing: 16) {
                    Text(verbatim: L10n.Settings.BluetoothKey.refreshFailed)
                        .multilineTextAlignment(.center)
                    Button(L10n.Settings.BluetoothKey.retry) { shortcut.refresh(force: true) }
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24)
                .fill(Color(uiColor: .SmartYard.backgroundColor))
                .ignoresSafeArea(.container, edges: .bottom)
        }
    }

    private var issuedKeySettings: some View {
        ScrollView {
            VStack(spacing: 12) {
                if case let .blocked(warning) = shortcut.status {
                    SYBluetoothKeyWarningCard(warning: warning)
                }

                activationSettings
                    .disabled(!isBluetoothReady)
            }
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
            .padding(16)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var activationSettings: some View {
        VStack(spacing: 0) {
            manualOpeningSetting
            settingsSeparator
            settingToggle(
                L10n.Settings.BluetoothKey.showOpenOnHome,
                isOn: Binding(get: { shortcut.showsOpenOnHome }, set: shortcut.setShowOnHome)
            )
            settingsSeparator
            settingToggle(
                L10n.Settings.BluetoothKey.automaticOpening,
                isOn: Binding(get: { shortcut.opensAutomatically }, set: shortcut.setAutomatic)
            )
            if shortcut.opensAutomatically {
                VStack(spacing: 0) {
                    settingsSeparator
                    distanceSetting
                }
                .transition(.opacity)
            }
        }
        .background(SYColor.secondBackground, in: RoundedRectangle(cornerRadius: 12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color(uiColor: .SmartYard.grayBorder), lineWidth: 1)
                .allowsHitTesting(false)
        }
        .animation(layoutAnimation, value: shortcut.opensAutomatically)
    }

    private var manualOpeningSetting: some View {
        HStack(spacing: 16) {
            Text(verbatim: L10n.Settings.BluetoothKey.manualOpening)
                .font(SYFont.regular(size: 14))
                .foregroundStyle(SYColor.semiBlack)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            SYBluetoothKeyOpenButton {
                shortcut.open { shortcut.message = $0 }
            }
            .disabled(shortcut.sending || !shortcut.prepared)
            .frame(width: 84, height: 36)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .frame(minHeight: 64)
    }

    private func settingToggle(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(verbatim: title)
                .font(SYFont.regular(size: 14))
                .foregroundStyle(SYColor.semiBlack)
                .fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(.switch)
        .tint(isBluetoothReady ? Color(uiColor: .SmartYard.darkGreen) : SYColor.gray)
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .frame(minHeight: 64)
    }

    private var settingsSeparator: some View {
        Color(uiColor: .SmartYard.grayBorder)
            .frame(height: 1)
            .padding(.horizontal, 24)
            .accessibilityHidden(true)
    }

    private var distanceSetting: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(verbatim: L10n.Settings.BluetoothKey.activationDistance)
                    .foregroundStyle(SYColor.semiBlack)
                Spacer(minLength: 8)
                Text(verbatim: String(Int(distance.rounded())))
                    .foregroundStyle(isBluetoothReady ? SYColor.blue : SYColor.gray)
                    .monospacedDigit()
            }
            .accessibilityHidden(true)

            Slider(value: Binding(get: { distance }, set: { draftDistance = $0 }), in: 1...100) { editing in
                guard !editing else { return }
                shortcut.setDistance(Int(distance.rounded()))
                draftDistance = nil
            }
            .tint(isBluetoothReady ? SYColor.blue : SYColor.gray)
            .accessibilityLabel(Text(verbatim: L10n.Settings.BluetoothKey.activationDistance))
            .accessibilityValue(Text(verbatim: String(Int(distance.rounded()))))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: shortcut.setDistance(min(100, shortcut.activationDistance + 1))
                case .decrement: shortcut.setDistance(max(1, shortcut.activationDistance - 1))
                @unknown default: break
                }
            }

            HStack {
                Text(verbatim: L10n.Settings.BluetoothKey.nearer)
                Spacer(minLength: 8)
                Text(verbatim: L10n.Settings.BluetoothKey.farther)
            }
            .foregroundStyle(SYColor.gray)
        }
        .font(SYFont.regular(size: 14))
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
    }
}

private extension SYBluetoothKeyScreen {
    var requestKeyContent: some View {
        ViewThatFits(in: .vertical) {
            keyNotIssued
            ScrollView { keyNotIssued }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(L10n.Services.ActivationRequest.requestButton) { confirmingRequest = true }
                .disabled(requesting || !shortcut.canRequestKey)
                .buttonStyle(SYPrimaryButtonStyle())
                .frame(maxWidth: 520)
                .padding(16)
        }
        .alert(L10n.Settings.BluetoothKey.title, isPresented: $confirmingRequest) {
            Button(L10n.Common.cancel, role: .cancel) {}
            Button(L10n.Support.Callback.requestButton) { submitRequest() }
        } message: {
            Text(verbatim: L10n.Settings.BluetoothKey.requestMessage)
        }
    }

    func submitRequest() {
        guard shortcut.canRequestKey, !requesting else { return }
        requesting = true
        Task {
            defer { requesting = false }
            do {
                try await requestKey()
                shortcut.message = L10n.Support.Callback.successMessage
            } catch {
                shortcut.message = error.localizedDescription
            }
        }
    }

    var keyNotIssued: some View {
        VStack(spacing: 8) {
            Text(verbatim: L10n.Settings.BluetoothKey.notIssuedTitle)
                .font(SYFont.bold(size: 24))
                .foregroundStyle(SYColor.semiBlack)
                .accessibilityAddTraits(.isHeader)

            Text(verbatim: L10n.Settings.BluetoothKey.notIssuedMessage)
                .font(SYFont.regular(size: 16))
                .foregroundStyle(SYColor.gray)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: 520)
        .padding(24)
    }
}
