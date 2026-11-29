// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import SwiftUI

struct AboutView: View {
    private let appVersion =
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        ?? String(localized: .App.aboutUnknownValue)
    private let buildNumber =
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? String(localized: .App.aboutUnknownValue)

    var body: some View {
        VStack(spacing: 16) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)

            Text(verbatim: "TransmissionSwift")
                .font(.title2)
                .fontWeight(.medium)

            Text(.App.aboutVersion(version: appVersion, build: buildNumber))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Link(destination: URL(string: "https://github.com/jvacek/TransmissionSwift")!) {
                Text(verbatim: "github.com/jvacek/TransmissionSwift")
            }
            .font(.subheadline)

            Divider()
                .frame(width: 240)

            Text(
                .App.aboutTagline
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 260)
        }
        .padding(20)
        .frame(width: 300)
    }
}
