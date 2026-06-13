// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// Horizontal alignment for the remainder of a line.
enum AlignKind: Equatable { case right, center }

/// `${alignr (px)}` / `${alignc (px)}` — right-/center-align the rest of the line
/// within the widget width (`px` = offset from the right edge / from center;
/// default 0). The renderer positions the post-align run in a second layout pass.
struct AlignObject: LaheyObject {
    static let name = "align"
    let kind: AlignKind
    func evaluate(_ context: ObjectContext) -> ObjectValue {
        let offset = context.argument.flatMap { Double($0.trimmingCharacters(in: .whitespaces)) } ?? 0
        return .align(kind, offset)
    }
}
