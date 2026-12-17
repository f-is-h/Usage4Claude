import XCTest
import CoreGraphics
@testable import Usage4ClaudeCore

/// 覆盖风险：圆环上的节奏标记画错位置（用户据此误判自己超前还是落后于匀速），
/// 在不该出现的时候出现（刷新中、窗口未开始），或者站点压坏相邻的圆环。
final class RingPaceMarkerGeometryTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_000_000)
    private let fiveHour = UsagePaceGraphMath.fiveHourWindow
    private let sevenDay = UsagePaceGraphMath.sevenDayWindow

    /// 固定为周六日休息、UTC 的日历，结果不随运行机器的地区与时区变化
    private var workweekCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    /// 2026-09-14 是周一
    private func utc(_ day: Int, _ hour: Int = 0) -> Date {
        workweekCalendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour))!
    }

    private func fraction(
        isEnabled: Bool = true,
        isRefreshing: Bool = false,
        resetsAt: Date?,
        windowSeconds: TimeInterval,
        weekdaysOnly: Bool = false
    ) -> Double? {
        RingPaceMarkerGeometry.markerFraction(
            isEnabled: isEnabled,
            isRefreshing: isRefreshing,
            resetsAt: resetsAt,
            windowSeconds: windowSeconds,
            weekdaysOnly: weekdaysOnly,
            calendar: workweekCalendar,
            now: now
        )
    }

    // MARK: - 画不画

    func testMarkerSitsAtTheElapsedShareOfTheWindow() throws {
        let value = try XCTUnwrap(fraction(resetsAt: now.addingTimeInterval(fiveHour * 0.25), windowSeconds: fiveHour))
        XCTAssertEqual(value, 0.75, accuracy: 1e-9)
    }

    func testNoMarkerWhenDisabled() {
        XCTAssertNil(fraction(isEnabled: false, resetsAt: now.addingTimeInterval(fiveHour / 2), windowSeconds: fiveHour))
    }

    func testNoMarkerWhileRefreshing() {
        XCTAssertNil(fraction(isRefreshing: true, resetsAt: now.addingTimeInterval(fiveHour / 2), windowSeconds: fiveHour))
    }

    /// 没有重置时间 = 窗口尚未开始。这时把标记画在 0% 会被读成「时间刚开始」，其实是根本没开始计时
    func testNoMarkerBeforeTheWindowStarts() {
        XCTAssertNil(fraction(resetsAt: nil, windowSeconds: sevenDay))
    }

    func testMarkerStaysOnTheTrackForOverdueReset() throws {
        let value = try XCTUnwrap(fraction(resetsAt: now.addingTimeInterval(-60), windowSeconds: fiveHour))
        XCTAssertEqual(value, 1)
    }

    // MARK: - 与节奏图同一个口径

    func testExpectedPaceMatchesPlainElapsedRatioByDefault() {
        let resetsAt = now.addingTimeInterval(sevenDay * 0.4)
        XCTAssertEqual(
            UsagePaceGraphMath.expectedPaceRatio(resetsAt: resetsAt, windowSeconds: sevenDay, weekdaysOnly: false, now: now),
            UsagePaceGraphMath.elapsedRatio(resetsAt: resetsAt, windowSeconds: sevenDay, now: now)
        )
    }

    func testWeekdaysOnlyAppliesToWeeklyWindow() {
        // 周一 0 点开始、下周一重置：周三中午恰好过了 5 个工作日的一半，按自然时间则是 2.5 / 7
        let ratio = UsagePaceGraphMath.expectedPaceRatio(
            resetsAt: utc(21), windowSeconds: sevenDay, weekdaysOnly: true, calendar: workweekCalendar, now: utc(16, 12))
        XCTAssertEqual(ratio, 0.5, accuracy: 1e-9)
    }

    func testWeekdaysOnlyDoesNotTouchFiveHourWindow() {
        // 周六凌晨 1 点、窗口再过 4 小时重置：5 小时窗口照常走，不因为是周末就停住
        let saturday = utc(19, 1)
        let ratio = UsagePaceGraphMath.expectedPaceRatio(
            resetsAt: saturday.addingTimeInterval(4 * 3600), windowSeconds: fiveHour,
            weekdaysOnly: true, calendar: workweekCalendar, now: saturday)
        XCTAssertEqual(ratio, 0.2, accuracy: 1e-9)
    }

    // MARK: - 位置

    func testOffsetStartsAtTwelveOClockAndRunsClockwise() {
        let radius: CGFloat = 50
        let top = RingPaceMarkerGeometry.offset(fraction: 0, radius: radius)
        XCTAssertEqual(top.width, 0, accuracy: 1e-9)
        XCTAssertEqual(top.height, -radius, accuracy: 1e-9)

        // 屏幕坐标 y 轴向下：四分之一圈在右侧，半圈在正下方
        let right = RingPaceMarkerGeometry.offset(fraction: 0.25, radius: radius)
        XCTAssertEqual(right.width, radius, accuracy: 1e-9)
        XCTAssertEqual(right.height, 0, accuracy: 1e-9)

        let bottom = RingPaceMarkerGeometry.offset(fraction: 0.5, radius: radius)
        XCTAssertEqual(bottom.width, 0, accuracy: 1e-9)
        XCTAssertEqual(bottom.height, radius, accuracy: 1e-9)
    }

    func testFullWindowLandsBackOnTheStartPoint() {
        let start = RingPaceMarkerGeometry.offset(fraction: 0, radius: 57)
        let end = RingPaceMarkerGeometry.offset(fraction: 1, radius: 57)
        XCTAssertEqual(start.width, end.width, accuracy: 1e-9)
        XCTAssertEqual(start.height, end.height, accuracy: 1e-9)
    }

    // MARK: - 站点造型

    private var primaryInnerEdge: CGFloat {
        RingPaceMarkerGeometry.primaryRingRadius - RingPaceMarkerGeometry.primaryRingLineWidth / 2
    }

    private var outerRingInnerEdge: CGFloat {
        RingPaceMarkerGeometry.outerRingRadius - RingPaceMarkerGeometry.outerRingLineWidth / 2
    }

    /// 站点以环中线为圆心，所以外缘半径 = 环中线半径 + 站点半径
    func testPrimaryStationStopsAtTheOuterRing() {
        let station = RingPaceMarkerGeometry.primaryStation(hasOuterRing: true)
        let outerEdge = RingPaceMarkerGeometry.primaryRingRadius + station.diameter / 2
        XCTAssertLessThanOrEqual(outerEdge, outerRingInnerEdge)
    }

    func testPrimaryStationIsWiderThanItsRing() {
        for hasOuterRing in [true, false] {
            let station = RingPaceMarkerGeometry.primaryStation(hasOuterRing: hasOuterRing)
            XCTAssertGreaterThan(station.diameter, RingPaceMarkerGeometry.primaryRingLineWidth)
        }
    }

    func testPrimaryStationGrowsWithoutANeighbor() {
        XCTAssertGreaterThan(
            RingPaceMarkerGeometry.primaryStation(hasOuterRing: false).diameter,
            RingPaceMarkerGeometry.primaryStation(hasOuterRing: true).diameter
        )
    }

    /// 芯和描边之间要留出看得见的一圈空隙，否则站点就糊成一个实心点
    func testCoreLeavesAGapInsideTheBorder() {
        for hasOuterRing in [true, false] {
            let station = RingPaceMarkerGeometry.primaryStation(hasOuterRing: hasOuterRing)
            let innerDiameter = station.diameter - station.strokeWidth * 2
            XCTAssertGreaterThanOrEqual((innerDiameter - station.coreDiameter) / 2, 2)
        }
    }

    func testOuterStationHasNoCore() {
        XCTAssertEqual(RingPaceMarkerGeometry.outerStation.coreDiameter, 0)
    }

    /// 孔的边缘必须藏在描边下面：比描边内沿大（不漏环色），比外径小（不露出孔）
    func testHoleEdgeIsHiddenUnderTheBorder() {
        let stations = [
            RingPaceMarkerGeometry.primaryStation(hasOuterRing: true),
            RingPaceMarkerGeometry.primaryStation(hasOuterRing: false),
            RingPaceMarkerGeometry.outerStation
        ]
        for station in stations {
            XCTAssertGreaterThan(station.holeRadius, station.diameter / 2 - station.strokeWidth)
            XCTAssertLessThan(station.holeRadius, station.diameter / 2)
        }
    }

    // MARK: - 布局

    func testEmptyLayoutCutsNoHoles() {
        let layout = RingPaceMarkerLayout.none
        XCTAssertTrue(layout.isEmpty)
        XCTAssertNil(layout.primaryHole)
        XCTAssertNil(layout.outerHole)
    }

    /// 细环画出来了但没有标记（7 天窗口未开始、0% 占位环）：粗环站点仍要按双环收窄，不能压进细环
    func testPrimaryStationYieldsToAnOuterRingWithoutAMarker() {
        let layout = RingPaceMarkerLayout(primaryFraction: 0.3, outerFraction: nil, hasOuterRing: true)
        XCTAssertFalse(layout.isEmpty)
        XCTAssertEqual(layout.primaryStation, RingPaceMarkerGeometry.primaryStation(hasOuterRing: true))
        XCTAssertNil(layout.outerHole)
    }

    func testHolesSitOnTheirOwnRingCenterlines() throws {
        let layout = RingPaceMarkerLayout(primaryFraction: 0.25, outerFraction: 0.5, hasOuterRing: true)

        let primary = try XCTUnwrap(layout.primaryHole)
        XCTAssertEqual(primary.offset.width, RingPaceMarkerGeometry.primaryRingRadius, accuracy: 1e-9)
        XCTAssertEqual(primary.offset.height, 0, accuracy: 1e-9)
        XCTAssertEqual(primary.radius, layout.primaryStation.holeRadius)

        let outer = try XCTUnwrap(layout.outerHole)
        XCTAssertEqual(outer.offset.width, 0, accuracy: 1e-9)
        XCTAssertEqual(outer.offset.height, RingPaceMarkerGeometry.outerRingRadius, accuracy: 1e-9)
        XCTAssertEqual(outer.radius, layout.outerStation.holeRadius)
    }

    /// 细环站点的孔确实伸进了粗环，这正是粗环也要挖这个孔的原因；这条不成立时那层遮罩就可以删掉
    func testOuterHoleReachesIntoThePrimaryRing() {
        let holeInnerEdge = RingPaceMarkerGeometry.outerRingRadius - RingPaceMarkerGeometry.outerStation.holeRadius
        let primaryOuterEdge = RingPaceMarkerGeometry.primaryRingRadius + RingPaceMarkerGeometry.primaryRingLineWidth / 2
        XCTAssertLessThan(holeInnerEdge, primaryOuterEdge)
        XCTAssertGreaterThan(holeInnerEdge, primaryInnerEdge)
    }
}
