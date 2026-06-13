// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Darwin

/// One logged-in session as recorded by a `USER_PROCESS` utmpx entry.
struct UserSession {
    /// `ut_user` — login name.
    let name: String
    /// `ut_line` — controlling tty / console (e.g. `ttys000`, `console`).
    let line: String
    /// `ut_tv.tv_sec` — login instant, epoch seconds. users.cc:78 `log_in = usr->ut_time`.
    let loginTime: time_t
}

/// Logged-in user sessions via `getutxent()` from POSIX utmpx.h (macOS SDK confirmed).
/// Refreshed each update interval.
///
/// NOTE: modern macOS launchd GUI sessions may not write utmpx records. Results
/// are reliable for Terminal.app / SSH sessions; pure GUI-only logins may not appear.
/// This matches the known macOS behaviour documented in parity-matrix §active-user-sessions.
final class UserSessionSource: DataSource {
    let id = "user_session"

    private(set) var sessions: [UserSession] = []

    /// Login names of all sessions, in utmpx order. Backs `${user_names}`/`${user_number}`.
    var names: [String] { sessions.map(\.name) }

    func refresh() {
        var collected: [UserSession] = []
        setutxent()
        while let entry = getutxent() {
            // USER_PROCESS = 7 per utmpx.h; ut_type is Int16 in Swift bindings.
            guard entry.pointee.ut_type == Int16(USER_PROCESS) else { continue }
            let name = withUnsafeBytes(of: entry.pointee.ut_user) {
                String(cString: $0.baseAddress!.assumingMemoryBound(to: CChar.self))
            }
            let line = withUnsafeBytes(of: entry.pointee.ut_line) {
                String(cString: $0.baseAddress!.assumingMemoryBound(to: CChar.self))
            }
            let loginTime = time_t(entry.pointee.ut_tv.tv_sec)
            if !name.isEmpty {
                collected.append(UserSession(name: name, line: line, loginTime: loginTime))
            }
        }
        endutxent()
        sessions = collected
    }
}
