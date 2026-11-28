// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

@testable import TransmissionSwift

struct PluralSelectionTests {
    @Test("the catalog supplies the singular for a count")
    func singular() {
        #expect(String(localized: "\(1) torrents selected") == "1 torrent selected")
        #expect(String(localized: "\(3) torrents selected") == "3 torrents selected")
    }

    @Test("each count in a two-count line pluralises on its own")
    func twoCounts() {
        // The separator lives in code; the two facts are separate entries.
        let mixed = {
            [
                String(localized: "\(1) torrents selected"),
                String(localized: "in \(1) different folders"),
            ].joined(separator: " · ")
        }
        #expect(mixed() == "1 torrent selected · in 1 different folder")

        let many = {
            [
                String(localized: "\(3) torrents selected"),
                String(localized: "in \(5) different folders"),
            ].joined(separator: " · ")
        }
        #expect(many() == "3 torrents selected · in 5 different folders")
    }

    @Test("a count that drives a substitution keeps the other count intact")
    func twoCountsOnePlural() {
        #expect(String(localized: "\(1) of \(1) pieces") == "1 of 1 piece")
        #expect(String(localized: "\(450) of \(800) pieces") == "450 of 800 pieces")
    }
}
