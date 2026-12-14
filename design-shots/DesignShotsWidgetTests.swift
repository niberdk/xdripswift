//
//  DesignShotsWidgetTests.swift
//  xdripTests
//
//  Renders the real widget views (XDripWidget.EntryView from "xDrip Widget/") with a demo entry.
//  The widget-only source files are compiled into the test target by
//  `design-shots/patch_project.py --widgets`, so this file is only added in that mode.
//  Lock-screen sizes are for a 6.1 inch iPhone. Demo values only.
//

import SwiftUI
import UIKit
import WidgetKit
import XCTest

final class DesignShotsWidgetTests: XCTestCase {

    @MainActor
    func testRenderLockScreenWidgets() throws {
        let now = Date()
        let minutes = DesignShotsDemo.sampleMinutes(hours: 12)
        let values = minutes.map { DesignShotsDemo.mgdl(minutesAgo: $0) }
        let dates = minutes.map { now.addingTimeInterval(-$0 * 60) }

        // Newest reading first, as the widget provider stores them.
        let state = XDripWidget.Entry.WidgetState(
            bgReadingValues: values,
            bgReadingDates: dates,
            isMgDl: false,
            slopeOrdinal: 4,
            deltaValueInUserUnit: 0.1,
            urgentLowLimitInMgDl: 55,
            lowLimitInMgDl: 70,
            highLimitInMgDl: 180,
            urgentHighLimitInMgDl: 250,
            dataSourceDescription: "Dexcom G7",
            followerPatientName: nil
        )
        let entry = XDripWidget.Entry(date: now, widgetState: state)

        // Lock screen accessories first, home screen widgets after, so a problem in the larger
        // ones can never cost us the accessory pictures.
        let families: [(name: String, family: WidgetFamily, size: CGSize)] = [
            ("widget-accessoryInline", .accessoryInline, CGSize(width: 172, height: 26)),
            ("widget-accessoryCircular", .accessoryCircular, CGSize(width: 76, height: 76)),
            ("widget-accessoryRectangular", .accessoryRectangular, CGSize(width: 172, height: 76)),
            ("widget-systemSmall", .systemSmall, CGSize(width: 158, height: 158)),
            ("widget-systemMedium", .systemMedium, CGSize(width: 338, height: 158)),
        ]

        for item in families {
            let view = familyView(item.family, entry: entry)
                .frame(width: item.size.width, height: item.size.height)
                .background(Color(white: 0.16))
                .ignoresSafeArea()
            let image = try DesignShotsRenderer.capture(view, size: item.size, scale: 3, settle: 3, name: item.name)
            attachShot(image, name: item.name)
        }
    }

    @ViewBuilder
    private func familyView(_ family: WidgetFamily, entry: XDripWidget.Entry) -> some View {
        // Existing families are computed views on EntryView, not standalone view structs.
        switch family {
        case .accessoryInline:
            AccessoryInlineView(entry: entry)
        case .accessoryCircular:
            XDripWidget.EntryView(entry: entry).accessoryCircularView
        case .accessoryRectangular:
            XDripWidget.EntryView(entry: entry).accessoryRectangularView
        case .systemSmall:
            XDripWidget.EntryView(entry: entry).systemSmallView
        case .systemMedium:
            XDripWidget.EntryView(entry: entry).systemMediumView
        default:
            EmptyView()
        }
    }

}
