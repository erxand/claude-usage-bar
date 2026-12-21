import Foundation

/// Colors for stretches of a scale, such as white from 0%, yellow from 75% and red from 90%.
/// In order, never empty, and the first one always starts at 0, so every value has a color.
public struct ColorRanges: Codable, Equatable, Sendable {
    public struct Range: Codable, Equatable, Sendable {
        public fileprivate(set) var from: Double
        /// "plain" or "#RRGGBB".
        public fileprivate(set) var color: String

        public init(from: Double, color: String) {
            self.from = from
            self.color = color
        }
    }

    public private(set) var ranges: [Range]

    public static let usage = ColorRanges([
        Range(from: 0, color: BarWidget.plainColor), Range(from: 75, color: "#FFD60A"), Range(from: 90, color: "#FF453A"),
    ])
    /// In percent of an even spend: 100 uses exactly the whole limit by the reset.
    public static let pace = ColorRanges([
        Range(from: 0, color: BarWidget.plainColor), Range(from: 110, color: "#FFD60A"), Range(from: 150, color: "#FF453A"),
    ])

    public init(_ ranges: [Range]) {
        var seen = Set<Double>()
        self.ranges = ranges
            .map { Range(from: max($0.from, 0), color: $0.color) }
            .filter { seen.insert($0.from).inserted }
            .sorted { $0.from < $1.from }
        if self.ranges.isEmpty { self.ranges = [Range(from: 0, color: BarWidget.plainColor)] }
        self.ranges[0].from = 0
    }

    /// Saved as a plain list, which is easy to write by hand.
    public init(from decoder: Decoder) throws {
        self.init(try [Range](from: decoder))
    }

    public func encode(to encoder: Encoder) throws {
        try ranges.encode(to: encoder)
    }

    public func color(at value: Double) -> String {
        (ranges.last { $0.from <= value } ?? ranges[0]).color
    }

    /// Where a range stops: at the next one, or at the end of the scale.
    public func end(of index: Int, scale: Double) -> Double {
        index + 1 < ranges.count ? ranges[index + 1].from : scale
    }

    public mutating func setColor(_ color: String, at index: Int) {
        guard ranges.indices.contains(index) else { return }
        ranges[index].color = color
    }

    /// Moves the start of a range. It stops at its neighbors, so a range never disappears by accident.
    public mutating func setStart(_ start: Double, at index: Int, scale: Double) {
        guard index > 0, ranges.indices.contains(index) else { return }
        let highest = index + 1 < ranges.count ? ranges[index + 1].from - 1 : scale
        ranges[index].from = min(max(start, ranges[index - 1].from + 1), highest)
    }

    public func canSplit(_ index: Int, scale: Double) -> Bool {
        ranges.indices.contains(index) && end(of: index, scale: scale) - ranges[index].from >= 2
    }

    /// Cuts a range in two halves of the same color, ready to give one of them another color.
    public mutating func split(_ index: Int, scale: Double) {
        guard canSplit(index, scale: scale) else { return }
        let middle = ((ranges[index].from + end(of: index, scale: scale)) / 2).rounded()
        ranges.insert(Range(from: middle, color: ranges[index].color), at: index + 1)
    }

    /// Removes a range; the one before it grows into its place. The first one gives its place to the next.
    public mutating func remove(_ index: Int) {
        guard ranges.count > 1, ranges.indices.contains(index) else { return }
        ranges.remove(at: index)
        ranges[0].from = 0
    }
}
