//
//  RootHomeStatisticsView.swift
//  xdrip
//
//  Created by Paul Plant on 22/7/26.
//  Copyright © 2026 Johan Degraeve. All rights reserved.
//

import SwiftUI

private struct RootHomeStatisticsTextScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

private struct RootHomeStatisticsMetricSpacingKey: EnvironmentKey {
    static let defaultValue: CGFloat = 10
}

private extension EnvironmentValues {
    var rootHomeStatisticsTextScale: CGFloat {
        get { self[RootHomeStatisticsTextScaleKey.self] }
        set { self[RootHomeStatisticsTextScaleKey.self] = newValue }
    }

    var rootHomeStatisticsMetricSpacing: CGFloat {
        get { self[RootHomeStatisticsMetricSpacingKey.self] }
        set { self[RootHomeStatisticsMetricSpacingKey.self] = newValue }
    }
}

/// Statistics values and time-in-range bar for the selected period.
struct RootHomeStatisticsView: View {
    let state: RootHomeStatisticsState
    let statisticsDays: Int
    let statisticsDaysChanged: (Int) -> Void
    let action: () -> Void
    var textScale: CGFloat = 1
    var metricSpacing: CGFloat = 10
    var pieSpacing: CGFloat = 6

    private enum Layout {
        static let rowHeight: CGFloat = 122
        static let verticalPadding: CGFloat = 5
        static let pieSize: CGFloat = 48
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                if let easterEgg = state.easterEgg {
                    Text(easterEgg.rawValue).accessibilityHidden(true)
                }
                if state.showsActivityIndicator {
                    ProgressView().tint(ConstantsAppColors.primaryText)
                }
                Spacer(minLength: 0)
                // The menu Picker ignores the requested label font, so provide its label directly.
                Menu {
                    Picker(
                        Texts_SettingsView.labelDaysToUseStatisticsTitle,
                        selection: Binding(
                            get: { statisticsDays },
                            set: statisticsDaysChanged
                        )
                    ) {
                        ForEach(RootHomeStatisticsPeriod.options, id: \.self) { days in
                            Text(RootHomeStatisticsPeriod.title(for: days))
                                .tag(days)
                        }
                    }
                } label: {
                    HStack(spacing: 2) {
                        Text(RootHomeStatisticsPeriod.title(for: statisticsDays))
                        Image(systemName: "chevron.up.chevron.down")
                    }
                    .font(.system(size: 13 * textScale))
                    .foregroundStyle(ConstantsAppColors.primaryText)
                }
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel(Texts_SettingsView.labelDaysToUseStatisticsTitle)
            }
            RootHomePieChartView(low: state.lowPercentage, inRange: state.inRangePercentage, high: state.highPercentage)
            HStack(spacing: 4) {
                rangeLabel(state.low, color: ConstantsAppColors.statisticsLow, limit: state.lowLimitText)
                Text("·")
                rangeLabel(state.inRange, color: ConstantsAppColors.statisticsInRange)
                Text("·")
                rangeLabel(state.high, color: ConstantsAppColors.statisticsHigh, limit: state.highLimitText)
            }
            .font(.system(size: 12 * textScale))
            .foregroundStyle(ConstantsAppColors.secondaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            HStack(spacing: 0) {
                RootHomeStatisticsMetricView(metric: state.average)
                RootHomeStatisticsMetricView(metric: state.gmi)
                RootHomeStatisticsMetricView(metric: state.cv)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(height: Self.preferredHeight(for: textScale, metricSpacing: metricSpacing))
        .background(ConstantsAppColors.homePanelBackground, in: RoundedRectangle(cornerRadius: 16))
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: action)
        .transaction { transaction in
            // Calculation updates replace statistic values immediately. Threshold colors animate separately.
            transaction.animation = nil
        }
        .environment(\.rootHomeStatisticsTextScale, textScale)
        .environment(\.rootHomeStatisticsMetricSpacing, metricSpacing)
    }

    private func rangeLabel(_ metric: RootHomeMetricState, color: Color, limit: String = "") -> some View {
        // ponytail: split into typed parts, the one-expression version timed out the type checker
        let value: Text = Text(metric.value).foregroundColor(color)
        let title: Text = Text(" " + metric.title).foregroundColor(ConstantsAppColors.secondaryText)
        let label: String = metric.title + " " + limit + " " + metric.value
        return (value + title)
            .frame(maxWidth: .infinity)
            .accessibilityLabel(label)
    }

    static func preferredHeight(for textScale: CGFloat, metricSpacing: CGFloat = 10) -> CGFloat {
        (Layout.rowHeight * textScale) + max(metricSpacing - 10, 0)
    }
}

/// Vertical group of statistics with matching column alignment.
struct RootHomeStatisticsColumn: View {
    @Environment(\.rootHomeStatisticsMetricSpacing) private var metricSpacing

    let top: RootHomeMetricState
    let bottom: RootHomeMetricState
    let limitText: String

    var body: some View {
        VStack(spacing: metricSpacing) {
            RootHomeStatisticsMetricView(metric: top, limitText: limitText)
            RootHomeStatisticsMetricView(metric: bottom)
        }
        .frame(maxWidth: .infinity)
    }
}

/// One statistics title, optional limit and calculated value.
struct RootHomeStatisticsMetricView: View {
    @Environment(\.rootHomeStatisticsTextScale) private var textScale

    let metric: RootHomeMetricState
    var limitText = ""

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 2) {
                Text(metric.title)
                    .font(.system(size: 12 * textScale))
                    .foregroundStyle(ConstantsAppColors.tertiaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)

                if !limitText.isEmpty {
                    Text(limitText)
                        .font(.system(size: 12 * textScale))
                        .foregroundStyle(ConstantsAppColors.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
            }
            .frame(maxWidth: .infinity, alignment: .center)

            Text(metric.value)
                .font(.system(size: 17 * textScale, weight: .semibold))
                .foregroundStyle(metric.valueColor)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}

/// Time-in-range proportions; zero-width categories do not reserve a gap.
struct RootHomePieChartView: View {
    let low: Double
    let inRange: Double
    let high: Double

    var body: some View {
        GeometryReader { geometry in
            let values = [max(0, low), max(0, inRange), max(0, high)]
            let colors = [ConstantsAppColors.statisticsLow, ConstantsAppColors.statisticsInRange, ConstantsAppColors.statisticsHigh]
            let total = values.reduce(0, +)
            let gaps = CGFloat(max(0, values.filter { $0 > 0 }.count - 1)) * 2
            HStack(spacing: 2) {
                ForEach(values.indices, id: \.self) { index in
                    if values[index] > 0, total > 0 {
                        Capsule()
                            .fill(colors[index])
                            .frame(width: max(0, geometry.size.width - gaps) * CGFloat(values[index] / total))
                    }
                }
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}
