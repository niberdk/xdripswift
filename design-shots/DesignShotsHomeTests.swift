//
//  DesignShotsHomeTests.swift
//  xdripTests
//
//  Renders the real xDrip4iOS Home screen (RootHomeView, with its real chart managers reading
//  demo data from an in-memory Core Data store) to PNG files. Not a regression test: it only
//  produces pictures so a design change can be judged without Xcode. Demo values only.
//  This file is added to the xdripTests target by design-shots/patch_project.py (CI only).
//

import CoreData
import SwiftUI
import UIKit
import XCTest
@testable import xdrip

final class DesignShotsHomeTests: XCTestCase {

    // MARK: - Test

    @MainActor
    func testRenderStockHome() throws {
        let defaults = UserDefaults.standard
        defaults.bloodGlucoseUnitIsMgDl = false
        defaults.chartWidthInHours = 3
        defaults.miniChartHoursToShow = ConstantsGlucoseChart.miniChartHoursToShow1

        // 24 hours of demo readings, one every 5 minutes, in an in-memory store. The main chart
        // (3 hours) and the mini chart (24 hours) both load them through the real chart managers.
        let core = CoreDataManager(inMemoryModelName: ConstantsCoreData.modelName)
        let now = Date()
        for minutesAgo in DesignShotsDemo.sampleMinutes(hours: 24) {
            let value = DesignShotsDemo.mgdl(minutesAgo: minutesAgo)
            let reading = BgReading(
                timeStamp: now.addingTimeInterval(-(minutesAgo + 1) * 60),
                sensor: nil,
                calibration: nil,
                rawData: value,
                deviceName: nil,
                nsManagedObjectContext: core.mainManagedObjectContext
            )
            reading.calculatedValue = value
        }
        XCTAssertTrue(core.saveChangesSynchronously())

        let model = RootHomeStateModel()
        model.state = demoState(now: now)
        let syncManager = NightscoutSyncManager(coreDataManager: core, messageHandler: nil)

        let size = DesignShotsRenderer.screenSize
        DesignShotsRenderer.log("device=\(UIDevice.current.name) ios=\(UIDevice.current.systemVersion) screen=\(size)")

        // 1. Home inside the same kind of tab bar the app uses.
        let withTabBar = try DesignShotsRenderer.capture(
            tabbed(makeHome(core: core, model: model, syncManager: syncManager)),
            size: size,
            settle: 7,
            name: "home-stock"
        )
        attachShot(withTabBar, name: "home-stock")

        // 2. The Home view alone (no tab bar), as a second route to a usable picture.
        let bare = try DesignShotsRenderer.capture(
            makeHome(core: core, model: model, syncManager: syncManager),
            size: size,
            settle: 7,
            name: "home-stock-no-tabbar"
        )
        attachShot(bare, name: "home-stock-no-tabbar")
    }

    // MARK: - Views

    @MainActor
    private func makeHome(core: CoreDataManager, model: RootHomeStateModel, syncManager: NightscoutSyncManager) -> RootHomeView {
        RootHomeView(
            stateModel: model,
            sensorHealthIssueManager: SensorHealthIssueManager(),
            coreDataManager: core,
            nightscoutSyncManager: syncManager,
            actions: RootHomeActions()
        )
    }

    /// The real app wraps Home in a native five-tab TabView (RootTabView). Same symbols and
    /// order, empty black pages behind the other four tabs.
    @MainActor
    private func tabbed<Home: View>(_ home: Home) -> some View {
        TabView {
            home
                .padding(.bottom, 4)
                .tabItem { Label("Home", systemImage: "drop.fill") }
            ConstantsAppColors.background.ignoresSafeArea()
                .tabItem { Label("Treatments", systemImage: "list.clipboard.fill") }
            ConstantsAppColors.background.ignoresSafeArea()
                .tabItem { Label("Statistics", systemImage: "chart.bar.xaxis") }
            ConstantsAppColors.background.ignoresSafeArea()
                .tabItem { Label("Devices", systemImage: "antenna.radiowaves.left.and.right") }
            ConstantsAppColors.background.ignoresSafeArea()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
        }
        .tint(ConstantsAppColors.selectedTab)
        .colorScheme(.dark)
    }

    // MARK: - Demo state

    /// What a Dexcom G7 user in mmol/L sees: 6.4 flat, +0.1, TIR 78 %, sensor day 3 of 10.
    @MainActor
    private func demoState(now: Date) -> RootHomeState {
        var state = RootHomeState()

        var glucose = RootHomeGlucoseState()
        glucose.valueText = "6.4 \u{2192}"
        glucose.valueColor = ConstantsAppColors.normal
        glucose.minutesText = "1"
        glucose.minutesAgoText = "\(Texts_Common.minute) \(Texts_HomeView.ago)"
        glucose.minutesColor = ConstantsAppColors.primaryText
        glucose.deltaText = "+0.1"
        glucose.deltaUnitText = Texts_Common.mmol
        glucose.deltaColor = ConstantsAppColors.primaryText
        state.glucose = glucose

        var statistics = RootHomeStatisticsState()
        statistics.low = RootHomeMetricState(title: Texts_Common.lowStatistics, value: "3%", valueColor: ConstantsAppColors.statisticsLow)
        statistics.inRange = RootHomeMetricState(title: UserDefaults.standard.timeInRangeType.title, value: "78%", valueColor: ConstantsAppColors.statisticsInRange)
        statistics.high = RootHomeMetricState(title: Texts_Common.highStatistics, value: "19%", valueColor: ConstantsAppColors.statisticsHigh)
        statistics.lowPercentage = 3
        statistics.inRangePercentage = 78
        statistics.highPercentage = 19
        statistics.average = RootHomeMetricState(title: Texts_Common.averageStatistics, value: "7.4 " + Texts_Common.mmol)
        statistics.gmi = RootHomeMetricState(title: Texts_Common.statisticsGMI, value: "6.6%")
        statistics.cv = RootHomeMetricState(title: Texts_Common.cvStatistics, value: "31%")
        statistics.lowLimitText = "(<3.9)"
        statistics.highLimitText = "(>10.0)"
        state.statistics = statistics

        // Sensor day 3 of 10: 2 days 20 hours old.
        let sensorAgeInHours = 2.0 * 24 + 20
        let sensorStart = now.addingTimeInterval(-sensorAgeInHours * 3600)
        var sensor = RootHomeSensorState()
        sensor.title = "Dexcom G7"
        sensor.currentAge = sensorStart.daysAndHoursAgo()
        sensor.maxAge = " / " + Double(10 * 24 * 60).minutesToDaysAndHours()
        sensor.currentAgeColor = ConstantsAppColors.sensorText
        sensor.progressColor = ConstantsAppColors.sensorProgress
        sensor.progress = sensorAgeInHours / (10 * 24)
        sensor.countsDown = false
        state.sensor = sensor

        var dataSource = RootHomeDataSourceState()
        dataSource.title = "Dexcom G7"
        dataSource.detail = sensor.maxAge
        dataSource.detailColor = ConstantsAppColors.dataSourceText
        state.dataSource = dataSource

        state.visibility.showsMiniChart = true
        state.visibility.showsStatistics = true
        state.visibility.showsSensor = true
        state.visibility.showsDataSource = true

        state.controls.statisticsDays = 1
        state.controls.sensorButtonEnabled = true

        return state
    }
}
