//
//  RootHomeGlucoseReadingView.swift
//  xdrip
//
//  Created by Paul Plant on 22/7/26.
//  Copyright © 2026 Johan Degraeve. All rights reserved.
//

import SwiftUI

/// Current glucose value, age and delta presentation.
struct RootHomeGlucoseReadingView: View {
    let state: RootHomeGlucoseState
    let isScreenLocked: Bool
    let nightLockStatus: RootHomeLoopState?

    private enum Layout {
        static let infoHorizontalPadding: CGFloat = 8
        static let normalInfoFontSize: CGFloat = 20
        static let nightLockInfoFontSize: CGFloat = 26
        static let nightLockStatusSymbolSize: CGFloat = 24
        static let normalValueFontSize: CGFloat = 78
        // Start deliberately large so minimumScaleFactor fits every value to the available width.
        static let nightLockValueFontSize: CGFloat = 500
    }

    var body: some View {
        Group {
            if isScreenLocked {
                lockedReading
            } else {
                normalReading
            }
        }
    }

    private var lockedReading: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                ageText
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .allowsTightening(true)
                    .layoutPriority(1)

                Spacer(minLength: 12)

                HStack(spacing: 8) {
                    deltaText
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                        .allowsTightening(true)

                    nightLockStatusIndicator
                }
                .layoutPriority(1)
            }
            .padding(.horizontal, Layout.infoHorizontalPadding)

            Text(state.valueText)
                .font(.system(
                    size: isScreenLocked ? Layout.nightLockValueFontSize : Layout.normalValueFontSize,
                    weight: isScreenLocked ? .bold : .medium
                ))
                .foregroundStyle(state.valueColor)
                .strikethrough(state.valueHasStrikethrough, color: state.valueColor)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(isScreenLocked ? 0.01 : 0.2)
                .allowsTightening(true)
                .frame(maxWidth: .infinity)
        }
    }

    private var normalReading: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(readingParts.first.map(String.init) ?? state.valueText)
                    .font(.system(size: 72, weight: .light))
                    .tracking(-2)
                    .foregroundStyle(readingColor == ConstantsAppColors.normal ? ConstantsAppColors.primaryText : readingColor)
                    .strikethrough(state.valueHasStrikethrough, color: readingColor)
                    .minimumScaleFactor(0.2)
                Text(UserDefaults.standard.bloodGlucoseUnitIsMgDl ? Texts_Common.mgdl : Texts_Common.mmol)
                    .font(.system(size: 15))
                    .foregroundStyle(ConstantsAppColors.secondaryText)
                if readingParts.count > 1 {
                    Text(readingParts.dropFirst().joined(separator: " "))
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(readingColor)
                }
            }
            .lineLimit(1)
            HStack(spacing: 6) {
                Circle().fill(readingColor).frame(width: 7, height: 7)
                if !state.deltaText.isEmpty {
                    Text(state.deltaText)
                    Text("·")
                }
                Text(state.minutesText + (state.minutesAgoText.isEmpty ? "" : " " + state.minutesAgoText))
            }
            .font(.system(size: 13))
            .foregroundStyle(ConstantsAppColors.secondaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.55)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Layout.infoHorizontalPadding)
    }

    private var readingParts: [Substring] { state.valueText.split(separator: " ") }

    private var readingColor: Color {
        // Preserve stale/no-data styling; classify the displayed value in the user's unit.
        guard !state.valueHasStrikethrough, state.valueColor != ConstantsAppColors.disabledText,
              let value = Double((readingParts.first.map(String.init) ?? "").replacingOccurrences(of: ",", with: ".")) else {
            return state.valueColor
        }
        let isMgDl = UserDefaults.standard.bloodGlucoseUnitIsMgDl
        let low = UserDefaults.standard.lowMarkValue.mgDlToMmol(mgDl: isMgDl).bgValueRounded(mgDl: isMgDl)
        return value <= low ? ConstantsAppColors.urgent : state.valueColor
    }

    @ViewBuilder
    private var nightLockStatusIndicator: some View {
        if isScreenLocked, let nightLockStatus {
            if let statusSymbol = nightLockStatus.statusSymbol {
                AIDStatusSymbolImage(symbol: statusSymbol)
                    .font(.system(size: Layout.nightLockStatusSymbolSize, weight: .black))
                    .symbolRenderingMode(.monochrome)
                    .foregroundStyle(nightLockStatus.statusColor)
            } else if nightLockStatus.showsActivityIndicator {
                ProgressView()
                    .scaleEffect(0.85)
                    .tint(ConstantsAppColors.primaryText)
                    .frame(width: Layout.nightLockStatusSymbolSize, height: Layout.nightLockStatusSymbolSize)
            }
        }
    }

    private var infoFontSize: CGFloat {
        isScreenLocked ? Layout.nightLockInfoFontSize : Layout.normalInfoFontSize
    }

    private var ageText: Text {
        Text(state.minutesText)
            .font(.system(size: infoFontSize, weight: .medium))
            .foregroundColor(state.minutesColor)
        + Text(state.minutesAgoText.isEmpty ? "" : " \(state.minutesAgoText)")
            .font(.system(size: infoFontSize))
            .foregroundColor(ConstantsAppColors.secondaryText)
    }

    private var deltaText: Text {
        Text(state.deltaText)
            .font(.system(size: infoFontSize, weight: .medium))
            .foregroundColor(state.deltaColor)
        + Text(state.deltaUnitText.isEmpty ? "" : " \(state.deltaUnitText)")
            .font(.system(size: infoFontSize))
            .foregroundColor(ConstantsAppColors.secondaryText)
    }
}
