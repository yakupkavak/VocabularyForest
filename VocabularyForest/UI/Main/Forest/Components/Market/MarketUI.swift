//
//  MarketUI.swift
//  VocabularyForest
//
//  Created by Yakup Kavak on 9.07.2026.
//

import SwiftUI

// MARK: - CARD STYLE

/// Maps the reward content to a vivid color palette per category
private enum MarketCardStyle {
    case animal
    case plant
    case sculpture
    case chest(gradientHexes: [String]?)
    case exchange
    case fallback
    
    init(reward: LocalRewardModel) {
        switch reward.reward {
        case .standart(let model):
            switch model.category {
            case .animal:
                self = .animal
            case .plant:
                self = .plant
            case .sculpture:
                self = .sculpture
            case .diamond, .gold, .water:
                self = .exchange
            }
        case .chest(let model):
            self = .chest(gradientHexes: model.backgroundGradientColors)
        }
    }
    
    var gradientColors: [Color] {
        switch self {
        case .animal:
            [Color(hex: "#FF9F45"), Color(hex: "#E4572E")]
        case .plant:
            [Color(hex: "#7ED957"), Color(hex: "#1E8449")]
        case .sculpture:
            [Color(hex: "#B983FF"), Color(hex: "#5B2A86")]
        case .chest(let hexes):
            if let hexes, !hexes.isEmpty {
                hexes.map { $0.color }
            } else {
                [Color(hex: "#FFD700"), Color(hex: "#FF8C00")]
            }
        case .exchange:
            [Color(hex: "#4FC3F7"), Color(hex: "#1565C0")]
        case .fallback:
            [Color(hex: "#8A5E35"), Color(hex: "#5C3D20")]
        }
    }
    
    var glowColor: Color {
        gradientColors.first ?? .white
    }
}

// MARK: - MARKET UI

struct MarketUI: View {
    
    // MARK: - PROPERTIES
    
    let screenModel: MarketScreenModel
    @Binding var isVisible: Bool
    let goldBalance: Int
    let diamondBalance: Int
    let errorMessage: String?
    let onPurchase: (MarketItemModel) -> Void
    let onChestInfoRequest: (String) async -> ChestInfoModel?
    /// Pity counter snapshot per chest id; nil hides the guarantee progress bar
    var pityProgress: (String) -> ChestPityProgressModel? = { _ in nil }
    /// Remaining weekly purchases per item; nil means the item is uncapped
    var weeklyRemaining: (MarketItemModel) -> Int? = { _ in nil }
    /// IAP bundles; nil hides the section (e.g. store not configured yet)
    var packages: MarketPackageSectionModel? = nil
    var onPackagePurchase: (MarketPackageModel) -> Void = { _ in }

    @Environment(\.safeAreaInsets) private var globalSafeArea
    @State private var infoChest: LocalChestModel?
    @State private var chestInfo: ChestInfoModel?
    /// Once fetched, reopening the same chest's info shows instantly.
    @State private var chestInfoCache: [String: ChestInfoModel] = [:]
    @State private var isLoadingInfo = false
    /// Currency whose top-up packs are open in the popup; nil hides it
    @State private var packagesCurrency: MarketCurrency?
    
    // MARK: - UI
    
    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            let safeBottomInset = geometry.safeAreaInsets.bottom
            let horizontalPadding = width * 0.05
            let cardWidth = min(width * 0.34, 160)
            
            ZStack {
                backgroundGradient
                    .ignoresSafeArea()
                
                backgroundSparkles(width: width, height: height)
                
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: width * 0.045) {
                        headerBar(width: width)
                            .padding(.horizontal, horizontalPadding)
                        
                        if let errorMessage {
                            errorBanner(message: errorMessage, width: width)
                                .padding(.horizontal, horizontalPadding)
                        }
                        
                        LazyVStack(alignment: .leading, spacing: width * 0.05) {
                            /// Paid bundles lead the market so they are visible without scrolling;
                            /// pure gold/diamond packs get their own "Resources" shelf right below
                            if let packages {
                                let bundles = packages.bundles
                                if !bundles.isEmpty {
                                    packagesSectionView(title: packages.title, items: bundles, cardWidth: cardWidth, width: width, horizontalPadding: horizontalPadding)
                                }
                                let currencyPacks = packages.currencyPacks
                                if !currencyPacks.isEmpty {
                                    packagesSectionView(title: String(localized: "market_packages_sources"), items: currencyPacks, cardWidth: cardWidth, width: width, horizontalPadding: horizontalPadding)
                                }
                            }
                            ForEach(screenModel.sections) { section in
                                sectionView(
                                    section: section,
                                    cardWidth: cardWidth,
                                    width: width,
                                    horizontalPadding: horizontalPadding
                                )
                            }
                        }
                    }
                    .padding(.bottom, safeBottomInset + width * 0.06)
                }
                .padding(.top, globalSafeArea.top > 0 ? globalSafeArea.top : width * 0.04)
                
                if infoChest != nil || isLoadingInfo {
                    chestInfoOverlay(width: width, height: height)
                        .zIndex(2)
                }

                if let packagesCurrency, let packages {
                    packagesOverlay(
                        currency: packagesCurrency,
                        items: packages.packages(for: packagesCurrency),
                        width: width,
                        height: height
                    )
                    .zIndex(2)
                }
            }
        }
        .ignoresSafeArea()
        .trackScreen(.market)
    }
}

// MARK: - UI COMPONENTS

private extension MarketUI {
    
    var backgroundGradient: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.74, green: 0.88, blue: 0.55),
                Color(red: 0.16, green: 0.56, blue: 0.33),
                Color(red: 0.07, green: 0.33, blue: 0.24)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
    
    func backgroundSparkles(width: CGFloat, height: CGFloat) -> some View {
        SparklesView(
            spreadDiameter: width * 0.9,
            primaryColor: Color(hex: "#FFF6C0"),
            secondaryColor: Color(hex: "#B7F5A8")
        )
        .opacity(0.4)
        .offset(y: height * 0.32)
        .allowsHitTesting(false)
    }
    
    func headerBar(width: CGFloat) -> some View {
        VStack(spacing: width * 0.035) {
            HStack {
                Button {
                    isVisible = false
                } label: {
                    Image(systemName: "xmark")
                        .scaledFont(size: width * 0.045, weight: .semibold)
                        .foregroundStyle(Color.black.opacity(0.72))
                        .frame(width: width * 0.11, height: width * 0.11)
                        .background(Color.white.opacity(0.82))
                        .clipShape(Circle())
                }
                .accessibilityLabel(String(localized: "a11y_close"))
                
                Spacer()
                
                HStack(spacing: width * 0.025) {
                    balanceBadge(currency: .gold, amount: goldBalance, width: width)
                    balanceBadge(currency: .diamond, amount: diamondBalance, width: width)
                }
            }
            
            ZStack {
                Image("title_header")
                    .resizable()
                    .scaledToFit()
                    .frame(height: width * 0.14)
                    .a11yDecorative()
                
                Text(screenModel.title)
                    .scaledFont(size: width * 0.065, weight: .heavy, design: .rounded)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 2, x: 0, y: 2)
            }
        }
    }
    
    func balanceBadge(currency: MarketCurrency, amount: Int, width: CGFloat) -> some View {
        Button {
            guard packages != nil else { return }
            withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                packagesCurrency = currency
            }
        } label: {
            HStack(spacing: width * 0.015) {
                Image(currency.iconName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: width * 0.045, height: width * 0.045)
                Text("\(amount)")
                    .scaledFont(size: width * 0.035, weight: .bold, design: .rounded)
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                if packages != nil {
                    Image(systemName: "plus.circle.fill")
                        .scaledFont(size: width * 0.04, weight: .bold)
                        .foregroundStyle(.white, Color.white.opacity(0.25))
                }
            }
            .padding(.vertical, width * 0.018)
            .padding(.horizontal, width * 0.03)
            .background(Color.black.opacity(0.32))
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(Color.white.opacity(0.35), lineWidth: 1)
            )
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: amount)
        }
        .disabled(packages == nil)
        .a11yGroup(String(
            format: NSLocalizedString(
                currency == .gold ? "a11y_balance_gold" : "a11y_balance_diamond",
                comment: ""
            ),
            "\(amount)"
        ))
        .accessibilityHint(packages != nil ? currency.packagesTitle : "")
    }
    
    func errorBanner(message: String, width: CGFloat) -> some View {
        HStack(spacing: width * 0.02) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            Text(message)
                .scaledFont(size: width * 0.034, weight: .semibold, design: .rounded)
                .foregroundStyle(.white)
                .multilineTextAlignment(.leading)
            Spacer()
        }
        .padding(width * 0.03)
        .background(Color.red.opacity(0.55))
        .cornerRadius(14)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
    
    func sectionView(section: MarketSectionModel, cardWidth: CGFloat, width: CGFloat, horizontalPadding: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: width * 0.025) {
            ZStack {
                Image("title_header")
                    .resizable()
                    .scaledToFit()
                    .frame(height: width * 0.1)
                    .a11yDecorative()
                
                Text(section.title)
                    .scaledFont(size: width * 0.042, weight: .bold, design: .rounded)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.45), radius: 1, x: 0, y: 1)
            }
            .padding(.leading, horizontalPadding)
            
            /// Full-width scroll with edge padding so the last card is not clipped by the section inset
            /// Any capped item makes every sibling reserve the tag row so the
            /// cards of one shelf stay the same height (e.g. gold vs diamond)
            let sectionHasWeeklyCap = section.items.contains { $0.weeklyPurchaseLimit != nil }
            /// Same rule for the pity bar: a chest without counters (or one whose
            /// counters have not synced) must not shrink and clip its siblings
            let sectionHasPityBar = section.items.contains { chestPityProgress(item: $0) != nil }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: width * 0.03) {
                    ForEach(section.items) { item in
                        MarketItemCard(
                            item: item,
                            cardWidth: cardWidth,
                            canAfford: canAfford(item: item),
                            onPurchase: onPurchase,
                            onInfoTap: { chest in
                                showChestInfo(chest: chest)
                            },
                            pityProgressModel: chestPityProgress(item: item),
                            weeklyRemaining: weeklyRemaining(item),
                            reservesWeeklySlot: sectionHasWeeklyCap,
                            reservesPitySlot: sectionHasPityBar
                        )
                    }
                }
                .padding(.vertical, 8)
                .padding(.horizontal, horizontalPadding)
            }
        }
    }
    
    func packagesSectionView(title: String, items: [MarketPackageModel], cardWidth: CGFloat, width: CGFloat, horizontalPadding: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: width * 0.025) {
            ZStack {
                Image("title_header")
                    .resizable()
                    .scaledToFit()
                    .frame(height: width * 0.1)
                    .a11yDecorative()

                Text(title)
                    .scaledFont(size: width * 0.042, weight: .bold, design: .rounded)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.45), radius: 1, x: 0, y: 1)
            }
            .padding(.leading, horizontalPadding)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: width * 0.03) {
                    ForEach(items) { package in
                        MarketPackageCard(
                            package: package,
                            cardWidth: cardWidth,
                            onPurchase: onPackagePurchase
                        )
                    }
                }
                .padding(.vertical, 8)
                .padding(.horizontal, horizontalPadding)
            }
        }
    }

    func chestPityProgress(item: MarketItemModel) -> ChestPityProgressModel? {
        guard case .chest(let chest) = item.reward.reward else { return nil }
        return pityProgress(chest.id)
    }

    func canAfford(item: MarketItemModel) -> Bool {
        switch item.price.currency {
        case .gold:
            goldBalance >= item.price.amount
        case .diamond:
            diamondBalance >= item.price.amount
        }
    }
    
    func showChestInfo(chest: LocalChestModel) {
        infoChest = chest
        if let cached = chestInfoCache[chest.id] {
            chestInfo = cached
            isLoadingInfo = false
            return
        }
        isLoadingInfo = true
        chestInfo = nil
        Task {
            let info = await onChestInfoRequest(chest.id)
            await MainActor.run {
                isLoadingInfo = false
                if let info {
                    chestInfo = info
                    chestInfoCache[chest.id] = info
                } else {
                    infoChest = nil
                }
            }
        }
    }

    func dismissChestInfo() {
        withAnimation(.easeOut(duration: 0.2)) {
            infoChest = nil
            chestInfo = nil
            isLoadingInfo = false
        }
    }
}

// MARK: - CURRENCY TITLES

private extension MarketCurrency {
    var packagesTitle: String {
        switch self {
        case .gold:
            String(localized: "market_packages_gold")
        case .diamond:
            String(localized: "market_packages_diamond")
        }
    }
}

// MARK: - CHEST INFO OVERLAY

private extension MarketUI {
    
    func chestInfoOverlay(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            Color.black.opacity(0.65)
                .ignoresSafeArea()
                .onTapGesture {
                    dismissChestInfo()
                }
            
            if let chest = infoChest {
                ChestDropInfoCard(
                    chest: chest,
                    info: chestInfo,
                    maxWidth: min(width * 0.85, 420),
                    maxHeight: height * 0.7,
                    onClose: { dismissChestInfo() }
                )
                .transition(.scale(scale: 0.85).combined(with: .opacity))
            } else {
                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.4)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: chestInfo)
    }

    /// Top-up packs popup opened from the "+" on a balance badge
    func packagesOverlay(currency: MarketCurrency, items: [MarketPackageModel], width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            Color.black.opacity(0.65)
                .ignoresSafeArea()
                .onTapGesture {
                    dismissPackages()
                }

            VStack(spacing: 0) {
                ZStack {
                    Image("title_header")
                        .resizable()
                        .scaledToFit()
                        .frame(height: width * 0.12)
                        .a11yDecorative()

                    Text(currency.packagesTitle)
                        .scaledFont(size: width * 0.048, weight: .heavy, design: .rounded)
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.5), radius: 2, x: 0, y: 2)
                }
                .padding(.top, 18)

                /// Stacked rows so the popup reads top-to-bottom. The list is sized
                /// to its content and capped so the whole popup stays within 70% of
                /// the screen; beyond that it scrolls inside the popup.
                let rowSpacing = width * 0.03
                let listPadding: CGFloat = 14
                let contentHeight = CGFloat(items.count) * MarketPackageRowCard.rowHeight
                    + CGFloat(max(items.count - 1, 0)) * rowSpacing
                    + listPadding * 2
                let headerHeight = width * 0.12 + 18
                let listHeight = min(contentHeight, height * 0.7 - headerHeight)
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: rowSpacing) {
                        ForEach(items) { package in
                            MarketPackageRowCard(
                                package: package,
                                onPurchase: { package in
                                    dismissPackages()
                                    onPackagePurchase(package)
                                }
                            )
                        }
                    }
                    .padding(.vertical, listPadding)
                    .padding(.horizontal, 16)
                }
                .frame(height: listHeight)
            }
            .frame(maxWidth: min(width * 0.9, 460))
            .background(Color(red: 0.13, green: 0.3, blue: 0.2))
            .cornerRadius(22)
            .overlay(
                RoundedRectangle(cornerRadius: 22)
                    .stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.6), Color.white.opacity(0.15)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2
                    )
            )
            .shadow(color: .black.opacity(0.5), radius: 18, x: 0, y: 10)
            .overlay(alignment: .topTrailing) {
                Button {
                    dismissPackages()
                } label: {
                    Image("close_button")
                        .resizable()
                        .frame(width: 36, height: 36)
                        .offset(x: 12, y: -12)
                }
                .accessibilityLabel(String(localized: "a11y_close"))
            }
            .transition(.scale(scale: 0.85).combined(with: .opacity))
        }
    }

    func dismissPackages() {
        withAnimation(.easeOut(duration: 0.2)) {
            packagesCurrency = nil
        }
    }
}

// MARK: - CHEST DROP INFO CARD

private struct ChestDropInfoCard: View {
    
    let chest: LocalChestModel
    let info: ChestInfoModel?
    let maxWidth: CGFloat
    let maxHeight: CGFloat
    let onClose: () -> Void

    private var guaranteedDrops: [ChestDropInfoModel] {
        info?.drops.filter { $0.chancePercent == nil } ?? []
    }

    private var randomDrops: [ChestDropInfoModel] {
        info?.drops.filter { $0.chancePercent != nil } ?? []
    }
    
    private var headerGradientColors: [Color] {
        if let hexes = chest.backgroundGradientColors, !hexes.isEmpty {
            return hexes.map { $0.color }
        }
        return [Color(hex: "#FFD700"), Color(hex: "#FF8C00")]
    }
    
    var body: some View {
        VStack(spacing: 0) {
            headerSection
            
            if let info, !info.drops.isEmpty {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(info.pityGuarantees, id: \.tier) { guarantee in
                            pitySection(guarantee: guarantee)
                        }
                        if !guaranteedDrops.isEmpty {
                            dropSection(
                                title: String(localized: "Garantili Ödüller"),
                                icon: "checkmark.seal.fill",
                                iconColor: Color(hex: "#7ED957"),
                                drops: guaranteedDrops
                            )
                        }
                        if !randomDrops.isEmpty {
                            dropSection(
                                title: String(localized: "Şans Ödülleri"),
                                icon: "dice.fill",
                                iconColor: Color(hex: "#4FC3F7"),
                                drops: randomDrops
                            )
                        }
                    }
                    .padding(16)
                }
            } else {
                ProgressView()
                    .tint(.white)
                    .padding(.vertical, 40)
            }
        }
        .frame(maxWidth: maxWidth)
        .frame(maxHeight: maxHeight)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(red: 0.13, green: 0.3, blue: 0.2))
        .cornerRadius(22)
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.6), Color.white.opacity(0.15)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 2
                )
        )
        .shadow(color: .black.opacity(0.5), radius: 18, x: 0, y: 10)
        .overlay(alignment: .topTrailing) {
            Button {
                onClose()
            } label: {
                Image("close_button")
                    .resizable()
                    .frame(width: 36, height: 36)
                    .offset(x: 12, y: -12)
            }
            .accessibilityLabel(String(localized: "a11y_close"))
        }
    }
    
    private var headerSection: some View {
        HStack(spacing: 12) {
            RewardImageView(asset: chest.closeLocalImagePath)
                .scaledToFit()
                .frame(width: 54, height: 54)
                .shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 2)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(chest.displayName.localized)
                    .scaledFont(size: 19, weight: .heavy, design: .rounded)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.4), radius: 1, x: 0, y: 1)
                
                Text(String(localized: "Sandık içeriği ve çıkma oranları"))
                    .scaledFont(size: 12, weight: .medium, design: .rounded)
                    .foregroundStyle(.white.opacity(0.85))
            }
            
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: headerGradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }
    
    /// Pity promise shown before the drop tables: which rewards become a
    /// certainty and after how many opens.
    private func pitySection(guarantee: ChestPityInfoModel) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                TierBadgeView(tier: guarantee.tier, fontSize: 12)
                Text(String(
                    format: NSLocalizedString("chest_pity_guarantee_title", comment: ""),
                    guarantee.threshold
                ))
                .scaledFont(size: 14, weight: .bold, design: .rounded)
                .foregroundStyle(.white)
                .multilineTextAlignment(.leading)
            }
            .a11yGroup()

            VStack(spacing: 6) {
                ForEach(Array(guarantee.rewards.enumerated()), id: \.offset) { _, reward in
                    pityRewardRow(reward: reward, tier: guarantee.tier)
                }
            }
        }
        .padding(10)
        .background(guarantee.tier.badgeColor.opacity(0.22))
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(guarantee.tier.badgeColor.opacity(0.6), lineWidth: 1)
        )
    }

    private func pityRewardRow(reward: LocalRewardModel, tier: RewardTier) -> some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.white.opacity(0.14))
                    .frame(width: 44, height: 44)

                RewardImageView(asset: reward.reward.posterImage)
                    .scaledToFit()
                    .frame(width: 34, height: 34)
                    .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)
            }

            Text(reward.reward.displayName.localized)
                .scaledFont(size: 14, weight: .bold, design: .rounded)
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Spacer(minLength: 4)

            TierBadgeView(tier: reward.reward.tier ?? tier, fontSize: 11)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(Color.white.opacity(0.08))
        .cornerRadius(12)
        .a11yGroup()
    }

    private func dropSection(title: String, icon: String, iconColor: Color, drops: [ChestDropInfoModel]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .scaledFont(size: 14, weight: .bold)
                    .foregroundStyle(iconColor)
                Text(title)
                    .scaledFont(size: 15, weight: .bold, design: .rounded)
                    .foregroundStyle(.white)
            }
            .a11yGroup()
            
            VStack(spacing: 6) {
                ForEach(drops) { drop in
                    dropRow(drop: drop)
                }
            }
        }
    }
    
    private func dropRow(drop: ChestDropInfoModel) -> some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.white.opacity(0.14))
                    .frame(width: 44, height: 44)
                
                RewardImageView(asset: drop.reward.reward.posterImage)
                    .scaledToFit()
                    .frame(width: 34, height: 34)
                    .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)
            }
            
            VStack(alignment: .leading, spacing: 2) {
                Text(drop.reward.reward.displayName.localized)
                    .scaledFont(size: 14, weight: .bold, design: .rounded)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                
                Text(drop.amountText)
                    .scaledFont(size: 12, weight: .semibold, design: .rounded)
                    .foregroundStyle(.white.opacity(0.75))
            }
            
            Spacer(minLength: 4)

            if let tier = drop.reward.reward.tier {
                TierBadgeView(tier: tier, fontSize: 11)
            }

            chanceBadge(percent: drop.chancePercent)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(Color.white.opacity(0.08))
        .cornerRadius(12)
        .a11yGroup()
    }
    
    @ViewBuilder
    private func chanceBadge(percent: Int?) -> some View {
        if let percent {
            Text("%\(percent)")
                .scaledFont(size: 13, weight: .black, design: .rounded)
                .foregroundStyle(.white)
                .padding(.vertical, 4)
                .padding(.horizontal, 10)
                .background(
                    Capsule()
                        .fill(chanceColor(percent: percent))
                )
        }
    }
    
    private func chanceColor(percent: Int) -> Color {
        switch percent {
        case ..<10:
            Color(hex: "#8E44AD")
        case 10..<25:
            Color(hex: "#C0392B")
        case 25..<50:
            Color(hex: "#D68910")
        default:
            Color(hex: "#2E86C1")
        }
    }
}

// MARK: - MARKET ITEM CARD

struct MarketItemCard: View {
    
    let item: MarketItemModel
    let cardWidth: CGFloat
    let canAfford: Bool
    let onPurchase: (MarketItemModel) -> Void
    var onInfoTap: ((LocalChestModel) -> Void)? = nil
    var pityProgressModel: ChestPityProgressModel? = nil
    var weeklyRemaining: Int? = nil
    /// Keeps uncapped cards the same height as capped siblings in one shelf
    var reservesWeeklySlot: Bool = false
    /// Same for the pity bar: the lazy shelf measures its height from the
    /// first visible card, so a barless card would clip every card with one
    var reservesPitySlot: Bool = false

    private var style: MarketCardStyle {
        MarketCardStyle(reward: item.reward)
    }

    private var chestModel: LocalChestModel? {
        if case .chest(let model) = item.reward.reward {
            return model
        }
        return nil
    }

    private var isWeeklyExhausted: Bool {
        weeklyRemaining == 0
    }

    private var isPurchasable: Bool {
        canAfford && !isWeeklyExhausted
    }

    var body: some View {
        Button {
            onPurchase(item)
        } label: {
            VStack(spacing: cardWidth * 0.06) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: cardWidth * 0.11)
                        .fill(
                            RadialGradient(
                                colors: [Color.white.opacity(0.45), Color.white.opacity(0.1)],
                                center: .center,
                                startRadius: 4,
                                endRadius: cardWidth * 0.6
                            )
                        )
                        .frame(height: cardWidth * 0.72)
                    
                    RewardImageView(asset: item.reward.reward.posterImage)
                        .scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: cardWidth * 0.62)
                        .padding(cardWidth * 0.06)
                        .shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 2)
                    
                    if item.reward.rewardCount > 1 {
                        Text("x\(item.reward.rewardCount)")
                            .scaledFont(size: cardWidth * 0.09, weight: .black, design: .rounded)
                            .foregroundStyle(.white)
                            .padding(.vertical, 2)
                            .padding(.horizontal, 6)
                            .background(Color.black.opacity(0.5))
                            .clipShape(Capsule())
                            .padding(6)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if let tier = item.reward.reward.tier {
                        TierBadgeView(tier: tier, fontSize: cardWidth * 0.09)
                            .padding(6)
                    }
                }
                
                Text(item.reward.reward.displayName.localized)
                    .scaledFont(size: cardWidth * 0.1, weight: .bold, design: .rounded)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.4), radius: 1, x: 0, y: 1)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.5)
                    .frame(height: cardWidth * 0.2)
                
                if let pityProgressModel {
                    VStack(spacing: cardWidth * 0.06) {
                        priceTag
                        pityBar(progress: pityProgressModel)
                    }
                } else if reservesPitySlot {
                    /// Same footprint as a barred sibling, with the price
                    /// centred in it instead of leaving a gap underneath
                    ZStack {
                        VStack(spacing: cardWidth * 0.06) {
                            priceTag
                            pityBar(progress: .placeholder)
                        }
                        .hidden()
                        priceTag
                    }
                } else {
                    priceTag
                }

                if let weeklyRemaining, let limit = item.weeklyPurchaseLimit {
                    weeklyLimitTag(remaining: weeklyRemaining, limit: limit)
                } else if reservesWeeklySlot {
                    weeklyLimitTag(remaining: 0, limit: 0)
                        .hidden()
                }
            }
            .padding(cardWidth * 0.08)
            .frame(width: cardWidth)
            /// Optional rows differ per item — a chest whose pity counters have
            /// not synced yet draws no bar — so cards in one shelf would end up
            /// different heights and the row would centre them against each
            /// other. Matching the tallest sibling keeps them aligned.
            .frame(maxHeight: .infinity, alignment: .top)
            .background(
                LinearGradient(
                    colors: style.gradientColors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .cornerRadius(cardWidth * 0.12)
            .overlay(
                RoundedRectangle(cornerRadius: cardWidth * 0.12)
                    .stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.85), Color.white.opacity(0.3)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2
                    )
            )
            .shadow(color: style.glowColor.opacity(0.55), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(ScaleButtonStyle())
        .disabled(!isPurchasable)
        .a11yTapButton(
            String(
                format: NSLocalizedString("a11y_market_item", comment: ""),
                item.reward.reward.displayName.localized,
                priceA11yText
            ),
            value: purchaseBlockedA11yText,
            hint: String(localized: "a11y_buy_hint"),
            inputLabels: [item.reward.reward.displayName.localized]
        )
        .overlay(alignment: .topLeading) {
            if let chestModel, let onInfoTap {
                Button {
                    onInfoTap(chestModel)
                } label: {
                    Image(systemName: "info.circle.fill")
                        .scaledFont(size: cardWidth * 0.15, weight: .semibold)
                        .foregroundStyle(.white, Color.black.opacity(0.45))
                        .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)
                        .padding(cardWidth * 0.05)
                }
                /// Keep the info button tappable even when the purchase button is disabled
                .disabled(false)
                .accessibilityLabel(String(localized: "a11y_chest_info"))
            }
        }
    }
    
    private var purchaseBlockedA11yText: String? {
        if !canAfford {
            return String(localized: "a11y_insufficient_balance")
        }
        if isWeeklyExhausted {
            return String(localized: "a11y_weekly_limit_reached")
        }
        return nil
    }

    /// Progress toward the next guaranteed S/S+ drop of this chest's counter
    /// group; the bar switches to the S+ palette when that milestone is closer.
    private func pityBar(progress: ChestPityProgressModel) -> some View {
        let isSPlus = progress.isNextGuaranteeSPlus
        let tier: RewardTier = isSPlus ? .sPlus : .s
        let cycleCount = isSPlus ? progress.sPlusCycleCount : progress.sCycleCount
        let threshold = isSPlus ? progress.sPlusThreshold : progress.sThreshold
        let fraction = threshold > 0 ? CGFloat(cycleCount) / CGFloat(threshold) : 0

        return VStack(spacing: cardWidth * 0.02) {
            HStack(spacing: cardWidth * 0.02) {
                TierBadgeView(tier: tier, fontSize: cardWidth * 0.06)
                Text("\(cycleCount)/\(threshold)")
                    .scaledFont(size: cardWidth * 0.07, weight: .bold, design: .rounded)
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
            }
            GeometryReader { barGeometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.black.opacity(0.35))
                    Capsule()
                        .fill(tier.celebrationColor)
                        .frame(width: max(barGeometry.size.width * fraction, fraction > 0 ? cardWidth * 0.03 : 0))
                }
            }
            .frame(height: cardWidth * 0.035)
        }
        .a11yGroup(String(
            format: NSLocalizedString("a11y_pity_progress", comment: ""),
            tier.rawValue,
            "\(cycleCount)",
            "\(threshold)"
        ))
    }

    private func weeklyLimitTag(remaining: Int, limit: Int) -> some View {
        HStack(spacing: cardWidth * 0.02) {
            Image(systemName: "clock.arrow.circlepath")
                .scaledFont(size: cardWidth * 0.06, weight: .semibold)
            Text("\(remaining)/\(limit)")
                .scaledFont(size: cardWidth * 0.07, weight: .bold, design: .rounded)
                .contentTransition(.numericText())
        }
        .foregroundStyle(.white)
        .padding(.vertical, cardWidth * 0.02)
        .padding(.horizontal, cardWidth * 0.05)
        .background(Color.black.opacity(0.35))
        .clipShape(Capsule())
        .a11yGroup(String(
            format: NSLocalizedString("a11y_weekly_limit_remaining", comment: ""),
            "\(remaining)",
            "\(limit)"
        ))
    }

    /// Spoken price ("1500 gold") — the currency is otherwise icon-only.
    private var priceA11yText: String {
        String(
            format: NSLocalizedString(
                item.price.currency == .gold ? "a11y_price_gold" : "a11y_price_diamond",
                comment: ""
            ),
            "\(item.price.amount)"
        )
    }

    private var priceTag: some View {
        HStack(spacing: cardWidth * 0.04) {
            Image(item.price.currency.iconName)
                .resizable()
                .scaledToFit()
                .frame(width: cardWidth * 0.12, height: cardWidth * 0.12)
            Text("\(item.price.amount)")
                .scaledFont(size: cardWidth * 0.11, weight: .black, design: .rounded)
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .padding(.vertical, cardWidth * 0.04)
        .frame(maxWidth: .infinity)
        .background(canAfford ? Color.black.opacity(0.35) : Color.red.opacity(0.65))
        .clipShape(Capsule())
        .overlay(
            Capsule()
                .stroke(Color.white.opacity(0.35), lineWidth: 1)
        )
        /// The card keeps its full colors when unavailable; only the price
        /// fades, so the blocked state stays readable without dulling the art.
        .opacity(isPurchasable ? 1.0 : 0.85)
        .saturation(isPurchasable ? 1.0 : 0.35)
    }
}

// MARK: - MARKET PACKAGE CARD

/// IAP bundle card; the price comes localized from StoreKit and the purchase
/// runs through the App Store sheet, so there is no affordability state.
struct MarketPackageCard: View {

    let package: MarketPackageModel
    let cardWidth: CGFloat
    let onPurchase: (MarketPackageModel) -> Void

    private var primaryContent: LocalRewardModel? {
        package.contents.first
    }

    var body: some View {
        Button {
            onPurchase(package)
        } label: {
            VStack(spacing: cardWidth * 0.06) {
                ZStack {
                    RoundedRectangle(cornerRadius: cardWidth * 0.11)
                        .fill(
                            RadialGradient(
                                colors: [Color.white.opacity(0.45), Color.white.opacity(0.1)],
                                center: .center,
                                startRadius: 4,
                                endRadius: cardWidth * 0.6
                            )
                        )
                        .frame(height: cardWidth * 0.72)

                    if let primaryContent {
                        RewardImageView(asset: primaryContent.reward.posterImage)
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: cardWidth * 0.62)
                            .padding(cardWidth * 0.06)
                            .shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 2)
                    }
                }

                Text(package.displayName)
                    .scaledFont(size: cardWidth * 0.1, weight: .bold, design: .rounded)
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.4), radius: 1, x: 0, y: 1)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.5)
                    .frame(height: cardWidth * 0.26)

                contentsSummary

                priceTag
            }
            .padding(cardWidth * 0.08)
            .frame(width: cardWidth)
            .background(
                LinearGradient(
                    colors: [.tierS, .premiumAmber],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .cornerRadius(cardWidth * 0.12)
            .overlay(
                RoundedRectangle(cornerRadius: cardWidth * 0.12)
                    .stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.85), Color.white.opacity(0.3)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2
                    )
            )
            .shadow(color: Color.tierS.opacity(0.55), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(ScaleButtonStyle())
        .a11yTapButton(
            String(
                format: NSLocalizedString("a11y_package_item", comment: ""),
                package.displayName,
                package.displayPrice
            ),
            hint: String(localized: "a11y_buy_hint"),
            inputLabels: [package.displayName]
        )
    }

    /// Compact "icon xN" rows so the whole bundle is readable at a glance.
    /// Always reserves three rows so a one-item pack sits level with a three-item bundle.
    private var contentsSummary: some View {
        let rowHeight = cardWidth * 0.11
        let rowSpacing = cardWidth * 0.02
        let maxRows = 3
        return VStack(alignment: .leading, spacing: rowSpacing) {
            ForEach(Array(package.contents.prefix(maxRows).enumerated()), id: \.offset) { _, content in
                HStack(spacing: cardWidth * 0.03) {
                    RewardImageView(asset: content.reward.posterImage)
                        .scaledToFit()
                        .frame(width: rowHeight, height: rowHeight)
                    Text("x\(content.rewardCount)")
                        .scaledFont(size: cardWidth * 0.08, weight: .bold, design: .rounded)
                        .foregroundStyle(.white)
                }
                .frame(height: rowHeight)
            }
        }
        .frame(
            maxWidth: .infinity,
            minHeight: rowHeight * CGFloat(maxRows) + rowSpacing * CGFloat(maxRows - 1),
            alignment: .topLeading
        )
    }

    private var priceTag: some View {
        Text(package.displayPrice)
            .scaledFont(size: cardWidth * 0.11, weight: .black, design: .rounded)
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.vertical, cardWidth * 0.04)
            .frame(maxWidth: .infinity)
            .background(Color.black.opacity(0.35))
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(Color.white.opacity(0.35), lineWidth: 1)
            )
    }
}

// MARK: - MARKET PACKAGE ROW CARD

/// Wide horizontal variant of the package card used in the stacked top-up
/// popup: image on the left, name and contents in the middle, price on the right.
struct MarketPackageRowCard: View {

    let package: MarketPackageModel
    let onPurchase: (MarketPackageModel) -> Void

    static let rowHeight: CGFloat = 92
    private var rowHeight: CGFloat { Self.rowHeight }
    private let cornerRadius: CGFloat = 16

    private var primaryContent: LocalRewardModel? {
        package.contents.first
    }

    var body: some View {
        Button {
            onPurchase(package)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(
                            RadialGradient(
                                colors: [Color.white.opacity(0.45), Color.white.opacity(0.1)],
                                center: .center,
                                startRadius: 4,
                                endRadius: 40
                            )
                        )

                    if let primaryContent {
                        RewardImageView(asset: primaryContent.reward.posterImage)
                            .scaledToFit()
                            .padding(6)
                            .shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 2)
                    }
                }
                .frame(width: rowHeight - 24, height: rowHeight - 24)

                VStack(alignment: .leading, spacing: 6) {
                    Text(package.displayName)
                        .scaledFont(size: 15, weight: .bold, design: .rounded)
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.4), radius: 1, x: 0, y: 1)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)

                    HStack(spacing: 10) {
                        ForEach(Array(package.contents.prefix(3).enumerated()), id: \.offset) { _, content in
                            HStack(spacing: 4) {
                                RewardImageView(asset: content.reward.posterImage)
                                    .scaledToFit()
                                    .frame(width: 16, height: 16)
                                Text("x\(content.rewardCount)")
                                    .scaledFont(size: 13, weight: .bold, design: .rounded)
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(package.displayPrice)
                    .scaledFont(size: 15, weight: .black, design: .rounded)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 14)
                    .background(Color.black.opacity(0.35))
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(Color.white.opacity(0.35), lineWidth: 1)
                    )
                    .frame(minWidth: 80)
            }
            .padding(12)
            .frame(maxWidth: .infinity)
            .frame(height: rowHeight)
            .background(
                LinearGradient(
                    colors: [.tierS, .premiumAmber],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .cornerRadius(cornerRadius)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(0.85), Color.white.opacity(0.3)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2
                    )
            )
            .shadow(color: Color.tierS.opacity(0.55), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(ScaleButtonStyle())
        .a11yTapButton(
            String(
                format: NSLocalizedString("a11y_package_item", comment: ""),
                package.displayName,
                package.displayPrice
            ),
            hint: String(localized: "a11y_buy_hint"),
            inputLabels: [package.displayName]
        )
    }
}

// MARK: - PREVIEW

#Preview {
    let goldReward = LocalRewardModel(
        rewardCount: 10,
        reward: .standart(
            model: LocalQuestRewardModel(
                id: "preview-diamond",
                category: .diamond,
                displayName: .mock(en: "Diamond"),
                assetName: "diamond_icon",
                imageSource: .local,
                posterImage: RewardAssetReference(key: "diamond_icon", source: .appAssets),
                remotePath: nil,
                remoteAssetVersion: nil,
                textColorHex: nil,
                textStrokeColorHex: nil,
                gradientHexes: nil
            )
        )
    )
    let animalReward = LocalRewardModel(
        rewardCount: 1,
        reward: .standart(
            model: LocalQuestRewardModel(
                id: "preview-animal",
                category: .animal,
                displayName: .mock(en: "Cat"),
                assetName: "Cat",
                imageSource: .local,
                posterImage: RewardAssetReference(key: "Cat", source: .appAssets),
                remotePath: nil,
                remoteAssetVersion: nil,
                textColorHex: nil,
                textStrokeColorHex: nil,
                gradientHexes: nil
            )
        )
    )
    let screenModel = MarketScreenModel(
        title: "Market",
        sections: [
            MarketSectionModel(
                id: "preview-exchange",
                title: "Takas",
                items: [
                    MarketItemModel(
                        id: "preview-item",
                        price: MarketPriceModel(currency: .gold, amount: 1000),
                        reward: goldReward
                    )
                ]
            ),
            MarketSectionModel(
                id: "preview-animals",
                title: "Hayvanlar",
                items: [
                    MarketItemModel(
                        id: "preview-animal-item",
                        price: MarketPriceModel(currency: .diamond, amount: 100),
                        reward: animalReward
                    )
                ]
            )
        ]
    )
    MarketUI(
        screenModel: screenModel,
        isVisible: .constant(true),
        goldBalance: 1500,
        diamondBalance: 42,
        errorMessage: nil,
        onPurchase: { _ in },
        onChestInfoRequest: { _ in nil }
    )
}
