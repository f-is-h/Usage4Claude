//
//  CodexColumnView.swift
//  Usage4Claude
//
//  Created by f-is-h on 2026-04-27.
//  Copyright © 2025 f-is-h. All rights reserved.
//

import SwiftUI

/// Codex 用量列视图（双 Provider 模式右列）
struct CodexColumnView: View {
    let codexUsageData: CodexUsageData
    @Binding var showRemainingMode: Bool
    let refreshState: RefreshState
    @Binding var animationType: UsageDetailView.LoadingAnimationType
    @Binding var rotationAngle: Double
    var onRefresh: (() -> Void)?
    var onAnimationHint: ((String) -> Void)?
    var onToggleRemainingMode: (() -> Void)?
    /// 圆环图还是节奏图。由主界面传入而不是自己读设置：
    /// 主界面的三点菜单可以切换视图，两列要跟着同一份状态一起重绘
    var graphDisplayType: GraphDisplayType = UserSettings.shared.graphDisplayType

    private var activeCodexTypes: [LimitType] {
        UserSettings.shared.getActiveDisplayTypes(usageData: nil, codexUsageData: codexUsageData)
            .filter { $0.provider == .codex }
    }

    private var primaryRingType: LimitType? {
        if activeCodexTypes.contains(.codexPrimary) {
            return .codexPrimary
        }
        if activeCodexTypes.contains(.codexSecondary) {
            return .codexSecondary
        }
        return nil
    }

    private var primaryRingData: CodexUsageData.LimitData? {
        let placeholder = CodexUsageData.LimitData(percentage: 0, resetsAt: nil)
        let showPlaceholder = UserSettings.shared.shouldShowCustomPlaceholderInPopover

        switch primaryRingType {
        case .codexPrimary:
            return codexUsageData.primary ?? (showPlaceholder ? placeholder : nil)
        case .codexSecondary:
            return codexUsageData.secondary ?? (showPlaceholder ? placeholder : nil)
        default:
            return nil
        }
    }

    private var secondaryData: CodexUsageData.LimitData? { codexUsageData.secondary }

    private var showSecondaryRing: Bool {
        primaryRingType == .codexPrimary && activeCodexTypes.contains(.codexSecondary) && secondaryData != nil
    }

    private var isCodexRefreshing: Bool {
        refreshState.isRefreshingProvider(.codex)
    }

    // MARK: - Body

    var body: some View {
        VStack(spacing: 15) {
            // 圆环区域
            // 根据用户设置选择圆环图或节奏图
            Group {
                switch graphDisplayType {
                case .ring:
                    ZStack {
                        if let primary = primaryRingData {
                            let primaryColor = primaryRingColor(for: primary.percentage)
                            let primaryRange = UsageRingDisplay.displayedTrimRange(
                                usedPercentage: primary.percentage,
                                showRemainingMode: showRemainingMode
                            )
                            let paceLayout = ringPaceLayout(primary: primary)

                            // 背景圆环
                            Circle()
                                .stroke(Color.gray.opacity(0.2), lineWidth: 10)
                                .frame(width: 100, height: 100)
                                .ringPaceHoles(paceLayout, on: .primary)

                            // 主进度条（刷新中显示加载动画）
                            if isCodexRefreshing {
                                codexLoadingAnimation()
                            } else {
                                UsageRingArc(primaryRange)
                                    .stroke(
                                        primaryColor,
                                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                                    )
                                    .frame(width: 100, height: 100)
                                    .rotationEffect(.degrees(-90))
                                    .animation(
                                        UsageRingDisplay.toggleAnimation,
                                        value: primaryRange
                                    )
                                    .ringPaceHoles(paceLayout, on: .primary)
                            }

                            // 外层细圆环（Secondary / 7天）
                            if showSecondaryRing, let secondary = secondaryData {
                                let secondaryRange = UsageRingDisplay.displayedTrimRange(
                                    usedPercentage: secondary.percentage,
                                    showRemainingMode: showRemainingMode
                                )

                                Circle()
                                    .stroke(Color.gray.opacity(0.15), lineWidth: 3)
                                    .frame(width: 114, height: 114)
                                    .ringPaceHoles(paceLayout, on: .outer)

                                if isCodexRefreshing {
                                    codexOuterLoadingAnimation()
                                } else {
                                    UsageRingArc(secondaryRange)
                                        .stroke(
                                            UsageColorScheme.codexSecondaryColorSwiftUI(secondary.percentage),
                                            style: StrokeStyle(lineWidth: 3, lineCap: .round)
                                        )
                                        .frame(width: 114, height: 114)
                                        .rotationEffect(.degrees(-90))
                                        .animation(
                                            UsageRingDisplay.toggleAnimation,
                                            value: secondaryRange
                                        )
                                        .ringPaceHoles(paceLayout, on: .outer)
                                }
                            }

                            // 中心百分比
                            DetailUsageRingCenterText(
                                usedPercentage: primary.percentage,
                                showRemainingMode: showRemainingMode
                            )

                            // 节奏标记
                            RingPaceMarkerLayer(
                                layout: paceLayout,
                                primaryColor: primaryColor,
                                outerColor: UsageColorScheme.codexSecondaryColorSwiftUI(secondaryData?.percentage ?? 0)
                            )
                        }
                    }
                    .frame(height: 114)
                    .contentShape(Circle())
                case .pace:
                    PaceGraphView(
                        codexUsageData: codexUsageData,
                        activeDisplayTypes: activeCodexTypes,
                        isRefreshing: isCodexRefreshing,
                        showRemainingMode: showRemainingMode
                    )
                    .frame(height: 114)
                    .contentShape(Rectangle())
                }
            }
            .onTapGesture {
                if refreshState.canRefresh && !refreshState.isRefreshing {
                    onRefresh?()
                }
            }
            .onLongPressGesture(minimumDuration: 3.0) {
                // 长按圆环切换动画类型（仅圆环图有效）
                guard graphDisplayType == .ring else { return }
                let allTypes = UsageDetailView.LoadingAnimationType.allCases
                let currentIndex = allTypes.firstIndex(of: animationType) ?? 0
                animationType = allTypes[(currentIndex + 1) % allTypes.count]

                onAnimationHint?(animationType.name)
            }

            // 限制行
            VStack(spacing: 5) {
                ForEach(activeCodexTypes, id: \.self) { type in
                    UnifiedLimitRow(
                        type: type,
                        codexData: codexUsageData,
                        showRemainingMode: showRemainingMode
                    )
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                onToggleRemainingMode?()
            }
            .padding(.horizontal, 14)
        }
    }

    /// Codex 双圆环上节奏标记的布局
    private func ringPaceLayout(primary: CodexUsageData.LimitData) -> RingPaceMarkerLayout {
        let settings = UserSettings.shared

        func fraction(_ type: LimitType, resetsAt: Date?) -> Double? {
            RingPaceMarkerGeometry.markerFraction(
                isEnabled: settings.showRingPaceMarker,
                isRefreshing: isCodexRefreshing,
                resetsAt: resetsAt,
                windowSeconds: PaceGraphView.windowSeconds(for: type),
                weekdaysOnly: settings.paceGraphWeekdaysOnly
            )
        }

        return RingPaceMarkerLayout(
            primaryFraction: primaryRingType.flatMap { fraction($0, resetsAt: primary.resetsAt) },
            outerFraction: showSecondaryRing ? fraction(.codexSecondary, resetsAt: secondaryData?.resetsAt) : nil,
            hasOuterRing: showSecondaryRing
        )
    }

    private func primaryRingColor(for percentage: Double) -> Color {
        if primaryRingType == .codexSecondary {
            return UsageColorScheme.codexSecondaryColorSwiftUI(percentage)
        }
        return UsageColorScheme.codexPrimaryColorSwiftUI(percentage)
    }

    // MARK: - Loading Animations

    private let codexPrimaryColor = Color(red: 45/255.0, green: 212/255.0, blue: 191/255.0)
    private let codexPrimaryDark = Color(red: 13/255.0, green: 148/255.0, blue: 136/255.0)
    private let codexSecondaryColor = Color(red: 96/255.0, green: 165/255.0, blue: 250/255.0)
    private let codexSecondaryDark = Color(red: 37/255.0, green: 99/255.0, blue: 235/255.0)
    private let codexSecondaryDeep = Color(red: 30/255.0, green: 58/255.0, blue: 138/255.0)

    @ViewBuilder
    private func codexLoadingAnimation() -> some View {
        switch animationType {
        case .rainbow:
            Circle()
                .trim(from: 0, to: 0.7)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [codexPrimaryColor, codexPrimaryDark, .cyan, codexPrimaryColor]),
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )
                .frame(width: 100, height: 100)
                .rotationEffect(.degrees(rotationAngle))
        case .dashed:
            Circle()
                .trim(from: 0, to: 1)
                .stroke(codexPrimaryColor, style: StrokeStyle(lineWidth: 10, lineCap: .round, dash: [10, 8]))
                .frame(width: 100, height: 100)
                .rotationEffect(.degrees(rotationAngle))
        case .pulse:
            ZStack {
                Circle()
                    .trim(from: 0, to: 0.6)
                    .stroke(codexPrimaryColor.opacity(0.8), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .frame(width: 90, height: 90)
                    .rotationEffect(.degrees(rotationAngle))
                Circle()
                    .trim(from: 0, to: 0.4)
                    .stroke(codexPrimaryColor.opacity(0.4), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .frame(width: 100, height: 100)
                    .rotationEffect(.degrees(-rotationAngle * 0.7))
            }
        }
    }

    @ViewBuilder
    private func codexOuterLoadingAnimation() -> some View {
        switch animationType {
        case .rainbow:
            Circle()
                .trim(from: 0, to: 0.7)
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [codexSecondaryColor, codexSecondaryDark, codexSecondaryDeep, codexSecondaryColor]),
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round)
                )
                .frame(width: 114, height: 114)
                .rotationEffect(.degrees(-rotationAngle))
        case .dashed:
            Circle()
                .trim(from: 0, to: 1)
                .stroke(codexSecondaryDark, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [8, 6]))
                .frame(width: 114, height: 114)
                .rotationEffect(.degrees(-rotationAngle))
        case .pulse:
            Circle()
                .trim(from: 0, to: 0.4)
                .stroke(codexSecondaryDark.opacity(0.6), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .frame(width: 114, height: 114)
                .rotationEffect(.degrees(-rotationAngle * 0.7))
        }
    }
}
