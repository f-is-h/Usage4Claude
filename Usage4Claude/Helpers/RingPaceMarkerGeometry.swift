//
//  RingPaceMarkerGeometry.swift
//  Usage4Claude
//
//  Created by Claude Code on 2026-12-15.
//  Copyright © 2026 f-is-h. All rights reserved.
//

import Foundation
import CoreGraphics

/// 主界面圆环上节奏标记（「站点」）的纯计算：造型尺寸、位置、是否该画。
///
/// 节奏标记标出「按时间匀速使用、此刻应该用到的位置」，也就是窗口已过去的时间比例。
/// 进度弧越过标记表示用得比匀速快，没到标记表示还有余量。
/// 与 SwiftUI 解耦以便单元测试；绘制在 `RingPaceMarkerLayer`。
enum RingPaceMarkerGeometry {

    /// 站点造型：一个环色描边的圆圈，中间透出弹窗背景，可选一个环色的实心芯
    struct Station: Equatable {
        /// 外径
        let diameter: CGFloat
        let strokeWidth: CGFloat
        /// 0 表示不加芯
        let coreDiameter: CGFloat

        /// 要在圆环上挖掉的圆孔半径。
        /// 取到描边宽度的正中间：孔的边缘藏在描边下面，抗锯齿不会在描边内侧漏出一圈环色
        var holeRadius: CGFloat { diameter / 2 - strokeWidth / 2 }
    }

    /// 圆环上的一个圆孔，位置用相对圆环圆心的偏移表示
    struct Hole: Equatable {
        let offset: CGSize
        let radius: CGFloat
    }

    // MARK: - 圆环尺寸（须与圆环本体一致）

    /// 粗环：直径 100、线宽 10，占半径 45...55
    static let primaryRingRadius: CGFloat = 50
    static let primaryRingLineWidth: CGFloat = 10
    /// 外侧细环：直径 114、线宽 3，占半径 55.5...58.5
    static let outerRingRadius: CGFloat = 57
    static let outerRingLineWidth: CGFloat = 3

    // MARK: - 站点造型

    /// 粗环上的站点。
    ///
    /// 圆心始终在环中线上：偏向一侧的站点，观感上的位置会随相邻那个环此处有没有涂色而变。
    /// 有细环时外径收到 11pt（占 44.5...55.5），外缘正好停在细环内沿，不压到细环；
    /// 只有粗环时没有邻居，用 12pt（占 44...56）。
    static func primaryStation(hasOuterRing: Bool) -> Station {
        Station(diameter: hasOuterRing ? 11 : 12, strokeWidth: 1.5, coreDiameter: 4)
    }

    /// 细环上的站点：占 54.25...59.75，中间留 3.5pt。
    ///
    /// 环宽只有 3pt，站点再小就看不出中间是空的；代价是内缘压进粗环外沿 0.75pt，
    /// 所以细环站点的圆孔也要挖在粗环上。它太小，不加芯。
    static let outerStation = Station(diameter: 5.5, strokeWidth: 1, coreDiameter: 0)

    // MARK: - 位置

    /// 轨迹上某个比例位置相对圆心的偏移：0 在 12 点方向，顺时针推进
    /// - Note: 屏幕坐标 y 轴向下，角度增大就是视觉上的顺时针
    static func offset(fraction: Double, radius: CGFloat) -> CGSize {
        let angle = -Double.pi / 2 + 2 * Double.pi * fraction
        return CGSize(width: radius * CGFloat(cos(angle)), height: radius * CGFloat(sin(angle)))
    }

    /// 一个环的标记位置（窗口已过比例，0...1）；nil 表示这个环不画标记
    ///
    /// 不画的情况：用户关掉了标记、正在刷新（进度弧让位给加载动画）、
    /// 窗口尚未开始（没有重置时间，谈不上已过多少）。
    static func markerFraction(
        isEnabled: Bool,
        isRefreshing: Bool,
        resetsAt: Date?,
        windowSeconds: TimeInterval,
        weekdaysOnly: Bool,
        calendar: Calendar = .current,
        now: Date = Date()
    ) -> Double? {
        guard isEnabled, !isRefreshing, resetsAt != nil else { return nil }
        return UsagePaceGraphMath.expectedPaceRatio(
            resetsAt: resetsAt,
            windowSeconds: windowSeconds,
            weekdaysOnly: weekdaysOnly,
            calendar: calendar,
            now: now
        )
    }
}

/// 一组双圆环上节奏标记的布局：两个环各自画不画、画在哪
struct RingPaceMarkerLayout: Equatable {
    /// 双圆环里的哪一个
    enum Ring {
        /// 粗环
        case primary
        /// 外侧细环
        case outer
    }

    /// 粗环的标记位置；nil 表示不画
    let primaryFraction: Double?
    /// 细环的标记位置；nil 表示不画
    let outerFraction: Double?
    /// 细环本体是否画出来了。
    /// 它可能有环无标记（7 天窗口尚未开始、0% 占位环），粗环站点仍要给它让位，
    /// 所以不能用 `outerFraction != nil` 代替
    let hasOuterRing: Bool

    /// 什么都不画
    static let none = RingPaceMarkerLayout(primaryFraction: nil, outerFraction: nil, hasOuterRing: false)

    /// 两个环都没有标记
    var isEmpty: Bool { primaryFraction == nil && outerFraction == nil }

    var primaryStation: RingPaceMarkerGeometry.Station {
        RingPaceMarkerGeometry.primaryStation(hasOuterRing: hasOuterRing)
    }

    var outerStation: RingPaceMarkerGeometry.Station {
        RingPaceMarkerGeometry.outerStation
    }

    /// 粗环站点相对圆心的偏移
    var primaryOffset: CGSize? {
        primaryFraction.map {
            RingPaceMarkerGeometry.offset(fraction: $0, radius: RingPaceMarkerGeometry.primaryRingRadius)
        }
    }

    /// 细环站点相对圆心的偏移
    var outerOffset: CGSize? {
        outerFraction.map {
            RingPaceMarkerGeometry.offset(fraction: $0, radius: RingPaceMarkerGeometry.outerRingRadius)
        }
    }

    /// 粗环站点在粗环上挖的孔
    var primaryHole: RingPaceMarkerGeometry.Hole? {
        primaryOffset.map { .init(offset: $0, radius: primaryStation.holeRadius) }
    }

    /// 细环站点挖的孔。它压进粗环外沿，两个站点角度接近时还会压到粗环站点，
    /// 所以细环、粗环、粗环站点三处都要挖
    var outerHole: RingPaceMarkerGeometry.Hole? {
        outerOffset.map { .init(offset: $0, radius: outerStation.holeRadius) }
    }
}
