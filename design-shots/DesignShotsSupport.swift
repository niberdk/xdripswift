//
//  DesignShotsSupport.swift
//  xdripTests
//
//  Design-shots harness: shared demo data and a tiny renderer that hosts a SwiftUI view in a real
//  UIWindow inside the simulator and writes a PNG. Demo values only, never real glucose data.
//  This file is added to the xdripTests target by design-shots/patch_project.py (CI only).
//

import Foundation
import SwiftUI
import UIKit
import XCTest
@testable import xdrip

// MARK: - Demo glucose

enum DesignShotsDemo {

    /// mg/dL per mmol/L, same factor the app uses
    static let mgDlPerMmol = 18.0182

    private static func bump(_ hoursAgo: Double, center: Double, width: Double, height: Double) -> Double {
        let x = (hoursAgo - center) / width
        return height * exp(-0.5 * x * x)
    }

    /// Demo glucose in mmol/L. Now = 6.4 and the previous reading (5 min earlier) = 6.27, so the
    /// delta reads +0.1. The last 3 hours stay between 5.8 and 7.0. Four highs above 10 and one dip
    /// to about 3.5 sit further back in the 24 hour window.
    static func mmol(minutesAgo: Double) -> Double {
        let hoursAgo = minutesAgo / 60
        var value = 6.4 - 0.6 * sin(minutesAgo * 0.045)
        value += bump(hoursAgo, center: 5.6, width: 0.7, height: 4.4)
        value += bump(hoursAgo, center: 9.4, width: 0.9, height: 4.7)
        value += bump(hoursAgo, center: 14.8, width: 0.8, height: 4.6)
        value += bump(hoursAgo, center: 21.6, width: 0.7, height: 4.5)
        value += bump(hoursAgo, center: 18.0, width: 0.45, height: -3.5)
        return value
    }

    static func mgdl(minutesAgo: Double) -> Double {
        (mmol(minutesAgo: minutesAgo) * mgDlPerMmol).rounded()
    }

    /// Minutes ago for every 5 minute sample in the last `hours` hours, newest first.
    static func sampleMinutes(hours: Double) -> [Double] {
        stride(from: 0.0, through: hours * 60, by: 5.0).map { $0 }
    }
}

// MARK: - Renderer

@MainActor
enum DesignShotsRenderer {

    static var outputDirectory: URL {
        let path = ProcessInfo.processInfo.environment["DESIGN_SHOTS_DIR"] ?? "/tmp/design-shots"
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    /// Prints and appends to `<output dir>/../design-shots-log.txt` (kept out of the PNG folder).
    static func log(_ message: String) {
        print("[design-shots] " + message)
        let url = outputDirectory.deletingLastPathComponent().appendingPathComponent("design-shots-log.txt")
        let line = Data((message + "\n").utf8)
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(line)
            try? handle.close()
        } else {
            try? line.write(to: url)
        }
    }

    private static var windowScene: UIWindowScene? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    }

    /// Full-screen size of the simulator the tests run on (393x852 on an iPhone 16).
    static var screenSize: CGSize {
        windowScene?.screen.bounds.size ?? UIScreen.main.bounds.size
    }

    /// Lets the main run loop work (Core Data loads, SwiftUI updates, animations) for a while.
    static func pump(_ seconds: TimeInterval) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
        }
    }

    /// Hosts `content` in a window of `size`, waits `settle` seconds, then writes `<name>.png`.
    @discardableResult
    static func capture<Content: View>(
        _ content: Content,
        size: CGSize,
        scale: CGFloat = 3,
        settle: TimeInterval,
        name: String
    ) throws -> UIImage {
        // The app may still be connecting its scene right after launch.
        var waited = 0.0
        while windowScene == nil && waited < 10 {
            pump(0.25)
            waited += 0.25
        }

        let window: UIWindow
        if let scene = windowScene {
            window = UIWindow(windowScene: scene)
        } else {
            window = UIWindow(frame: CGRect(origin: .zero, size: size))
        }
        window.frame = CGRect(origin: .zero, size: size)
        window.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.alert.rawValue + 1)
        window.backgroundColor = .black
        window.overrideUserInterfaceStyle = .dark

        let host = UIHostingController(rootView: content)
        host.view.backgroundColor = .black
        window.rootViewController = host
        window.makeKeyAndVisible()
        window.layoutIfNeeded()

        pump(settle)
        window.layoutIfNeeded()

        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        var drewHierarchy = false
        let image = renderer.image { _ in
            drewHierarchy = window.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: true)
        }
        log("\(name): drawHierarchy=\(drewHierarchy) size=\(size) scale=\(scale) image=\(image.size)")

        window.isHidden = true
        window.rootViewController = nil

        guard let data = image.pngData() else {
            throw NSError(domain: "DesignShots", code: 1, userInfo: [NSLocalizedDescriptionKey: "No PNG data for \(name)"])
        }
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let url = outputDirectory.appendingPathComponent(name + ".png")
        try data.write(to: url, options: .atomic)
        log("wrote \(url.path) (\(data.count) bytes)")
        return image
    }
}

// MARK: - Attachments

extension XCTestCase {
    /// Keeps the image inside the .xcresult bundle too, as a second route to the pictures.
    func attachShot(_ image: UIImage, name: String) {
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
