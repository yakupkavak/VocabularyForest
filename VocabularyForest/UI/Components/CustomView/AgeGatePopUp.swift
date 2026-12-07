//
//  AgeGatePopUp.swift
//  VocabularyForest
//
//  Created by Yakup Kavak on 07.12.2026.
//

import SwiftUI

// MARK: - CONSTANTS

private extension AgeGatePopUp {
    enum Constants {
        static let iconSize: CGFloat = 36
        static let cornerRadius: CGFloat = 16
        static let borderWidth: CGFloat = 4
        static let contentPadding: CGFloat = 24
        static let contentSpacing: CGFloat = 16
        static let fieldHeight: CGFloat = 52
        static let fieldCornerRadius: CGFloat = 12
        static let fieldBorderWidth: CGFloat = 2
        static let listHeight: CGFloat = 216
        static let rowMinHeight: CGFloat = 48
        static let buttonHeight: CGFloat = 52
        static let widthRatio: CGFloat = 0.85
        static let disabledButton = Color(red: 0xD3 / 255, green: 0xCB / 255, blue: 0xB8 / 255)
        static let disabledButtonText = Color(red: 0x5E / 255, green: 0x56 / 255, blue: 0x48 / 255)
        static let placeholderText = Color(red: 0x6B / 255, green: 0x6B / 255, blue: 0x6B / 255)
    }
}

/// The neutral age screen Google Play's Families policy asks for. It opens once, right before
/// the first rewarded ad. No year is preselected and the copy never says what an answer changes,
/// so it does not nudge anyone toward an older age. Closing it skips the ad.
struct AgeGatePopUp: View {

    // MARK: - PROPERTIES

    var onConfirm: (Int) -> Void
    var onClose: () -> Void

    @State private var selectedYear: Int?
    @State private var isListOpen = false
    @State private var animalHead = getRandomAnimalModel().head

    private let years: [Int] = {
        let currentYear = Calendar.current.component(.year, from: Date())
        return Array((AgeGateService.Constants.oldestBirthYear...currentYear).reversed())
    }()

    // MARK: - UI

    var body: some View {
        VStack(alignment: .leading, spacing: Constants.contentSpacing) {
            Text("age_gate_title")
                .scaledFont(size: 20, weight: .heavy)
                .foregroundStyle(.logoGreen)
                .a11yHeader()
            Text("age_gate_description")
                .scaledFont(size: 14)
                .foregroundStyle(.secondaryText)
            yearField
            if isListOpen {
                yearList
            }
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "lock")
                    .scaledFont(size: 12)
                    .a11yDecorative()
                Text("age_gate_privacy_note")
                    .scaledFont(size: 12)
            }
            .foregroundStyle(.secondaryText)
            continueButton
        }
        .padding(Constants.contentPadding)
        .background(Color.backgroundSystem)
        .cornerRadius(Constants.cornerRadius)
        .overlay(
            RoundedRectangle(cornerRadius: Constants.cornerRadius)
                .strokeBorder(Color("brown300"), lineWidth: Constants.borderWidth)
        )
        .overlay(alignment: .topTrailing) {
            Button {
                onClose()
            } label: {
                Image("close_button")
                    .resizable()
                    .frame(maxWidth: Constants.iconSize, maxHeight: Constants.iconSize)
                    .offset(x: 12, y: -12)
                    .accessibilityLabel(String(localized: "a11y_close"))
            }
        }
        .overlay(alignment: .topLeading) {
            Image(animalHead)
                .resizable()
                .frame(maxWidth: Constants.iconSize, maxHeight: Constants.iconSize)
                .offset(x: 12, y: -12)
                .a11yDecorative()
        }
        .frame(maxWidth: UIScreen.main.bounds.width * Constants.widthRatio)
        .zIndex(4.0)
    }
}

// MARK: - UI COMPONENTS

private extension AgeGatePopUp {

    var yearField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("age_gate_year_label")
                .scaledFont(size: 13, weight: .bold)
                .foregroundStyle(.textfieldHeader)
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { isListOpen.toggle() }
            } label: {
                HStack {
                    if let selectedYear {
                        Text(verbatim: String(selectedYear))
                            .scaledFont(size: 17, weight: .bold)
                            .foregroundStyle(.primary)
                    } else {
                        Text("age_gate_year_placeholder")
                            .scaledFont(size: 17)
                            .foregroundStyle(Constants.placeholderText)
                    }
                    Spacer()
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(isListOpen ? 180 : 0))
                        .foregroundStyle(.textfieldHeader)
                        .a11yDecorative()
                }
                .padding(.horizontal, 14)
                .frame(minHeight: Constants.fieldHeight)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: Constants.fieldCornerRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: Constants.fieldCornerRadius)
                        .strokeBorder(Color("brown300"), lineWidth: Constants.fieldBorderWidth)
                )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("age_gate_year_label"))
            .accessibilityValue(selectedYear.map { Text(verbatim: String($0)) } ?? Text("age_gate_year_placeholder"))
        }
    }

    var yearList: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 2) {
                ForEach(years, id: \.self) { year in
                    let isSelected = year == selectedYear
                    Button {
                        selectedYear = year
                        withAnimation(.easeInOut(duration: 0.2)) { isListOpen = false }
                    } label: {
                        Text(verbatim: String(year))
                            .scaledFont(size: 17, weight: .semibold)
                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                            .frame(maxWidth: .infinity, minHeight: Constants.rowMinHeight)
                            .background(isSelected ? Color.logoGreen : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(4)
        }
        .frame(height: Constants.listHeight)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: Constants.fieldCornerRadius))
        .overlay(
            RoundedRectangle(cornerRadius: Constants.fieldCornerRadius)
                .strokeBorder(Color("brown300"), lineWidth: Constants.fieldBorderWidth)
        )
    }

    var continueButton: some View {
        Button {
            guard let selectedYear else { return }
            onConfirm(selectedYear)
        } label: {
            Text("age_gate_continue")
                .scaledFont(size: 16, weight: .bold)
                .foregroundStyle(selectedYear == nil ? Constants.disabledButtonText : .white)
                .frame(maxWidth: .infinity, minHeight: Constants.buttonHeight)
                .background(
                    RoundedRectangle(cornerRadius: Constants.cornerRadius)
                        .fill(selectedYear == nil ? Constants.disabledButton : Color.logoGreen)
                )
        }
        .buttonStyle(.plain)
        .disabled(selectedYear == nil)
    }
}

// MARK: - PREVIEW

#Preview {
    AgeGatePopUp(onConfirm: { _ in }, onClose: { })
}
