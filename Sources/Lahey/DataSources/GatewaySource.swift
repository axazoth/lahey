// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation
import SystemConfiguration

/// Default-gateway information via SystemConfiguration SCDynamicStore.
/// Reads "State:/Network/Global/IPv4" which contains the "Router" (gateway IP)
/// and "PrimaryInterface" keys when a default route is present.
///
/// No darwin.mm equivalent — Conky's gateway functions live in linux.h/linux.cc.
/// The SCDynamicStore approach is the idiomatic macOS-native implementation.
final class GatewaySource: DataSource {
    let id = "gateway"

    private(set) var gatewayIP: String = ""
    private(set) var gatewayInterface: String = ""

    private let store: SCDynamicStore?

    init() {
        store = SCDynamicStoreCreate(nil, "lahey" as CFString, nil, nil)
        refresh()
    }

    func refresh() {
        gatewayIP = ""
        gatewayInterface = ""
        guard let store,
              let raw = SCDynamicStoreCopyValue(store, "State:/Network/Global/IPv4" as CFString),
              let dict = raw as? NSDictionary else { return }
        gatewayIP        = dict["Router"] as? String ?? ""
        gatewayInterface = dict["PrimaryInterface"] as? String ?? ""
    }
}
