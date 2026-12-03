/// The parsed arguments of `verify-menubar`.
struct Options {
    var help = false
    var allDisplays = false
    var filletRadius = 28.0
    var menuBarHeight: Double?
    var out: String?
    var image: String?
    var scale: Double?
    var island: ClosedRange<Double>?

    /// Parses arguments.
    ///
    /// When an option repeats, the last one wins, so a wrapper can pass
    /// defaults first.
    init(_ arguments: [String]) throws(CommandError) {
        var remaining = arguments[...]
        while let argument = remaining.popFirst() {
            try apply(argument, values: &remaining)
        }
        if image == nil, scale != nil || island != nil {
            throw CommandError("--scale and --island work with --image only")
        }
        if image != nil, allDisplays {
            throw CommandError("--all does not work with --image")
        }
        if image != nil, menuBarHeight == nil {
            throw CommandError("--image needs --menu-bar-height")
        }
    }

    private mutating func apply(_ argument: String, values: inout ArraySlice<String>) throws(CommandError) {
        switch argument {
        case "-h", "--help": help = true
        case "--all": allDisplays = true
        case "--fillet-radius": filletRadius = try Self.points(argument, values: &values, allowZero: true)
        case "--menu-bar-height": menuBarHeight = try Self.points(argument, values: &values, allowZero: false)
        case "--scale": scale = try Self.points(argument, values: &values, allowZero: false)
        case "--island": island = try Self.island(Self.value(argument, values: &values))
        case "--out": out = try Self.value(argument, values: &values)
        case "--image": image = try Self.value(argument, values: &values)
        default: throw CommandError("unknown argument '\(argument)'")
        }
    }

    private static func value(_ option: String, values: inout ArraySlice<String>) throws(CommandError) -> String {
        guard let value = values.popFirst() else {
            throw CommandError("\(option) needs a value")
        }
        return value
    }

    private static func points(
        _ option: String,
        values: inout ArraySlice<String>,
        allowZero: Bool
    ) throws(CommandError) -> Double {
        let text = try value(option, values: &values)
        guard let number = Double(text), number.isFinite, number > 0 || (allowZero && number == 0) else {
            throw CommandError("\(option) needs a \(allowZero ? "non-negative" : "positive") number, not '\(text)'")
        }
        return number
    }

    /// Parses `MIN-MAX`, two non-negative numbers with MIN below MAX.
    private static func island(_ text: String) throws(CommandError) -> ClosedRange<Double> {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false).map { Double($0) }
        guard parts.count == 2, let low = parts[0], let high = parts[1], low.isFinite, high.isFinite, low < high
        else {
            throw CommandError("--island needs MIN-MAX in points with MIN below MAX, not '\(text)'")
        }
        return low...high
    }
}
