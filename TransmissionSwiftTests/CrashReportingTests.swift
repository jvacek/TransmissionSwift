// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import AppKit
import Foundation
import Sentry
import Testing
import TransmissionCore

@testable import TransmissionSwift

/// The first-run splash decides "shown yet?" by the *presence* of a defaults
/// key, not its value (`sendCrashReports` defaults to false and can't tell
/// "not asked" from "declined"). Guard that contract, and that the answer the
/// splash records is the same key the settings toggle reads.
///
/// Serialized: it mutates `UserDefaults.standard`, so it must not race the
/// other app tests (or itself) while the keys are briefly shifted.
@Suite(.serialized)
struct CrashReportingTests {
    @Test func consentRoundTripPersistsChoice() {
        let defaults = UserDefaults.standard
        let savedConsent = defaults.object(forKey: CrashReporting.consentKey)
        let savedChoice = defaults.object(forKey: CrashReporting.preferenceKey)
        defer {
            restore(defaults, key: CrashReporting.consentKey, value: savedConsent)
            restore(defaults, key: CrashReporting.preferenceKey, value: savedChoice)
        }

        defaults.removeObject(forKey: CrashReporting.consentKey)
        #expect(CrashReporting.needsConsent)

        CrashReporting.setConsent(enabled: true)
        #expect(!CrashReporting.needsConsent)
        #expect(defaults.bool(forKey: CrashReporting.preferenceKey))

        // Declining also records the answer, so the splash never reappears.
        CrashReporting.setConsent(enabled: false)
        #expect(!CrashReporting.needsConsent)
        #expect(!defaults.bool(forKey: CrashReporting.preferenceKey))
    }

    /// Sentry groups events by release and environment, so both must carry the
    /// full version and a build-config tag rather than a bare build number.
    @Test func releaseNameAndEnvironmentTagTheBuild() throws {
        let release = try #require(CrashReporting.releaseName)
        #expect(release.contains("+"), "Expected version+build, got \(release)")
        #expect(CrashReporting.environment == "debug")
    }

    /// The context is the only place a hang's environment is visible, so the
    /// mach calls behind it must return real numbers rather than defaults.
    @Test func loadSampleReadsRealNumbers() throws {
        let metrics = try #require(ProcessMetrics.sample())
        #expect(metrics.cpuSeconds >= 0)
        #expect(metrics.memoryUsedPercent > 0 && metrics.memoryUsedPercent <= 100)
        #expect(metrics.compressedBytes >= 0)
        #expect(metrics.loadAverage1m >= 0)
    }

    /// CPU time must include threads that are still running. The mach basic
    /// info counted finished threads only, so a hung main thread read as 0%.
    @Test func cpuSecondsCountLiveThreads() throws {
        let before = try #require(ProcessMetrics.sample())
        let deadline = Date().addingTimeInterval(0.3)
        var spin = 0
        while Date() < deadline { spin &+= 1 }
        let after = try #require(ProcessMetrics.sample())
        #expect(spin > 0)
        #expect(after.cpuSeconds - before.cpuSeconds >= 0.1)
    }

    /// The event context is a flat dictionary of scalars, and every key is one
    /// the hang triage relies on. A string or nested value here would be a PII
    /// leak vector, so keep the shape pinned.
    @Test func loadContextIsFlatScalars() {
        let load = RuntimeLoad(
            torrents: 120, cpuPercent: 3.44, memoryUsedPercent: 61.5, compressedMB: 812.3,
            loadAverage1m: 1.237, refreshInterval: 15, incrementalInterval: 1,
            isActive: true, windowVisible: false)
        let context = load.context

        #expect(context["torrents"] as? Int == 120)
        #expect(context["cpu_percent"] as? Double == 3.4)
        #expect(context["memory_used_percent"] as? Double == 61.5)
        #expect(context["compressed_mb"] as? Double == 812.3)
        #expect(context["load_average_1m"] as? Double == 1.24)
        #expect(context["poll_refresh_s"] as? Double == 15)
        #expect(context["poll_incremental_s"] as? Double == 1)
        #expect(context["app_active"] as? Bool == true)
        #expect(context["window_visible"] as? Bool == false)
        #expect(context.values.allSatisfy { $0 is Int || $0 is Double || $0 is Bool })
        #expect(load.tags == ["app_active": "true", "window_visible": "false"])
    }

    /// Request URLs carry the daemon address and tracker hosts, which the
    /// privacy statement says are never sent. The SDK defaults these on.
    @Test func optionsNeverCaptureRequestURLs() {
        let options = Options()
        CrashReporting.configure(options)
        #expect(!options.enableNetworkBreadcrumbs)
        #expect(!options.enableNetworkTracking)
        #expect(!options.enableCaptureFailedRequests)
        #expect(!options.sendDefaultPii)
    }

    @Test func launchLayoutContextReportsFramesAndColumns() throws {
        let name = "CrashReportingTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(false, forKey: PreferenceKeys.inspectorVisible)
        defaults.set(322.0, forKey: PreferenceKeys.inspectorWidth)

        let context = WindowLayoutRecorder.launchContext(
            savedFrame: "306 148 904 652 0 0 1512 949", repairedFrame: nil,
            screens: [CGRect(x: 0, y: 0, width: 1512, height: 949)], defaults: defaults)

        #expect(context["saved_frame"] as? String == "306 148 904 652 0 0 1512 949")
        #expect(context["repaired_frame"] as? String == "none")
        #expect(context["displays"] as? String == "0 0 1512 949")
        #expect(context["sidebar_visible"] as? Bool == true)
        #expect(context["inspector_visible"] as? Bool == false)
        #expect(context["inspector_width"] as? Double == 322)
    }

    @Test @MainActor func windowLayoutListsColumnWidths() throws {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 300), styleMask: [],
            backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let split = NSSplitView(frame: NSRect(x: 0, y: 0, width: 600, height: 300))
        split.isVertical = true
        split.addArrangedSubview(NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 300)))
        split.addArrangedSubview(NSView(frame: NSRect(x: 0, y: 0, width: 390, height: 300)))
        window.contentView?.addSubview(split)

        let layout = WindowLayoutRecorder.layout(of: window)
        #expect(layout["frame"]?.hasSuffix("600 300") == true)
        let columns = try #require(layout["columns"])
        #expect(columns.split(separator: " ").count == 2)
    }

    private func restore(_ defaults: UserDefaults, key: String, value: Any?) {
        if let value {
            defaults.set(value, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}
