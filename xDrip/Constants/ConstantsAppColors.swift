//
//  ConstantsAppColors.swift
//  xdrip
//
//  Created by Paul Plant on 11/7/26.
//  Copyright © 2026 Johan Degraeve. All rights reserved.
//

import SwiftUI

/// Shared semantic colour palette for the application interface.
enum ConstantsAppColors {

    // MARK: - Base

    static let background = Color(red: 12 / 255, green: 12 / 255, blue: 14 / 255)
    static let groupedBackground = Color(red: 21 / 255, green: 21 / 255, blue: 24 / 255)
    static let primaryText = Color(white: 242 / 255)
    static let secondaryText = Color(red: 138 / 255, green: 138 / 255, blue: 143 / 255)
    static let tertiaryText = Color(red: 110 / 255, green: 110 / 255, blue: 116 / 255)
    static let disabledText = Color.gray

    // MARK: - Conventional rows

    /// Default text hierarchy for ordinary title/detail rows. Semantic status and indicator
    /// colours remain owned by their individual presentations.
    static let rowTitleText = primaryText
    static let rowDetailText = secondaryText

    // MARK: - Status

    static let normal = Color(red: 127 / 255, green: 211 / 255, blue: 168 / 255)
    static let warning = Color(red: 224 / 255, green: 181 / 255, blue: 98 / 255)
    static let caution = Color.orange
    static let urgent = Color(red: 224 / 255, green: 122 / 255, blue: 122 / 255)
    static let accent = Color.blue

    // MARK: - Home

    static let homePanelBackground = groupedBackground
    static let toolbarIcon = secondaryText
    static let toolbarLockedIcon = urgent
    static let toolbarAction = warning
    static let toolbarDestructiveAction = urgent
    static let toolbarNeutralAction = primaryText
    static let navigationTint = accent
    static let selectedTab = navigationTint
    static let clockText = Color.gray
    static let dataSourceText = secondaryText

    // MARK: - Sensor

    static let sensorText = secondaryText
    static let sensorProgress = Color.gray
    static let sensorWarning = warning
    static let sensorUrgent = caution
    static let sensorExpired = urgent

    // MARK: - Dexcom connection modes

    static let dexcomPrimaryMode = Color(red: 0.20, green: 0.82, blue: 0.96)
    static let dexcomCoexistenceMode = Color(red: 0.72, green: 0.40, blue: 1.0)

    // MARK: - Statistics

    /// SwiftUI-native statistics colours used by pie charts and TIR value labels.
    static let statisticsLow = Color(red: 224 / 255, green: 122 / 255, blue: 122 / 255)
    static let statisticsInRange = Color(red: 127 / 255, green: 211 / 255, blue: 168 / 255)
    static let statisticsHigh = Color(red: 224 / 255, green: 181 / 255, blue: 98 / 255)

    // MARK: - AGP

    /// Shared on-screen AGP palette. Printable reports retain their separate print-optimised colours.
    static let agpTargetFill = statisticsInRange.opacity(0.12)
    static let agpTargetRule = statisticsInRange.opacity(0.28)
    static let agpOuterBand = Color.cyan.opacity(0.18)
    static let agpInnerBand = Color.cyan.opacity(0.36)
    static let agpMedian = Color.cyan.opacity(0.85)
    static let agpXAxisGridLine = Color(white: 0.4).opacity(0.42)
    static let agpYAxisGridLine = Color(white: 0.3).opacity(0.42)
    static let agpObjectiveGridLine = Color(white: 0.7).opacity(0.5)
    static let agpPlotBorder = Color(.separator).opacity(0.45)

}

extension DexcomConnectionMode {
    var color: Color {
        switch self {
        case .primary: return ConstantsAppColors.dexcomPrimaryMode
        case .coexistence: return ConstantsAppColors.dexcomCoexistenceMode
        }
    }
}
