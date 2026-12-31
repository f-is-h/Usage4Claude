//
//  UsageDetailView.swift
//  Usage4Claude
//
//  Created by f-is-h on 2025-10-15.
//  Copyright © 2025 f-is-h. All rights reserved.
//

import SwiftUI
import Combine

/// 用量详情视图
/// 显示 Claude 的当前使用情况，包括百分比进度条、倒计时和重置时间
struct UsageDetailView: View {
    @Binding var usageData: UsageData?
    @Binding var codexUsageData: CodexUsageData?
    @Binding var errorMessage: String?
    /// 当前错误是否为认证类错误：认证错误全屏提示引导去设置；
    /// 瞬时错误（限流/网络）在有缓存数据时保留数据展示，只在标题旁显示小叹号
    @Binding var errorRequiresAuthAction: Bool
    @Binding var codexErrorMessage: String?
    /// 当前 Codex 错误是否为认证类错误，语义同 errorRequiresAuthAction
    @Binding var codexErrorRequiresAuthAction: Bool
    /// Codex 三级刷新均失败，需要用户手动重新登录
    @Binding var codexNeedsRelogin: Bool
    @Binding var claudeResetAnnouncement: ClaudeResetAnnouncement?
    /// Codex 官方重置预告（Beta，第三方数据源 codex-reset.com）；nil 表示无预告或功能已关闭
    @Binding var codexResetAnnouncement: CodexResetAnnouncement?
    @ObservedObject var refreshState: RefreshState
    /// 菜单操作回调
    var onMenuAction: ((MenuAction) -> Void)? = nil
    @StateObject private var localization = LocalizationManager.shared
    /// 是否有可用更新（用于显示文字和徽章）
    @Binding var hasAvailableUpdate: Bool
    /// 是否应显示更新徽章（用户未确认时才显示徽章）
    @Binding var shouldShowUpdateBadge: Bool

    /// 加载动画效果类型
    enum LoadingAnimationType: Int, CaseIterable {
        case rainbow = 0   // 彩虹渐变旋转
        case dashed = 1    // 虚线旋转
        case pulse = 2     // 脉冲效果

        var name: String {
            switch self {
            case .rainbow: return L.LoadingAnimation.rainbow
            case .dashed: return L.LoadingAnimation.dashed
            case .pulse: return L.LoadingAnimation.pulse
            }
        }
    }

    // Claude 列加载动画类型（可长按圆环切换）
    @State var claudeAnimationType: LoadingAnimationType = .rainbow
    // Codex 列加载动画类型（独立）
    @State var codexAnimationType: LoadingAnimationType = .rainbow

    /// 菜单操作类型
    enum MenuAction {
        case settings
        case accounts
        case checkForUpdates
        case about
        case claudeStatus
        case codexStatus
        case coffee
        case githubSponsor
        case quit
        case refresh
        case refreshClaude
        case refreshCodex
        case codexRelogin
    }
    
    // 用于动画的状态（改为从外部传入，避免每次重建视图时重置）
    @State var rotationAngle: Double = 0
    @State var animationTimer: Timer?
    // 显示动画类型切换提示
    @State private var showAnimationTypeHint = false
    @State private var animationTypeHintName = ""
    @State private var animationTypeHintProvider: ProviderType?
    @State private var animationTypeHintDismissWorkItem: DispatchWorkItem?
    // 标题旁小叹号的说明当前为哪个 Provider 弹出；nil 表示未显示
    @State private var staleDataDetailProvider: ProviderType?
    // 显示更新通知
    @State private var showUpdateNotification = false
    // 显示模式切换（false: 已用量填充, true: 余量填充）
    // 真值存放在 UserSettings.showRemainingMode —— 菜单栏图标渲染读的是那一份。
    // 这里仍保留一份 @State，是为了让 popover 的切换动画走视图本地状态：
    // 若改成观察 UserSettings，它任何一个 @Published 变动都会重建整个 popover，
    // 正是本文件其它地方（如 TimelineView 那处注释）刻意避开的开销。
    @State private var showRemainingMode = UserSettings.shared.showRemainingMode
    // 图表样式（圆环 / 节奏）的本地镜像，道理同上：三点菜单里切换视图要立刻重绘，
    // 又不想为此观察整个 UserSettings。真值在 UserSettings.graphDisplayType
    @State private var graphDisplayType = UserSettings.shared.graphDisplayType
    // 圆环节奏标记的一次性介绍：主界面底部的通知条 + 三点菜单按钮上的红点。
    // 它不自动消失，关掉主界面再打开也还在；只有用户点了关闭、打开过三点菜单或右键菜单、
    // 切换过视图，才记为已看过。真值在 UserSettings.hasSeenRingPaceMarkerHint，这里是本地镜像
    @State private var showsRingPaceHint = UsageDetailView.shouldShowRingPaceHint(
        hasSeen: UserSettings.shared.hasSeenRingPaceMarkerHint
    )
    // 三点菜单里视图切换项上的小红点。打开菜单那一刻介绍就记为已看过了，
    // 所以它要比 showsRingPaceHint 多活一会儿：留到这次菜单关上为止
    @State private var badgesGraphTypeSwitch = UsageDetailView.shouldShowRingPaceHint(
        hasSeen: UserSettings.shared.hasSeenRingPaceMarkerHint
    )
    // 主界面此刻是否开着。菜单跟踪通知是全应用范围的（设置窗口里的下拉框也会发），
    // 只有主界面开着时打开的菜单才算「看过」
    @State private var isOnScreen = false
    
    // MARK: - Body

    private var isMultiProviderActive: Bool {
        UserSettings.shared.isMultiProviderActive
            && (codexUsageData != nil || codexErrorMessage != nil || UserSettings.shared.hasValidCodexCredentials)
    }

    private var isCodexOnlyActive: Bool {
        !isMultiProviderActive
            && ((!UserSettings.shared.hasValidCredentials && UserSettings.shared.hasValidCodexCredentials)
                || (usageData == nil && (codexUsageData != nil || codexErrorMessage != nil)))
    }

    private var isClaudeRefreshing: Bool {
        refreshState.isRefreshingProvider(.claude)
    }

    /// 获取当前 Claude 活动的显示类型
    private var activeDisplayTypes: [LimitType] {
        guard let data = usageData else { return [] }
        return UserSettings.shared.getActiveDisplayTypes(usageData: data)
            .filter { $0.provider == .claude }
    }

    /// 获取当前 Codex 活动的显示类型
    private var activeCodexDisplayTypes: [LimitType] {
        guard let codex = codexUsageData else { return [] }
        return UserSettings.shared.getActiveDisplayTypes(usageData: nil, codexUsageData: codex)
            .filter { $0.provider == .codex }
    }

    /// 根据活动类型数量计算动态高度（单 Provider 模式）
    private var dynamicHeight: CGFloat {
        let activeCount = activeDisplayTypes.count

        // 统一使用动态计算，确保底部边距一致
        // 基础高度：圆环、标题、上下边距等固定内容的总高度
        // 每行实际高度：文字(12pt) + vertical padding(12pt) + 背景高度 ≈ 26pt
        // 行间距：5pt
        let baseHeight: CGFloat = 190
        let rowHeight: CGFloat = 26
        let spacing: CGFloat = 5

        // 单限制固定显示2行，双限制和3+限制显示对应行数
        let rowCount = activeCount == 1 ? 2 : activeCount
        let textHeight = CGFloat(rowCount) * rowHeight + CGFloat(max(0, rowCount - 1)) * spacing

        return baseHeight + textHeight
    }

    /// Codex-only 模式的动态高度
    private var codexOnlyHeight: CGFloat {
        let activeCount = activeCodexDisplayTypes.count
        let baseHeight: CGFloat = 190
        let rowHeight: CGFloat = 26
        let spacing: CGFloat = 5
        let rowCount = activeCount == 1 ? 2 : max(activeCount, codexUsageData == nil ? 0 : 1)
        let textHeight = CGFloat(rowCount) * rowHeight + CGFloat(max(0, rowCount - 1)) * spacing

        return baseHeight + textHeight
    }

    /// 双 Provider 模式的动态高度（取两列最大行数）
    private var multiProviderHeight: CGFloat {
        let claudeRowCount: Int
        if let data = usageData {
            let types = UserSettings.shared.getActiveDisplayTypes(usageData: data)
                .filter { $0.provider == .claude }
            claudeRowCount = types.count == 1 ? 2 : max(types.count, 1)
        } else {
            claudeRowCount = 2
        }

        let codexRowCount: Int
        if let codex = codexUsageData {
            let types = UserSettings.shared.getActiveDisplayTypes(usageData: nil, codexUsageData: codex)
                .filter { $0.provider == .codex }
            codexRowCount = max(types.count, 1)
        } else {
            codexRowCount = 2
        }

        let maxRows = max(claudeRowCount, codexRowCount)
        let rowHeight: CGFloat = 26
        let spacing: CGFloat = 5
        let rowsHeight = CGFloat(maxRows) * rowHeight + CGFloat(max(0, maxRows - 1)) * spacing
        return 190 + rowsHeight
    }

    private var contentSpacing: CGFloat {
        let visibleTypeCount = isCodexOnlyActive ? activeCodexDisplayTypes.count : activeDisplayTypes.count
        return visibleTypeCount >= 2 ? 10 : 16
    }

    private var multiProviderDividerHeight: CGFloat {
        max(35, multiProviderHeight - 28)
    }

    private var contentWidth: CGFloat {
        isMultiProviderActive ? 580 : 290
    }

    private var contentHeight: CGFloat {
        if isMultiProviderActive {
            return multiProviderHeight
        }
        if isCodexOnlyActive {
            return codexOnlyHeight
        }
        return dynamicHeight
    }

    /// Claude 双圆环上节奏标记的布局
    private func claudeRingPaceLayout(data: UsageData, primary: UsageData.LimitData) -> RingPaceMarkerLayout {
        let settings = UserSettings.shared
        let types = activeDisplayTypes
        let showsFiveHour = types.contains(.fiveHour)
        // 与画外环的条件保持一致：7 天数据缺失时，自定义模式仍会画一个 0% 的占位环
        let hasOuterRing = showsFiveHour && types.contains(.sevenDay)
            && (data.sevenDay != nil || settings.shouldShowCustomPlaceholderInPopover)

        func fraction(_ type: LimitType, resetsAt: Date?) -> Double? {
            RingPaceMarkerGeometry.markerFraction(
                isEnabled: settings.showRingPaceMarker,
                isRefreshing: isClaudeRefreshing,
                resetsAt: resetsAt,
                windowSeconds: PaceGraphView.windowSeconds(for: type),
                weekdaysOnly: settings.paceGraphWeekdaysOnly
            )
        }

        return RingPaceMarkerLayout(
            // 粗环画的是 5 小时限制；没选 5 小时时由 7 天限制顶上
            primaryFraction: fraction(showsFiveHour ? .fiveHour : .sevenDay, resetsAt: primary.resetsAt),
            outerFraction: hasOuterRing ? fraction(.sevenDay, resetsAt: data.sevenDay?.resetsAt) : nil,
            hasOuterRing: hasOuterRing
        )
    }

    /// 标题旁小叹号要说明的错误；nil 表示不显示
    /// 有缓存数据时的瞬时错误（限流/网络）不清空界面，只提示；认证类错误和无数据时走全屏错误页
    private func staleDataWarning(for provider: ProviderType) -> String? {
        switch provider {
        case .claude:
            guard usageData != nil, !errorRequiresAuthAction else { return nil }
            return errorMessage
        case .codex:
            guard codexUsageData != nil, !codexErrorRequiresAuthAction, !codexNeedsRelogin else { return nil }
            return codexErrorMessage
        }
    }

    @ViewBuilder
    private var claudeMainContent: some View {
        if let error = errorMessage, usageData == nil || errorRequiresAuthAction {
            // 错误信息（无缓存数据或认证类错误时才全屏展示）
            VStack(spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 40))
                    .foregroundColor(.orange)
                Text(error)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)

                // 操作按钮组
                HStack(spacing: 12) {
                    // 如果是认证信息错误，显示设置按钮
                    if errorRequiresAuthAction {
                        Button(action: {
                            onMenuAction?(.accounts)
                        }) {
                            Label(L.Usage.goToSettings, systemImage: "key.fill")
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(Color.blue)
                                .foregroundColor(.white)
                                .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                    }

                    // 诊断连接按钮（所有错误都显示）
                    Button(action: {
                        onMenuAction?(.accounts)
                    }) {
                        Label(L.Usage.runDiagnostic, systemImage: "stethoscope")
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Color.orange)
                            .foregroundColor(.white)
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        } else if let data = usageData {
            // 使用数据
            VStack(spacing: 15) {
                // 根据用户设置选择圆环图或节奏图
                Group {
                    switch graphDisplayType {
                    case .ring:
                        // 圆形进度条
                        ZStack {
                            let primaryLimitData = getPrimaryLimitData(data: data, activeTypes: activeDisplayTypes)

                            if let primary = primaryLimitData {
                                let primaryRingColor = colorForPrimaryByActiveTypes(data: data, activeTypes: activeDisplayTypes)
                                let primaryRingRange = UsageRingDisplay.displayedTrimRange(
                                    usedPercentage: primary.percentage,
                                    showRemainingMode: showRemainingMode
                                )
                                let paceLayout = claudeRingPaceLayout(data: data, primary: primary)

                                Circle()
                                    .stroke(Color.gray.opacity(0.2), lineWidth: 10)
                                    .frame(width: 100, height: 100)
                                    .ringPaceHoles(paceLayout, on: .primary)

                                if isClaudeRefreshing {
                                    loadingAnimation()
                                } else {
                                    UsageRingArc(primaryRingRange)
                                        .stroke(
                                            primaryRingColor,
                                            style: StrokeStyle(lineWidth: 10, lineCap: .round)
                                        )
                                        .frame(width: 100, height: 100)
                                        .rotationEffect(.degrees(-90))
                                        .animation(
                                            UsageRingDisplay.toggleAnimation,
                                            value: primaryRingRange
                                        )
                                        .ringPaceHoles(paceLayout, on: .primary)
                                }

                                if activeDisplayTypes.contains(.fiveHour) &&
                                   activeDisplayTypes.contains(.sevenDay) {
                                    let sevenDayPercentage = data.sevenDay?.percentage ?? (UserSettings.shared.shouldShowCustomPlaceholderInPopover ? 0 : nil)

                                    if let percentage = sevenDayPercentage {
                                        let outerRingRange = UsageRingDisplay.displayedTrimRange(
                                            usedPercentage: percentage,
                                            showRemainingMode: showRemainingMode
                                        )

                                        Circle()
                                            .stroke(Color.gray.opacity(0.15), lineWidth: 3)
                                            .frame(width: 114, height: 114)
                                            .ringPaceHoles(paceLayout, on: .outer)

                                        if isClaudeRefreshing {
                                            outerLoadingAnimation()
                                        } else {
                                            UsageRingArc(outerRingRange)
                                                .stroke(
                                                    colorForSevenDay(percentage),
                                                    style: StrokeStyle(lineWidth: 3, lineCap: .round)
                                                )
                                                .frame(width: 114, height: 114)
                                                .rotationEffect(.degrees(-90))
                                                .animation(
                                                    UsageRingDisplay.toggleAnimation,
                                                    value: outerRingRange
                                                )
                                                .ringPaceHoles(paceLayout, on: .outer)
                                        }
                                    }
                                }

                                DetailUsageRingCenterText(
                                    usedPercentage: primary.percentage,
                                    showRemainingMode: showRemainingMode
                                )

                                RingPaceMarkerLayer(
                                    layout: paceLayout,
                                    primaryColor: primaryRingColor,
                                    outerColor: colorForSevenDay(data.sevenDay?.percentage ?? 0)
                                )
                            }
                        }
                        .contentShape(Circle())
                    case .pace:
                        PaceGraphView(
                            usageData: data,
                            activeDisplayTypes: activeDisplayTypes,
                            isRefreshing: isClaudeRefreshing,
                            showRemainingMode: showRemainingMode
                        )
                        .contentShape(Rectangle())
                    }
                }
                .frame(height: 114)
                .onTapGesture {
                    if refreshState.canRefresh && !refreshState.isRefreshing {
                        onMenuAction?(.refreshClaude)
                    }
                }
                .onLongPressGesture(minimumDuration: 3.0) {
                    // 长按圆环切换动画类型（仅圆环图有效）
                    guard graphDisplayType == .ring else { return }
                    let allTypes = LoadingAnimationType.allCases
                    let currentIndex = allTypes.firstIndex(of: claudeAnimationType) ?? 0
                    let nextIndex = (currentIndex + 1) % allTypes.count
                    claudeAnimationType = allTypes[nextIndex]

                    showAnimationHint(claudeAnimationType.name, provider: .claude)
                }

                VStack(spacing: 8) {
                    let activeTypes = activeDisplayTypes

                    if activeTypes.count >= 2 {
                        VStack(spacing: 5) {
                            ForEach(activeTypes, id: \.self) { type in
                                UnifiedLimitRow(
                                    type: type,
                                    data: data,
                                    showRemainingMode: showRemainingMode
                                )
                            }
                            // 前两个模型走上面的 opus / sonnet 槽位；第三个及以后的模型
                            // （如同时出现 Fable + Opus + Sonnet）在此按 Claude API 顺序补齐，
                            // 形状在圆角方 / 斜切方之间轮换，标签用 API 返回的模型名。
                            // 仅智能模式展开全部；自定义模式尊重用户勾选的固定槽位。
                            if UserSettings.shared.displayMode == .smart {
                                let overflow = Array(data.weeklyModels.enumerated()).dropFirst(2)
                                ForEach(overflow, id: \.offset) { entry in
                                    UnifiedLimitRow(
                                        type: entry.offset % 2 == 0 ? .opusWeekly : .sonnetWeekly,
                                        data: data,
                                        showRemainingMode: showRemainingMode,
                                        weeklyModelOverride: entry.element
                                    )
                                }
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            toggleRemainingMode()
                        }
                    } else if activeTypes.count == 1 {
                        let singleType = activeTypes.first!

                        if singleType == .fiveHour, let fiveHour = data.fiveHour {
                            VStack(spacing: 5) {
                                InfoRow(
                                    icon: "clock.fill",
                                    title: L.Usage.fiveHourLimit,
                                    value: fiveHour.formattedResetsInHours
                                )
                                InfoRow(
                                    icon: "arrow.clockwise",
                                    title: L.Usage.resetTime,
                                    value: fiveHour.formattedResetTimeShort
                                )
                            }
                        } else if singleType == .sevenDay, let sevenDay = data.sevenDay {
                            VStack(spacing: 5) {
                                InfoRow(
                                    icon: "calendar",
                                    title: L.Usage.sevenDayLimit,
                                    value: sevenDay.formattedResetsInDays,
                                    tintColor: .purple
                                )
                                InfoRow(
                                    icon: "calendar.badge.clock",
                                    title: L.Usage.resetDate,
                                    value: sevenDay.formattedResetDateLong,
                                    tintColor: .purple
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 14)
            }
        } else {
            // 加载中
            VStack(spacing: 12) {
                ProgressView()
                    .scaleEffect(1.2)
                Text(L.Usage.loading)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            .frame(height: 100)
        }
    }

    /// 瞬时错误（如 429 限流）提示：标题旁的小叹号，点击后弹出说明
    /// - Note: 此前是内容区顶部的横幅，出现和消失都会改变弹窗高度（双栏时另一侧也跟着撑开）；
    ///   放进固定高度的标题行，弹窗尺寸不再跳动。说明用系统 popover 而不是 tooltip（.help）：
    ///   tooltip 只能悬停触发，且实测在这个弹窗里不出现
    private func staleDataIndicator(_ error: String, provider: ProviderType) -> some View {
        Image(systemName: "exclamationmark.triangle.fill")
            .font(.system(size: 12))
            .foregroundColor(.orange)
            .contentShape(Rectangle())
            .onTapGesture { toggleStaleDataDetail(for: provider) }
            .accessibilityLabel(error)
            .popover(
                isPresented: Binding(
                    get: { staleDataDetailProvider == provider },
                    set: { isPresented in
                        if !isPresented, staleDataDetailProvider == provider {
                            staleDataDetailProvider = nil
                        }
                    }
                ),
                arrowEdge: .bottom
            ) {
                staleDataDetail(error, provider: provider)
            }
    }

    /// 小叹号弹出的说明：错误原因 + 界面上的数据是几点拿到的
    private func staleDataDetail(_ error: String, provider: ProviderType) -> some View {
        let lines = [
            error,
            [L.Error.showingCachedData, lastFetchedTimeText(for: provider)].compactMap { $0 }.joined(separator: " ")
        ]
        return VStack(alignment: .leading, spacing: 4) {
            Text(lines[0])
            Text(lines[1])
                .foregroundColor(.secondary)
        }
        .font(.system(size: DetailPopoverText.fontSize))
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: DetailPopoverText.width(fitting: lines, maxWidth: 260), alignment: .leading)
        .padding(12)
    }

    // MARK: - Header Buttons

    /// 三点菜单按钮的外观
    ///
    /// - Parameter rotated: 是否套用那个 90 度旋转。真实的 `Menu` 由 AppKit 绘制，
    ///   会忽略 label 上的旋转，界面上看到的始终是横向的三个点；文档配图用的静态
    ///   替身要显式不转，否则渲染出来会变成竖向的，和实际界面对不上
    private func menuButtonLabel(rotated: Bool) -> some View {
        Image(systemName: "ellipsis")
            .font(.system(size: 14))
            .foregroundColor(.secondary)
            .rotationEffect(.degrees(rotated ? 90 : 0))
            .frame(width: 20, height: 20)
    }

    /// 刷新按钮 + 三点菜单按钮（共用于单列和双列头部）
    @ViewBuilder
    private var refreshAndMenuButtons: some View {
        Button(action: { onMenuAction?(.refresh) }) {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .opacity(refreshState.canRefresh ? 1.0 : 0.3)
                .rotationEffect(.degrees(refreshState.isRefreshing ? rotationAngle : 0))
                .frame(width: 20, height: 20)
        }
        .buttonStyle(.plain)
        .disabled(!refreshState.canRefresh || refreshState.isRefreshing)
        .focusable(false)

        ZStack(alignment: .topTrailing) {
            // 渲染文档配图时换成静态图标：ImageRenderer 画不了 AppKit 支撑的 Menu
            if DocsRenderMode.isActive {
                menuButtonLabel(rotated: false)
            } else {
            Menu {
                if UserSettings.shared.accounts.count > 1 {
                    Menu {
                        ForEach(UserSettings.shared.accounts) { account in
                            Button(action: { UserSettings.shared.switchToAccount(account) }) {
                                HStack {
                                    Text(account.displayName)
                                    if account.id == UserSettings.shared.currentAccountId {
                                        Spacer(); Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        let name = UserSettings.shared.currentAccountName ?? L.Menu.account
                        Label("\(L.Menu.accountPrefix) \(name)", systemImage: "person.2")
                    }
                    Divider()
                }

                if UserSettings.shared.codexAccounts.count > 1 {
                    Menu {
                        ForEach(UserSettings.shared.codexAccounts) { account in
                            Button(action: { UserSettings.shared.switchToCodexAccount(account) }) {
                                HStack {
                                    Text(account.displayName)
                                    if account.id == UserSettings.shared.currentCodexAccountId {
                                        Spacer(); Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        let name = UserSettings.shared.currentCodexAccount?.displayName ?? "Codex"
                        Label("Codex: \(name)", systemImage: "person.2.fill")
                    }
                    Divider()
                }

                // 圆环 / 节奏视图切换：与设置里的「图表样式」是同一个开关
                Button(action: toggleGraphDisplayType) {
                    let title = graphDisplayType == .ring ? L.Menu.switchToPaceView : L.Menu.switchToRingView
                    let iconName = graphDisplayType == .ring ? "chart.line.uptrend.xyaxis" : "circle.circle"
                    // 介绍还没看过时标题后带彩虹色「NEW」，指明按钮上的红点说的是这一项。
                    // 菜单里自绘的图标显示不出来，所以和「检查更新」一样用彩色文字
                    if badgesGraphTypeSwitch {
                        Label { Text(Self.badgedMenuTitle(title)) } icon: { Image(systemName: iconName) }
                    } else {
                        Label(title, systemImage: iconName)
                    }
                }
                Divider()

                Button(action: { onMenuAction?(.settings) }) {
                    Label(L.Menu.settings, systemImage: "gearshape")
                }
                Button(action: { onMenuAction?(.accounts) }) {
                    Label(L.Menu.accounts, systemImage: "key")
                }
                if hasAvailableUpdate {
                    Button(action: { onMenuAction?(.checkForUpdates) }) {
                        Label { Text(createUpdateMenuText()) } icon: {
                            Image(systemName: "exclamationmark.arrow.trianglehead.2.clockwise.rotate.90")
                        }
                    }
                } else {
                    Button(action: { onMenuAction?(.checkForUpdates) }) {
                        Label(L.Menu.checkUpdates, systemImage: "arrow.triangle.2.circlepath")
                    }
                }
                Button(action: { onMenuAction?(.about) }) {
                    Label(L.Menu.about, systemImage: "info.circle")
                }
                Divider()
                // 赞助组放在功能入口之后、状态页之前，与右键菜单保持同一顺序
                Button(action: { onMenuAction?(.githubSponsor) }) {
                    Label {
                        Text(L.Menu.githubSponsor)
                    } icon: {
                        Image(systemName: "heart.fill")
                            .foregroundStyle(.pink)
                    }
                }
                Button(action: { onMenuAction?(.coffee) }) {
                    Label(L.Menu.coffee, systemImage: "cup.and.saucer")
                }
                Divider()
                if !UserSettings.shared.accounts.isEmpty {
                    Button(action: { onMenuAction?(.claudeStatus) }) {
                        Label(L.Menu.claudeStatus, systemImage: "safari")
                    }
                }
                if !UserSettings.shared.codexAccounts.isEmpty {
                    Button(action: { onMenuAction?(.codexStatus) }) {
                        Label(L.Menu.codexStatus, systemImage: "safari.fill")
                    }
                }
                Divider()
                Button(action: { onMenuAction?(.quit) }) {
                    Label(L.Menu.quit, systemImage: "power")
                }
            } label: {
                menuButtonLabel(rotated: true)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .buttonStyle(.plain)
            .focusable(false)
            }

            // 更新徽章和节奏标记介绍共用这一个红点
            if shouldShowUpdateBadge || showsRingPaceHint {
                Circle().fill(Color.red).frame(width: 6, height: 6).offset(x: 5, y: -5)
            }
        }
    }

    /// 节奏标记的一次性介绍条，贴在主界面底部
    /// - Note: 样式沿用加载动画提示那一条（12pt、彩虹图标），但文案要换行，还带一个关闭按钮，
    ///   所以主界面按它的高度加高，而不是像单行提示那样把内容上移 18pt 腾位置。
    ///   文字定宽、高度按内容撑开，弹窗尺寸由 preferredContentSize 跟着布局结果走
    private var ringPaceHintBar: some View {
        HStack(alignment: .top, spacing: RingPaceHintBarLayout.spacing) {
            Image(systemName: "lightbulb.fill")
                .font(.system(size: RingPaceHintBarLayout.fontSize, weight: .medium))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.red, .orange, .yellow, .green, .blue, .purple],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: RingPaceHintBarLayout.iconWidth, height: RingPaceHintBarLayout.lineHeight)

            // 节奏视图里没有圆环标记可介绍，只说在哪里切换视图
            Text(graphDisplayType == .ring ? L.Usage.ringPaceHint : L.Usage.ringPaceHintPaceView)
                .font(.system(size: RingPaceHintBarLayout.fontSize))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: RingPaceHintBarLayout.textWidth(contentWidth: contentWidth), alignment: .leading)

            Button(action: {
                badgesGraphTypeSwitch = false
                markRingPaceHintSeen()
            }) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.secondary)
                    .frame(width: RingPaceHintBarLayout.closeWidth, height: RingPaceHintBarLayout.lineHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(false)
        }
        .frame(width: contentWidth)
        .padding(.bottom, RingPaceHintBarLayout.bottomPadding)
    }

    @ViewBuilder
    private func headerView(provider: ProviderType, showsControls: Bool) -> some View {
        let headerIconSize: CGFloat = 18
        let headerRowHeight: CGFloat = 20
        HStack {
            if provider == .claude {
                if let icon = ImageHelper.createAppIcon(size: headerIconSize) {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: headerIconSize, height: headerIconSize)
                } else {
                    Image(systemName: "chart.pie.fill")
                        .foregroundColor(.blue)
                }
            } else if let icon = ImageHelper.createCodexIcon(size: headerIconSize) {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: headerIconSize, height: headerIconSize)
            }

            // 标题与其后的状态标记视觉上是一组，间距收紧到 4pt，给重置预告的文字留出宽度
            HStack(spacing: 4) {
                Text(provider == .claude ? L.Usage.title : L.Usage.codexTitle)
                    .font(.headline)
                    // 标题优先完整显示，挤不下时由重置预告的文字缩小让位
                    .layoutPriority(1)

                if let error = staleDataWarning(for: provider) {
                    staleDataIndicator(error, provider: provider)
                }

                // 重置预告放在标题行：高度固定，出现/消失都不挤动下方图表，圆环与线性图共用同一位置
                if provider == .claude, let announcement = claudeResetAnnouncement {
                    ClaudeResetAnnouncementBadge(announcement: announcement)
                } else if provider == .codex, let announcement = codexResetAnnouncement {
                    CodexResetAnnouncementBadge(announcement: announcement)
                }
            }
            // 高于 Spacer：放得下时整组不被 Spacer 分走宽度
            .layoutPriority(1)

            // 最小宽度为 0：与刷新按钮之间仍有 HStack 默认间距，最挤时把这 4pt 也让给文字
            Spacer(minLength: 0)

            if showsControls {
                refreshAndMenuButtons
            }
        }
        .frame(height: headerRowHeight, alignment: .center)
        .padding(.horizontal)
        .padding(.top)
    }

    @ViewBuilder
    private var updateNotificationView: some View {
        if showUpdateNotification {
            HStack(spacing: 6) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.red, .orange, .yellow, .green, .blue, .purple, .red],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                rainbowText(L.Update.Notification.available)
                    .font(.system(size: 14))
            }
            .padding(.horizontal, 12)
            .padding(.top, -8)
            .padding(.bottom, 6)
            .transition(.opacity.combined(with: .scale))
        }
    }

    private func codexColumn(_ codex: CodexUsageData) -> CodexColumnView {
        CodexColumnView(
            codexUsageData: codex,
            showRemainingMode: $showRemainingMode,
            refreshState: refreshState,
            animationType: $codexAnimationType,
            rotationAngle: $rotationAngle,
            onRefresh: { onMenuAction?(.refreshCodex) },
            onAnimationHint: { showAnimationHint($0, provider: .codex) },
            onToggleRemainingMode: toggleRemainingMode,
            graphDisplayType: graphDisplayType
        )
    }

    @ViewBuilder
    private func codexOnlyMainContent(codex: CodexUsageData?) -> some View {
        if let codex {
            codexColumn(codex)
        } else if let error = codexErrorMessage {
            VStack(spacing: 12) {
                Image(systemName: codexNeedsRelogin ? "lock.open.trianglebadge.exclamationmark.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 40))
                    .foregroundColor(.orange)
                Text(error)
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .foregroundColor(.secondary)

                if codexNeedsRelogin {
                    // 三级刷新均失败：提供一键重新登录入口
                    Button(action: {
                        onMenuAction?(.codexRelogin)
                    }) {
                        Label(L.Usage.codexRelogin, systemImage: "arrow.counterclockwise.circle.fill")
                            .padding(.horizontal, 20)
                            .padding(.vertical, 8)
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)
                } else {
                    HStack(spacing: 12) {
                        // 与 Claude 一致：只有认证类错误才引导去设置，网络/限流错误去改凭据无济于事
                        if codexErrorRequiresAuthAction {
                            Button(action: {
                                onMenuAction?(.accounts)
                            }) {
                                Label(L.Usage.goToSettings, systemImage: "key.fill")
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(Color.blue)
                                    .foregroundColor(.white)
                                    .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                        }

                        Button(action: {
                            onMenuAction?(.accounts)
                        }) {
                            Label(L.Usage.runDiagnostic, systemImage: "stethoscope")
                                .padding(.horizontal, 16)
                                .padding(.vertical, 8)
                                .background(Color.orange)
                                .foregroundColor(.white)
                                .cornerRadius(8)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding()
        } else {
            VStack(spacing: 12) {
                ProgressView()
                    .scaleEffect(1.2)
                Text(L.Usage.loading)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            .frame(height: 100)
        }
    }

    private var singleProviderBody: some View {
        VStack(spacing: contentSpacing) {
            VStack(spacing: contentSpacing) {
                headerView(provider: .claude, showsControls: true)
                claudeMainContent
            }
            .offset(y: isAnimationHintVisible(for: .claude) ? -18 : 0)

            animationHintView(for: .claude)
            updateNotificationView
            Spacer()
        }
    }

    private func codexOnlyBody(codex: CodexUsageData?) -> some View {
        VStack(spacing: contentSpacing) {
            VStack(spacing: contentSpacing) {
                headerView(provider: .codex, showsControls: true)
                codexOnlyMainContent(codex: codex)
            }
            .offset(y: isAnimationHintVisible(for: .codex) ? -18 : 0)

            animationHintView(for: .codex)
            updateNotificationView
            Spacer()
        }
    }

    private func multiProviderBody(codex: CodexUsageData?) -> some View {
        VStack(spacing: contentSpacing) {
            HStack(alignment: .top, spacing: 0) {
                VStack(spacing: contentSpacing) {
                    ZStack(alignment: .bottom) {
                        VStack(spacing: contentSpacing) {
                            headerView(provider: .claude, showsControls: false)
                            claudeMainContent
                        }
                        .offset(y: isAnimationHintVisible(for: .claude) ? -18 : 0)
                    }
                    .overlay(alignment: .bottom) {
                        animationHintOverlay(for: .claude)
                    }
                }
                .frame(width: 290, alignment: .top)

                VStack(spacing: contentSpacing) {
                    ZStack(alignment: .bottom) {
                        VStack(spacing: contentSpacing) {
                            headerView(provider: .codex, showsControls: true)
                            codexOnlyMainContent(codex: codex)
                        }
                        .offset(y: isAnimationHintVisible(for: .codex) ? -18 : 0)
                    }
                    .overlay(alignment: .bottom) {
                        animationHintOverlay(for: .codex)
                    }
                }
                .frame(width: 290, alignment: .top)
            }
            .overlay(alignment: .center) {
                ProviderDivider(height: multiProviderDividerHeight)
                    .allowsHitTesting(false)
            }

            updateNotificationView
            Spacer()
        }
    }

    private func isAnimationHintVisible(for provider: ProviderType) -> Bool {
        showAnimationTypeHint && animationTypeHintProvider == provider
    }

    @ViewBuilder
    private func animationHintView(for provider: ProviderType) -> some View {
        if isAnimationHintVisible(for: provider) {
            animationHintContent
                .transition(.opacity.combined(with: .scale))
        }
    }

    @ViewBuilder
    private func animationHintOverlay(for provider: ProviderType) -> some View {
        if isAnimationHintVisible(for: provider) {
            animationHintContent
                .offset(y: contentSpacing + 2)
                .transition(.opacity.combined(with: .scale))
        }
    }

    private var animationHintContent: some View {
        AnimationTypeHintView(animationTypeName: animationTypeHintName)
            .padding(.top, -8)
            .padding(.bottom, 6)
            .allowsHitTesting(false)
    }

    var body: some View {
        VStack(spacing: 0) {
            Group {
                if isMultiProviderActive {
                    multiProviderBody(codex: codexUsageData)
                } else if isCodexOnlyActive {
                    codexOnlyBody(codex: codexUsageData)
                } else {
                    singleProviderBody
                }
            }
            .frame(width: contentWidth, height: contentHeight)

            if showsRingPaceHint {
                ringPaceHintBar
            }
        }
        .animation(.easeInOut(duration: 0.25), value: isMultiProviderActive)
        .animation(.easeInOut(duration: 0.25), value: isCodexOnlyActive)
        .animation(.easeInOut(duration: 0.25), value: showAnimationTypeHint)
        .id(localization.updateTrigger)  // 语言变化时重新创建视图
        .onAppear {
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                // 关闭期间菜单栏侧若有改动，重新打开时对齐回来
                showRemainingMode = UserSettings.shared.showRemainingMode
                graphDisplayType = UserSettings.shared.graphDisplayType
            }
            isOnScreen = true
            // 如果打开时已经在刷新，启动旋转动画
            if refreshState.isRefreshing {
                startRotationAnimation()
            }
            // 如果有更新通知消息，显示通知
            if refreshState.notificationMessage != nil {
                withAnimation {
                    showUpdateNotification = true
                }
                // 3秒后隐藏通知
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    withAnimation {
                        showUpdateNotification = false
                    }
                }
            }
        }
        .onChange(of: refreshState.isRefreshing) { newValue in
            if newValue { startRotationAnimation() } else { stopRotationAnimation() }
        }
        .onChange(of: staleDataDetailProvider) { provider in
            // 说明小弹窗收起：交给 MenuBarUI 判断是否点在了主界面之外
            if provider == nil {
                NotificationCenter.default.post(name: .detailPopoverDismissed, object: nil)
            }
        }
        .onChange(of: refreshState.notificationMessage) { message in
            // 监听通知消息变化
            if message != nil {
                withAnimation {
                    showUpdateNotification = true
                }
                // 3秒后隐藏通知
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    withAnimation {
                        showUpdateNotification = false
                    }
                }
            } else {
                withAnimation {
                    showUpdateNotification = false
                }
            }
        }
        .onDisappear {
            // 视图消失时清理定时器和重置状态
            stopRotationAnimation()
            animationTypeHintDismissWorkItem?.cancel()
            animationTypeHintProvider = nil
            staleDataDetailProvider = nil
            // 关掉主界面不算看过节奏标记的介绍，下次打开它还在
            isOnScreen = false
            if !showsRingPaceHint { badgesGraphTypeSwitch = false }
        }
        // 「已看过」可能在主界面之外被改动：右键菜单、调试设置里的重置按钮
        .onReceive(UserSettings.shared.$hasSeenRingPaceMarkerHint) { hasSeen in
            let shouldShow = UsageDetailView.shouldShowRingPaceHint(hasSeen: hasSeen)
            if shouldShow != showsRingPaceHint { showsRingPaceHint = shouldShow }
            // 主界面关着时在别处看过了（右键菜单），菜单项上的红点不必留到下次
            if shouldShow || !isOnScreen { badgesGraphTypeSwitch = shouldShow }
        }
        // 右键菜单里也能切换视图
        .onReceive(UserSettings.shared.$graphDisplayType) { type in
            if type != graphDisplayType { graphDisplayType = type }
        }
        // SwiftUI 的 Menu 没有「被打开」的回调，借 AppKit 的菜单跟踪通知来知道三点菜单被打开了
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)) { _ in
            if isOnScreen { markRingPaceHintSeen() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)) { _ in
            // 菜单关上后，视图切换项上的小红点随介绍一起结束
            if isOnScreen, !showsRingPaceHint { badgesGraphTypeSwitch = false }
        }
        #if DEBUG
        .background(
            UserSettings.shared.effectiveDebugKeepDetailWindowOpen ? Color.white : Color.clear
        )
        #endif
    }

    private func showAnimationHint(_ animationTypeName: String, provider: ProviderType) {
        animationTypeHintDismissWorkItem?.cancel()
        animationTypeHintName = animationTypeName
        animationTypeHintProvider = provider

        withAnimation(.easeInOut(duration: 0.25)) {
            showAnimationTypeHint = true
        }

        let dismissWorkItem = DispatchWorkItem {
            withAnimation(.easeInOut(duration: 0.25)) {
                showAnimationTypeHint = false
                animationTypeHintProvider = nil
            }
        }
        animationTypeHintDismissWorkItem = dismissWorkItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: dismissWorkItem)
    }

    /// 界面上这份数据是什么时候拿到的：当天只显示时分，跨天带上日期
    private func lastFetchedTimeText(for provider: ProviderType) -> String? {
        guard let date = refreshState.lastSuccessAt[provider] else { return nil }
        return Calendar.current.isDateInToday(date)
            ? TimeFormatHelper.formatTimeOnly(date)
            : TimeFormatHelper.formatDateTime(date, dateTemplate: "MMMd")
    }

    /// 点小叹号：弹出或收起说明；点弹窗外任意处由系统自动收起
    private func toggleStaleDataDetail(for provider: ProviderType) {
        staleDataDetailProvider = staleDataDetailProvider == provider ? nil : provider
    }

    // MARK: - Ring Pace Hint

    /// 菜单项标题后接逐字彩虹色的「NEW」（各语言统一用英文）
    private static func badgedMenuTitle(_ title: String) -> AttributedString {
        let colors: [Color] = [.red, .orange, .green, .blue, .purple]
        var attributed = AttributedString(title + "   ")
        for (index, character) in "NEW".enumerated() {
            var letter = AttributedString(String(character))
            letter.foregroundColor = colors[index % colors.count]
            attributed.append(letter)
        }
        return attributed
    }

    /// 渲染文档配图时不带介绍条
    private static func shouldShowRingPaceHint(hasSeen: Bool) -> Bool {
        !hasSeen && !DocsRenderMode.isActive
    }

    /// 记为已看过。通知条和红点由上面对 `$hasSeenRingPaceMarkerHint` 的监听收起
    private func markRingPaceHintSeen() {
        guard !UserSettings.shared.hasSeenRingPaceMarkerHint else { return }
        UserSettings.shared.hasSeenRingPaceMarkerHint = true
    }

    /// 三点菜单里的视图切换
    private func toggleGraphDisplayType() {
        let next: GraphDisplayType = graphDisplayType == .ring ? .pace : .ring
        graphDisplayType = next
        UserSettings.shared.graphDisplayType = next
        // 用户已经自己找到并用过这个入口，不必再介绍
        markRingPaceHintSeen()
    }

    private func toggleRemainingMode() {
        withAnimation(UsageRingDisplay.toggleAnimation) {
            showRemainingMode.toggle()
        }
        // 写回 settings：持久化，同时它的 didSet 会 post .remainingModeToggled，
        // MenuBarManager 收到后让菜单栏图标沿同一条 spring 曲线过渡过去
        UserSettings.shared.showRemainingMode = showRemainingMode
    }
}

// 预览
struct UsageDetailView_Previews: PreviewProvider {
    @State static var sampleData: UsageData? = UsageData(
        fiveHour: UsageData.LimitData(
            percentage: 45,
            resetsAt: Date().addingTimeInterval(3600 * 2.5)
        ),
        sevenDay: nil,
        opus: nil,
        sonnet: nil,
        extraUsage: nil
    )

    @State static var errorMsg: String? = nil
    @State static var errorRequiresAuth = false
    @State static var codexErrorMsg: String? = nil
    @State static var codexErrorRequiresAuth = false
    @State static var codexData: CodexUsageData? = nil
    @State static var codexNeedsRelogin = false
    @State static var codexResetAnnouncement: CodexResetAnnouncement? = nil
    @StateObject static var refreshState = RefreshState()
    @State static var hasUpdate = false
    @State static var shouldShowBadge = false

    static var previews: some View {
        UsageDetailView(
            usageData: $sampleData,
            codexUsageData: $codexData,
            errorMessage: $errorMsg,
            errorRequiresAuthAction: $errorRequiresAuth,
            codexErrorMessage: $codexErrorMsg,
            codexErrorRequiresAuthAction: $codexErrorRequiresAuth,
            codexNeedsRelogin: $codexNeedsRelogin,
            claudeResetAnnouncement: .constant(nil),
            codexResetAnnouncement: $codexResetAnnouncement,
            refreshState: refreshState,
            hasAvailableUpdate: $hasUpdate,
            shouldShowUpdateBadge: $shouldShowBadge
        )
    }
}

// MARK: - Ring Pace Hint Bar Layout

/// 节奏标记介绍条的排版常量
private enum RingPaceHintBarLayout {
    static let fontSize: CGFloat = 12
    static let lineHeight: CGFloat = 15
    static let spacing: CGFloat = 6
    static let iconWidth: CGFloat = 14
    static let closeWidth: CGFloat = 16
    static let horizontalPadding: CGFloat = 12
    static let bottomPadding: CGFloat = 12

    static func textWidth(contentWidth: CGFloat) -> CGFloat {
        contentWidth - horizontalPadding * 2 - iconWidth - closeWidth - spacing * 2
    }

}
