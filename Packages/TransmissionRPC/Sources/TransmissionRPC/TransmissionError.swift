// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at https://mozilla.org/MPL/2.0/.

import Foundation

/// Carries no user-facing copy. The app target supplies the localised
/// message (see `ErrorDisplay.swift`); associated strings are daemon data or
/// diagnostics, never sentences to show as they are.
public enum TransmissionError: Error, Sendable, Equatable {
    /// HTTP 401 — wrong or missing Basic-auth credentials.
    case unauthorized
    /// Transport-level failure (connection refused, timeout, DNS, …).
    case network(URLError)
    /// The response body could not be decoded as the expected JSON shape.
    case decoding(String)
    /// The daemon answered but reported failure — a non-`success` `result`
    /// string.
    case serverError(String)
    /// Still 409 after adopting the fresh session ID. Usually transient, e.g.
    /// a daemon restarting between the two requests.
    case sessionConflict
    /// The daemon broke the protocol, e.g. a 409 without a session ID or a
    /// non-HTTP response. `detail` is a diagnostic for logs and bug reports.
    case invalidResponse(detail: String)
    /// A non-success HTTP status. `body` is for logs and diagnostics; the
    /// localised message never includes it (proxies and login pages answer
    /// with HTML that is useless in a banner).
    case http(status: Int, body: String)
    /// `torrent-add` returned a `torrent-duplicate` result — the torrent is
    /// already present on the daemon. The associated value is the torrent name.
    case torrentDuplicate(name: String)
}
