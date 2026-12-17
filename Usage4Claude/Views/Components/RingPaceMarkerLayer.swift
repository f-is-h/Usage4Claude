//
//  RingPaceMarkerLayer.swift
//  Usage4Claude
//
//  Created by Claude Code on 2026-12-15.
//  Copyright © 2026 f-is-h. All rights reserved.
//

import SwiftUI

/// 叠在主界面双圆环上的节奏标记（「站点」）
///
/// 每个环上一个环色描边的小圆圈，标出按时间匀速使用、此刻应该用到的位置。
/// 尺寸与位置的计算在 `RingPaceMarkerGeometry`，这里只管画。
///
/// 站点中间是真的透明而不是填一块背景色：弹窗背景是系统的半透明材质，没有哪个纯色对得上。
/// 做法是圆环自己用 `ringPaceHoles(_:on:)` 在站点位置挖掉一个圆孔，这里再把描边和芯画上去。
/// 圆环没有被切断：孔比站点描边小一圈，孔的边缘始终压在描边下面。
struct RingPaceMarkerLayer: View {
    let layout: RingPaceMarkerLayout
    /// 粗环进度弧当前显示的颜色（已含色彩预警）
    let primaryColor: Color
    /// 细环进度弧当前显示的颜色
    let outerColor: Color

    var body: some View {
        ZStack {
            if let offset = layout.primaryOffset {
                station(layout.primaryStation, color: primaryColor)
                    .offset(offset)
                    // 两个站点角度接近时，细环站点压在粗环站点上：它的孔也要挖掉这里的描边
                    .ringPaceHole(layout.outerHole)
            }
            if let offset = layout.outerOffset {
                station(layout.outerStation, color: outerColor)
                    .offset(offset)
            }
        }
        .allowsHitTesting(false)
    }

    private func station(_ station: RingPaceMarkerGeometry.Station, color: Color) -> some View {
        Circle()
            .strokeBorder(color, lineWidth: station.strokeWidth)
            .frame(width: station.diameter, height: station.diameter)
            .overlay(
                Circle()
                    .fill(color)
                    .frame(width: station.coreDiameter, height: station.coreDiameter)
            )
    }
}

// MARK: - Ring Holes

/// 「整片区域减去一个圆」的遮罩形状，配合 even-odd 填充使用
private struct RingPaceHoleShape: Shape {
    let hole: RingPaceMarkerGeometry.Hole

    /// 遮罩向视图边界外多盖出去的距离。
    /// 圆环的描边画在自己的 frame 之外，站点也是靠 offset 画到 frame 外面的，遮罩必须把这些都盖住，
    /// 否则它们会被裁掉。最远的是细环站点，圆心离圆环圆心 57pt
    private static let reach: CGFloat = 80

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(rect.insetBy(dx: -Self.reach, dy: -Self.reach))
        path.addEllipse(in: CGRect(
            x: rect.midX + hole.offset.width - hole.radius,
            y: rect.midY + hole.offset.height - hole.radius,
            width: hole.radius * 2,
            height: hole.radius * 2
        ))
        return path
    }
}

extension View {
    /// 在视图上挖掉一个圆孔，位置相对视图中心；`hole` 为 nil 时原样返回，不加任何遮罩
    /// - Note: 每个孔单独一层遮罩。两个孔放进同一条 even-odd 路径的话，相交的部分会被重新填上
    @ViewBuilder
    func ringPaceHole(_ hole: RingPaceMarkerGeometry.Hole?) -> some View {
        if let hole {
            mask(RingPaceHoleShape(hole: hole).fill(style: FillStyle(eoFill: true)))
        } else {
            self
        }
    }

    /// 给圆环的轨道或进度弧挖出节奏标记的圆孔
    ///
    /// 粗环要挖两个：自己的站点，以及压进它外沿 0.75pt 的细环站点。细环只挖自己的。
    /// 没有标记时（已关闭、刷新中、窗口未开始）不加遮罩，渲染与没有这个功能时完全一样。
    func ringPaceHoles(_ layout: RingPaceMarkerLayout, on ring: RingPaceMarkerLayout.Ring) -> some View {
        ringPaceHole(ring == .primary ? layout.primaryHole : nil)
            .ringPaceHole(layout.outerHole)
    }
}
