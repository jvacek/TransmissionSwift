// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

@testable import TransmissionSwift

struct PluralSelectionTests {
    @Test("the catalog supplies the singular for a count")
    func singular() {
        #expect(String(localized: .Sheets.setLocationSubtitle(count: 1)) == "1 torrent selected")
        #expect(String(localized: .Sheets.setLocationSubtitle(count: 3)) == "3 torrents selected")
    }

    @Test("each count in a two-count line pluralises on its own")
    func twoCounts() {
        #expect(
            String(localized: .Sheets.setLocationSubtitleMixed(torrents: 1, folders: 1))
                == "1 torrent selected · in 1 different folder")
        #expect(
            String(localized: .Sheets.setLocationSubtitleMixed(torrents: 3, folders: 5))
                == "3 torrents selected · in 5 different folders")
    }

    @Test("a count that drives a substitution keeps the other count intact")
    func twoCountsOnePlural() {
        #expect(String(localized: .Inspector.generalProgressPieceCount(have: 1, total: 1)) == "1 of 1 piece")
        #expect(String(localized: .Inspector.generalProgressPieceCount(have: 450, total: 800)) == "450 of 800 pieces")
    }
}
