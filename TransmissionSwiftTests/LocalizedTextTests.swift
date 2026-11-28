// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation
import Testing

@testable import TransmissionSwift

struct LocalizedTextTests {
    @Test("grammar agreement follows the count")
    func agreement() {
        #expect(LocalizedText.inflected("^[\(1) file](inflect: true) selected") == "1 file selected")
        #expect(LocalizedText.inflected("^[\(2) file](inflect: true) selected") == "2 files selected")
    }
}
