//
//  PopUpManager.swift
//  VocabularyForest
//
//  Created by Yakup Kavak on 21.04.2026.
//

import SwiftUI
import Combine
import DependencyContainer

// MARK: - POPUP MANAGER

class PopupManager: ObservableObject {
    static let shared = PopupManager()
    
    @Published var isPresented: Bool = false
    @Published var currentPopup: AnyView? = nil

    /// Changes with every show, so a dismiss's delayed cleanup never clears a popup that was
    /// shown right after it (e.g. LibraryPopUp closing as the age popup opens).
    private var presentationID = UUID()

    private init() {}
    
    func show<Content: View>(@ViewBuilder content: @escaping () -> Content) {
        DispatchQueue.main.async {
            self.presentationID = UUID()
            self.currentPopup = AnyView(content())
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                self.isPresented = true
            }
        }
    }
    
    func dismiss() {
        DispatchQueue.main.async {
            let dismissedID = self.presentationID
            withAnimation(.easeInOut(duration: 0.2)) {
                self.isPresented = false
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                guard self.presentationID == dismissedID else { return }
                self.currentPopup = nil
            }
        }
    }
}

// MARK: - AGE GATE

extension PopupManager {

    /// Google Play Families policy: before the first rewarded ad the neutral age popup asks for
    /// the birth year once. When the year is already known `showAd` runs right away; otherwise
    /// it runs after the popup's Continue. Closing the popup skips the ad.
    func runAfterAgeGate(
        using ageGateService: AgeGateServiceProtocol = DC.shared.resolve(type: .singleInstance, for: AgeGateServiceProtocol.self),
        showAd: @escaping () -> Void
    ) {
        guard ageGateService.needsAgeGate else {
            showAd()
            return
        }
        show {
            AgeGatePopUp(
                onConfirm: { year in
                    ageGateService.saveBirthYear(year)
                    self.dismiss()
                    showAd()
                },
                onClose: { self.dismiss() }
            )
        }
    }
}

// MARK: - POPUP MODIFIER

struct GlobalPopupModifier: ViewModifier {
    @ObservedObject private var manager = PopupManager.shared
    
    func body(content: Content) -> some View {
        ZStack {
            content
                .disabled(manager.isPresented)
                // .disabled does not stop VoiceOver from reading the background;
                // hiding it keeps the cursor inside the popup.
                .accessibilityHidden(manager.isPresented)

            if manager.isPresented, let popup = manager.currentPopup {
                Color.black
                    .opacity(0.6)
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .zIndex(1)
                popup
                    .a11yModal(onEscape: { manager.dismiss() })
                    // .container only: keyboard safe area stays active so popups avoid the keyboard
                    .ignoresSafeArea(.container)
                    .zIndex(2)
                    .transition(.move(edge: .bottom))
            }
        }
    }
}

// MARK: - VIEW EXTENSION

extension View {
    func withGlobalPopup() -> some View {
        self.modifier(GlobalPopupModifier())
    }
}
