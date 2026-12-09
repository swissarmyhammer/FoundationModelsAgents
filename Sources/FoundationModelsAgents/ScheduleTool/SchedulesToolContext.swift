import Foundation
import FoundationModelsExtras

/// The shared context of the operations of the `schedules` tool: the one
/// scheduler of the process, the display name of this Mac, and the folder of
/// the session that holds the tool.
public struct SchedulesToolContext: Sendable {
    /// The one scheduler of the process. It gives the registry, the id of
    /// this Mac, the clock, and the state of each schedule.
    let runner: ScheduleRunner

    /// The display name of this Mac.
    let machineName: String

    /// The folder of the session that holds the tool, or `nil`.
    let sessionFolder: URL?

    /// The registry of the schedules.
    var registry: AgentRegistry {
        runner.registry
    }

    /// The id of this Mac: the `machine` key of each schedule that this Mac
    /// fires.
    var machine: String {
        runner.machine
    }

    /// This Mac, with the display name that the host gives.
    var thisMac: ScheduleMachine {
        .makeThisMac(id: machine, name: machineName)
    }

    /// The current time of the clock of the scheduler.
    var now: Date {
        runner.clock.now
    }

    /// The writer of the schedule files of the local layers of the registry.
    var writer: ScheduleWriter {
        ScheduleWriter(localLayers: registry.localLayers)
    }
}
