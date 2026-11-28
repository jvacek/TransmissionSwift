// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// Localises text that needs automatic grammar agreement, for call sites that
/// must return a `String`. SwiftUI's `Text` applies the same agreement itself.
///
///     LocalizedText.inflected("^[\(count) torrent](inflect: true) selected")
///
/// The count stays a normal interpolation, so a String Catalog can supply
/// plural variants for languages that don't support English agreement.
public enum LocalizedText {
    public static func inflected(_ value: String.LocalizationValue) -> String {
        String(AttributedString(localized: value).characters)
    }
}
