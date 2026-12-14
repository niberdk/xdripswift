//
//  RootHomeChartViews.swift
//  xdrip
//
//  Created by Paul Plant on 22/7/26.
//  Copyright © 2026 Johan Degraeve. All rights reserved.
//

import SwiftUI
import Charts

/// Main interactive chart with loading state and the reading shown at the panned end date.
struct RootHomeMainChartView: View {
    @AppStorage(UserDefaults.Key.targetMarkValue.rawValue) private var targetValueInMgDl = 0.0
    @Binding var selectedRange: RootHomeChartRange
    let showsTreatments: Bool
    var allowsTherapyCharts = true
    let chartState: GlucoseChartState
    let isLoading: Bool
    let scrollCoordinator: GlucoseChartScrollCoordinator
    let yAxisResetRevision: Int
    let updateChartStateIfNeeded: () -> Void
    let finishChartScroll: (_ forceReset: Bool, _ showsLoading: Bool) -> Void

    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var rangeOverlay = ChartDelayedState(false)
    @State private var hasUpdatedRangeDuringPinch = false
    @AppStorage("showIOBCOB") private var showIOBCOB = UserDefaults.standard.showIOBCOB
    @AppStorage(UserDefaults.Key.renderBasalDownwards.rawValue) private var renderBasalDownwards = true
    @State private var therapySeries = TherapyChartSeries()
    @State private var therapyRevision = 0
    // Hide curves immediately and cancel pending chart work when Treatments is off.
    private var hasIOB: Bool { showsTreatments && allowsTherapyCharts && showIOBCOB && !therapySeries.iob.isEmpty }
    private var hasCOB: Bool { showsTreatments && allowsTherapyCharts && showIOBCOB && !therapySeries.cob.isEmpty }
    // Reuse the glucose cache's buffered coverage, rounded outward so tiny pans do
    // not dispatch another fetch and rebuild for each visible-range change.
    private var therapyStart: Date { Date(timeIntervalSince1970: floor(chartState.dataStartDate.timeIntervalSince1970 / 3600) * 3600) }
    private var therapyEnd: Date { Date(timeIntervalSince1970: ceil(chartState.dataEndDate.timeIntervalSince1970 / 3600) * 3600) }
    private var seriesKey: String { scenePhase != .active ? "inactive" : "\(therapyStart)-\(therapyEnd)-\(showIOBCOB)-\(showsTreatments)-\(allowsTherapyCharts)-\(therapyRevision)-\(floor(Date().timeIntervalSince1970 / 60))" }

    private enum Layout {
        static let rangeOverlayTopInset: CGFloat = 8
        static let rangeOverlayHorizontalPadding: CGFloat = 10
        static let rangeOverlayVerticalPadding: CGFloat = 5
        static let rangeOverlayFontSize: CGFloat = 16
        static let rangeOverlayMinimumWidth: CGFloat = 70
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ForEach(RootHomeChartRange.allCases, id: \.self) { range in
                    Button { selectedRange = range } label: {
                        Text(range.settingsTitle)
                            .font(.system(size: 12))
                            .foregroundStyle(selectedRange == range ? Color.white : ConstantsAppColors.secondaryText)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(selectedRange == range ? Color(red: 42 / 255, green: 42 / 255, blue: 46 / 255) : Color(red: 28 / 255, green: 28 / 255, blue: 31 / 255), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedRange == range ? .isSelected : [])
                }
            }
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                GlucoseChartView(
                    glucoseChartType: .widgetSystemLarge,
                    bgReadingValues: nil,
                    bgReadingDates: nil,
                    isMgDl: UserDefaults.standard.bloodGlucoseUnitIsMgDl,
                    urgentLowLimitInMgDl: UserDefaults.standard.urgentLowMarkValue,
                    lowLimitInMgDl: UserDefaults.standard.lowMarkValue,
                    highLimitInMgDl: UserDefaults.standard.highMarkValue,
                    urgentHighLimitInMgDl: UserDefaults.standard.urgentHighMarkValue,
                    targetValueInMgDl: targetValueInMgDl,
                    liveActivityType: nil,
                    hoursToShowScalingHours: selectedRange.rawValue,
                    glucoseCircleDiameterScalingHours: selectedRange.glucoseCircleDiameterScalingHours,
                    showsTreatments: showsTreatments,
                    overrideChartHeight: geometry.size.height,
                    overrideChartWidth: geometry.size.width,
                    highContrast: nil,
                    chartState: chartState
                )
                .homeGlucoseStyle()
                .mainChartYAxisContext(
                    resetRevision: yAxisResetRevision, renderBasalDownwards: renderBasalDownwards
                )
                .therapyPlots(TherapyChartSeries(iob: hasIOB ? therapySeries.iob : [], cob: hasCOB ? therapySeries.cob : []))
                .chartBackground { proxy in
                    GeometryReader { plotGeometry in
                        let plot = plotGeometry[proxy.plotAreaFrame]
                        if let lowY = proxy.position(forY: UserDefaults.standard.lowMarkValue),
                           let highY = proxy.position(forY: UserDefaults.standard.highMarkValue) {
                            Rectangle()
                                .fill(ConstantsAppColors.normal.opacity(0.07))
                                .frame(width: plot.width, height: abs(lowY - highY))
                                .position(x: plot.midX, y: plot.minY + (lowY + highY) / 2)
                            Path { path in
                                path.move(to: CGPoint(x: plot.minX, y: plot.minY + lowY))
                                path.addLine(to: CGPoint(x: plot.maxX, y: plot.minY + lowY))
                            }
                            .stroke(ConstantsAppColors.urgent.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            Path { path in
                                path.move(to: CGPoint(x: plot.minX, y: plot.minY + highY))
                                path.addLine(to: CGPoint(x: plot.maxX, y: plot.minY + highY))
                            }
                            .stroke(ConstantsAppColors.warning.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        }
                    }
                    .allowsHitTesting(false)
                }
                .transaction { transaction in
                    transaction.animation = nil
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            scrollCoordinator.updateVisibleRange(value: value, chartWidth: geometry.size.width)
                            updateChartStateIfNeeded()
                        }
                        .onEnded { value in
                            scrollCoordinator.finishUpdatingVisibleRange(value: value, chartWidth: geometry.size.width)
                            finishChartScroll(false, false)
                        }
                )
                .simultaneousGesture(TapGesture(count: 2).onEnded {
                    scrollCoordinator.resetToNow()
                    finishChartScroll(true, true)
                })
                .simultaneousGesture(
                    MagnificationGesture()
                        .onChanged(updateRange)
                        .onEnded { _ in
                            hasUpdatedRangeDuringPinch = false
                        }
                )
                .clipped()

                if rangeOverlay.value {
                    HStack(spacing: 4) {
                        Text("\(Int(selectedRange.rawValue))")
                            .fontWeight(.semibold)
                            .monospacedDigit()
                        Text(Texts_Common.hours)
                    }
                    .font(.system(size: Layout.rangeOverlayFontSize))
                    .foregroundStyle(ConstantsAppColors.secondaryText)
                    .frame(minWidth: Layout.rangeOverlayMinimumWidth)
                    .padding(.horizontal, Layout.rangeOverlayHorizontalPadding)
                    .padding(.vertical, Layout.rangeOverlayVerticalPadding)
                    .background(
                        ConstantsAppColors.homePanelBackground,
                        in: RoundedRectangle(cornerRadius: ConstantsHomeView.standardCornerRadius, style: .continuous)
                    )
                    .padding(.top, Layout.rangeOverlayTopInset)
                    .allowsHitTesting(false)
                    .accessibilityElement(children: .combine)
                }

                if isLoading {
                    ProgressView()
                        .padding(8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        }
        }
        .task(id: seriesKey) {
            guard scenePhase == .active else { return }
            guard showsTreatments && allowsTherapyCharts && showIOBCOB else {
                therapySeries = TherapyChartSeries()
                return
            }
            let result = await TherapyMetricsManager.shared.chart(from: therapyStart, to: therapyEnd)
            guard !Task.isCancelled else { return }
            therapySeries = result
        }
        .onReceive(NotificationCenter.default.publisher(for: TherapyMetricsManager.changed)) { _ in if scenePhase == .active { therapyRevision &+= 1 } }
        .onDisappear {
            rangeOverlay.cancel()
        }
    }

    private func updateRange(magnification: CGFloat) {
        guard !hasUpdatedRangeDuringPinch else { return }

        let threshold = ConstantsHomeView.mainChartZoomMagnificationThreshold
        let newRange: RootHomeChartRange?

        // One pinch changes one range step as soon as it crosses the deliberate threshold.
        if magnification >= 1 + threshold {
            newRange = selectedRange.nextShorterRange
        } else if magnification <= 1 - threshold {
            newRange = selectedRange.nextLongerRange
        } else {
            newRange = nil
        }

        guard let newRange else { return }

        hasUpdatedRangeDuringPinch = true
        selectedRange = newRange
        showRangeOverlay()
    }

    private func showRangeOverlay() {
        rangeOverlay.cancel()

        var transaction = Transaction()
        transaction.animation = nil
        withTransaction(transaction) {
            rangeOverlay.value = true
        }

        // The owner schedules a value change without retaining this view and its old work item.
        rangeOverlay.schedule(
            false,
            after: ConstantsHomeView.mainChartZoomOverlayVisibleDuration,
            animation: .easeOut(duration: ConstantsHomeView.mainChartZoomOverlayFadeDuration)
        )
    }
}

/// Historical overview chart and the active main-chart window.
struct RootHomeMiniChartView: View {
    @AppStorage(UserDefaults.Key.targetMarkValue.rawValue) private var targetValueInMgDl = 0.0
    let miniChartHoursToShow: Double
    let chartState: GlucoseChartState
    let scrollCoordinator: GlucoseChartScrollCoordinator
    let updateChartStateIfNeeded: () -> Void
    let finishChartScroll: () -> Void
    let cycleMiniChartHoursToShow: () -> Void

    /// `nil` until a new drag is classified. The result is then held for the whole gesture because
    /// the active window moves away from its original touch point during a valid drag.
    @State private var activeWindowDragIsEnabled: Bool?

    private enum Layout {
        static let chartHeight: CGFloat = 60
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(String(format: NSLocalizedString("home.overviewHours", tableName: "HomeView", value: "Last %d hours", comment: "Overview chart title"), Int(miniChartHoursToShow)))
                .font(.system(size: 12))
                .foregroundStyle(ConstantsAppColors.secondaryText)
        GeometryReader { geometry in
            let overviewStartDate = chartState.startDate
            let edgeInsetTimeInterval = overviewEdgeInsetTimeInterval(chartWidth: geometry.size.width)
            let renderedOverviewEndDate = chartState.endDate.addingTimeInterval(edgeInsetTimeInterval)

            ZStack(alignment: .leading) {
                GlucoseChartView(
                    glucoseChartType: .miniChart,
                    bgReadingValues: nil,
                    bgReadingDates: nil,
                    isMgDl: UserDefaults.standard.bloodGlucoseUnitIsMgDl,
                    urgentLowLimitInMgDl: UserDefaults.standard.urgentLowMarkValue,
                    lowLimitInMgDl: UserDefaults.standard.lowMarkValue,
                    highLimitInMgDl: UserDefaults.standard.highMarkValue,
                    urgentHighLimitInMgDl: UserDefaults.standard.urgentHighMarkValue,
                    targetValueInMgDl: targetValueInMgDl,
                    liveActivityType: nil,
                    hoursToShowScalingHours: miniChartHoursToShow,
                    glucoseCircleDiameterScalingHours: miniChartHoursToShow,
                    overrideChartHeight: geometry.size.height,
                    overrideChartWidth: geometry.size.width,
                    highContrast: nil,
                    chartState: chartState
                )
                .homeGlucoseStyle(isMini: true)
                .transaction { transaction in
                    transaction.animation = nil
                }
                .contentShape(Rectangle())
                // Treat the fixed mini-chart as a scrubber: moving its active window updates the shared
                // coordinator and therefore the main chart, while the overview data stays stationary.
                .gesture(
                    DragGesture(minimumDistance: 5)
                        .onChanged { value in
                            if activeWindowDragIsEnabled == nil {
                                activeWindowDragIsEnabled = activeWindowContains(
                                    xPosition: value.startLocation.x,
                                    chartWidth: geometry.size.width,
                                    overviewStartDate: overviewStartDate,
                                    overviewEndDate: renderedOverviewEndDate
                                )
                            }

                            guard activeWindowDragIsEnabled == true else { return }

                            scrollCoordinator.updateVisibleRangeFromOverview(
                                value: value,
                                overviewStartDate: overviewStartDate,
                                overviewEndDate: renderedOverviewEndDate,
                                leadingEdgeInsetTimeInterval: edgeInsetTimeInterval,
                                chartWidth: geometry.size.width
                            )
                            updateChartStateIfNeeded()
                        }
                        .onEnded { value in
                            let shouldFinishDrag = activeWindowDragIsEnabled ?? activeWindowContains(
                                xPosition: value.startLocation.x,
                                chartWidth: geometry.size.width,
                                overviewStartDate: overviewStartDate,
                                overviewEndDate: renderedOverviewEndDate
                            )
                            activeWindowDragIsEnabled = nil

                            guard shouldFinishDrag else { return }

                            scrollCoordinator.finishUpdatingVisibleRangeFromOverview(
                                value: value,
                                overviewStartDate: overviewStartDate,
                                overviewEndDate: renderedOverviewEndDate,
                                leadingEdgeInsetTimeInterval: edgeInsetTimeInterval,
                                chartWidth: geometry.size.width
                            )
                            finishChartScroll()
                        }
                )
                .simultaneousGesture(TapGesture(count: 2).onEnded(cycleMiniChartHoursToShow))
                .clipped()
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .leading)
        }
        .frame(height: Layout.chartHeight)
        }
        .padding(10)
        .background(ConstantsAppColors.homePanelBackground, in: RoundedRectangle(cornerRadius: 16))
    }

    /// Converts the active window's dates into the same extended coordinate space used to render
    /// the mini-chart, so only touches that begin within the visible window can move it.
    private func activeWindowContains(
        xPosition: CGFloat,
        chartWidth: CGFloat,
        overviewStartDate: Date,
        overviewEndDate: Date
    ) -> Bool {
        guard chartWidth > 0,
              let activeWindowStartDate = chartState.overlayWindowStartDate,
              let activeWindowEndDate = chartState.overlayWindowEndDate,
              activeWindowStartDate < activeWindowEndDate else {
            return false
        }

        let overviewTimeInterval = overviewEndDate.timeIntervalSince(overviewStartDate)
        let visibleActiveStartDate = max(activeWindowStartDate, overviewStartDate)
        let visibleActiveEndDate = min(activeWindowEndDate, overviewEndDate)

        guard overviewTimeInterval > 0, visibleActiveStartDate < visibleActiveEndDate else { return false }

        let activeStartX = CGFloat(visibleActiveStartDate.timeIntervalSince(overviewStartDate) / overviewTimeInterval) * chartWidth
        let activeEndX = CGFloat(visibleActiveEndDate.timeIntervalSince(overviewStartDate) / overviewTimeInterval) * chartWidth

        return xPosition >= activeStartX && xPosition <= activeEndX
    }

    /// Uses one time-equivalent inset for both rounded corners without changing chart data. The
    /// trailing span protects the `now` edge. The overview-only clamp protects the leading edge.
    private func overviewEdgeInsetTimeInterval(chartWidth: CGFloat) -> TimeInterval {
        let visibleTimeInterval = chartState.endDate.timeIntervalSince(chartState.startDate)
        return ConstantsGlucoseChartSwiftUI.miniChartEdgeInsetTimeInterval(
            visibleTimeInterval: visibleTimeInterval,
            chartWidth: chartWidth
        )
    }
}

private extension GlucoseChartView {
    /// Use the renderer's existing styled series without changing cached data or gestures.
    func homeGlucoseStyle(isMini: Bool = false) -> Self {
        var view = self
        let samples = Array(zip(bgReadingValues, bgReadingDates))
        let colors = [ConstantsAppColors.urgent, ConstantsAppColors.normal, ConstantsAppColors.warning]
        if isMini {
            view.additionalBgReadingDataSets.append(homeSeries(samples, id: "homeOverview", color: Color(red: 154 / 255, green: 163 / 255, blue: 160 / 255), line: true))
        } else {
            let low = lowLimitInMgDl.mgDlToMmol(mgDl: isMgDl).bgValueRounded(mgDl: isMgDl)
            let high = highLimitInMgDl.mgDlToMmol(mgDl: isMgDl).bgValueRounded(mgDl: isMgDl)
            let urgentHigh = urgentHighLimitInMgDl.mgDlToMmol(mgDl: isMgDl).bgValueRounded(mgDl: isMgDl)
            for index in colors.indices {
                let points = samples.filter { sample in
                    let value = sample.0.mgDlToMmol(mgDl: isMgDl).bgValueRounded(mgDl: isMgDl)
                    let category = value <= low || value >= urgentHigh ? 0 : (value >= high ? 2 : 1)
                    return category == index
                }
                view.additionalBgReadingDataSets.append(homeSeries(points, id: "homeRange\(index)", color: colors[index], line: false))
            }
        }
        view.bgReadingValues = []
        view.bgReadingDates = []
        return view
    }

    func homeSeries(_ samples: [(Double, Date)], id: String, color: Color, line: Bool) -> GlucoseChartDataSet {
        GlucoseChartDataSet(bgReadingValues: samples.map { $0.0 }, bgReadingDates: samples.map { $0.1 },
                           seriesIdentifier: id, lineColor: line ? color : nil, pointColor: color,
                           lineWidth: 1.4, dash: [], showLine: line, showPoints: !line || samples.count == 1,
                           pointSizeMultiplier: 1, pointBorderColor: nil, pointBorderSizeMultiplier: nil)
    }
}
