// Heart rate of one workout: average, highest and a short graph.
// Pure, checked by tool/watch_logic_selftest.sh.
import Foundation

struct HeartSummary: Equatable {
    let average: Int
    let highest: Int
    /// `[second since start, bpm]`, at most `maxPoints` long.
    let samples: [[Int]]

    var json: WatchJSON { ["average": average, "highest": highest, "samples": samples] }

    /// Nil when there is not a single reading: an empty graph or a 0 bpm would
    /// be worse than showing nothing.
    static func make(_ raw: [[Int]], maxPoints: Int = 120) -> HeartSummary? {
        let readings = raw.filter { $0.count == 2 && $0[1] > 0 }.sorted { $0[0] < $1[0] }
        guard let highest = readings.map({ $0[1] }).max(), maxPoints > 0 else { return nil }
        let total = readings.reduce(0) { $0 + $1[1] }
        return HeartSummary(
            average: Int((Double(total) / Double(readings.count)).rounded()),
            highest: highest,
            samples: shortened(readings, to: maxPoints, keeping: highest))
    }

    /// Averages equal slices; the slice holding the highest reading keeps it.
    private static func shortened(_ readings: [[Int]], to points: Int, keeping highest: Int) -> [[Int]] {
        guard readings.count > points else { return readings }
        return (0..<points).map { slice in
            let from = slice * readings.count / points
            let part = readings[from..<(slice + 1) * readings.count / points]
            if let peak = part.first(where: { $0[1] == highest }) { return peak }
            let bpm = part.reduce(0) { $0 + $1[1] } / part.count
            return [part[part.startIndex][0], bpm]
        }
    }
}

/// Readings kept while the workout runs, so they survive the app being closed.
enum HeartLog {
    static let interval = 5

    /// One reading per `interval` seconds; 0 bpm and earlier times are ignored.
    static func append(_ log: [[Int]], second: Int, bpm: Int) -> [[Int]] {
        guard bpm > 0, second >= 0 else { return log }
        if let last = log.last, last.count == 2, second < last[0] + interval { return log }
        return log + [[second, bpm]]
    }
}
