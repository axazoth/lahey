// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Steven Berstler <axazoth@gmail.com>
import Foundation

/// A native source of system statistics, refreshed once per `UpdateLoop` tick.
/// The Swift analog of XRG's "data miners" (`../XRG/Data Miners/`) and the data
/// half of Conky's text objects.
///
/// Implementations use native macOS APIs only — `sysctl`, `host_statistics64`,
/// IOKit, Mach, Network.framework — never XQuartz and (where a native API
/// exists) never shelling out to a CLI. Keeping refresh cheap matters for the
/// lightweight budget (`docs/decisions/0001-impl-strategy.md`).
protocol DataSource: AnyObject {
    /// Stable identifier (e.g. "cpu", "memory", "network").
    var id: String { get }

    /// Pull fresh values. Called on the update tick. Must be cheap and non-blocking.
    func refresh()
}

/// Registry of the data sources an instance has activated (based on which
/// objects the config actually references — no point mining CPU if nothing
/// displays it). SCAFFOLD: container only.
final class DataSourceRegistry {
    private(set) var sources: [String: DataSource] = [:]

    func add(_ source: DataSource) { sources[source.id] = source }
    func refreshAll() { for source in sources.values { source.refresh() } }
}

// SCAFFOLD: concrete miners (CPUMiner, MemoryMiner, NetworkMiner, DiskMiner,
// BatteryMiner, ThermalMiner, GPUMiner, ProcessMiner, ...) are added per the
// parity matrix in `docs/port-map.md`, using XRG's miners as the reference
// implementation for the underlying native API calls.
