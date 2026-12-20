import Foundation

/// A result computed on this iPhone from what was typed. Nothing is sent anywhere.
struct InstantAnswer: Equatable {
    /// The words shown in the suggestion row, such as "135" or "340.19 g".
    let text: String

    /// Math and everyday unit conversions. Ordinary searches return nil.
    static func parse(_ raw: String) -> InstantAnswer? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let value = percentOf(trimmed) {
            return InstantAnswer(text: format(value))
        }
        if let converted = convert(trimmed) {
            return InstantAnswer(text: converted)
        }
        if let value = math(trimmed) {
            return InstantAnswer(text: format(value))
        }
        return nil
    }

    /// "15% of 80" is 12.
    private static func percentOf(_ raw: String) -> Double? {
        let folded = raw.lowercased().replacingOccurrences(of: " ", with: "")
        guard let of = folded.range(of: "%of") else { return nil }
        let left = String(folded[..<of.lowerBound])
        let right = String(folded[of.upperBound...])
        guard let part = Double(left), let whole = Double(right) else { return nil }
        return part / 100 * whole
    }

    private static func math(_ raw: String) -> Double? {
        var source = raw.lowercased().replacingOccurrences(of: " ", with: "")
        source = source.replacingOccurrences(of: "x", with: "*").replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "÷", with: "/")
        guard source.contains(where: { "+-*/".contains($0) }) else { return nil }
        guard source.allSatisfy({ $0.isNumber || ".-+*/%()".contains($0) }) else { return nil }
        var parser = MathParser(source)
        guard let value = parser.parseExpression(), parser.isFinished, value.isFinite else { return nil }
        return value
    }

    private static func convert(_ raw: String) -> String? {
        let folded = raw.lowercased()
        guard let range = folded.range(of: " to ") else { return nil }
        let left = folded[..<range.lowerBound].trimmingCharacters(in: .whitespaces)
        let right = folded[range.upperBound...].trimmingCharacters(in: .whitespaces)
        guard let (amount, fromName) = splitAmount(String(left)),
              let from = UnitTable.find(fromName),
              let to = UnitTable.find(right),
              from.dimension == to.dimension else { return nil }
        let base = from.toBase(amount)
        let result = to.fromBase(base)
        guard result.isFinite else { return nil }
        return "\(format(result)) \(to.label)"
    }

    private static func splitAmount(_ text: String) -> (Double, String)? {
        let cleaned = text.replacingOccurrences(of: " ", with: "")
        var index = cleaned.startIndex
        if index < cleaned.endIndex, cleaned[index] == "-" { index = cleaned.index(after: index) }
        var sawDigit = false
        var sawDot = false
        while index < cleaned.endIndex {
            let ch = cleaned[index]
            if ch.isNumber { sawDigit = true }
            else if ch == ".", !sawDot { sawDot = true }
            else { break }
            index = cleaned.index(after: index)
        }
        guard sawDigit, let amount = Double(cleaned[..<index]) else { return nil }
        let unit = String(cleaned[index...]).trimmingCharacters(in: .whitespaces)
        guard !unit.isEmpty else { return nil }
        return (amount, unit)
    }

    static func format(_ value: Double) -> String {
        let magnitude = abs(value)
        let digits = magnitude >= 1 || magnitude == 0 ? 2 : 4
        var text = String(format: "%.\(digits)f", value)
        while text.contains("."), text.hasSuffix("0") || text.hasSuffix(".") {
            text.removeLast()
        }
        return text
    }
}

/// A tiny expression reader. It only understands numbers and + - * / % ( ).
private struct MathParser {
    let characters: [Character]
    var index = 0

    init(_ source: String) { characters = Array(source) }

    var isFinished: Bool { index >= characters.count }

    mutating func parseExpression() -> Double? {
        guard var value = parseTerm() else { return nil }
        while let op = peek(), op == "+" || op == "-" {
            index += 1
            guard let next = parseTerm() else { return nil }
            if op == "+" { value += next } else { value -= next }
        }
        return value
    }

    mutating func parseTerm() -> Double? {
        guard var value = parseFactor() else { return nil }
        while let op = peek(), op == "*" || op == "/" || op == "%" {
            index += 1
            guard let next = parseFactor() else { return nil }
            if op == "*" { value *= next }
            else if op == "/" {
                guard next != 0 else { return nil }
                value /= next
            } else {
                guard next != 0 else { return nil }
                value = value.truncatingRemainder(dividingBy: next)
            }
        }
        return value
    }

    mutating func parseFactor() -> Double? {
        if peek() == "+" { index += 1; return parseFactor() }
        if peek() == "-" {
            index += 1
            guard let value = parseFactor() else { return nil }
            return -value
        }
        if peek() == "(" {
            index += 1
            guard let value = parseExpression(), peek() == ")" else { return nil }
            index += 1
            return applyPercent(value)
        }
        return parseNumber()
    }

    mutating func parseNumber() -> Double? {
        let start = index
        var sawDigit = false
        var sawDot = false
        while index < characters.count {
            let ch = characters[index]
            if ch.isNumber { sawDigit = true }
            else if ch == ".", !sawDot { sawDot = true }
            else { break }
            index += 1
        }
        guard sawDigit, let value = Double(String(characters[start..<index])) else { return nil }
        return applyPercent(value)
    }

    mutating func applyPercent(_ value: Double) -> Double {
        if peek() == "%" {
            index += 1
            return value / 100
        }
        return value
    }

    func peek() -> Character? {
        index < characters.count ? characters[index] : nil
    }
}

private struct UnitSpec {
    let dimension: String
    let label: String
    let names: [String]
    let toBase: (Double) -> Double
    let fromBase: (Double) -> Double
}

private enum UnitTable {
    static func find(_ raw: String) -> UnitSpec? {
        let name = raw.lowercased().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "°", with: "")
        return specs.first { $0.names.contains(name) }
    }

    private static func linear(_ dimension: String, _ label: String, _ names: [String], _ factor: Double) -> UnitSpec {
        UnitSpec(dimension: dimension, label: label, names: names, toBase: { $0 * factor }, fromBase: { $0 / factor })
    }

    private static let specs: [UnitSpec] = [
        linear("length", "mm", ["mm", "millimeter", "millimeters"], 0.001),
        linear("length", "cm", ["cm", "centimeter", "centimeters"], 0.01),
        linear("length", "m", ["m", "meter", "meters"], 1),
        linear("length", "km", ["km", "kilometer", "kilometers"], 1000),
        linear("length", "in", ["in", "inch", "inches"], 0.0254),
        linear("length", "ft", ["ft", "foot", "feet"], 0.3048),
        linear("length", "yd", ["yd", "yard", "yards"], 0.9144),
        linear("length", "mi", ["mi", "mile", "miles"], 1609.344),

        linear("mass", "mg", ["mg", "milligram", "milligrams"], 0.001),
        linear("mass", "g", ["g", "gram", "grams"], 1),
        linear("mass", "kg", ["kg", "kilogram", "kilograms"], 1000),
        linear("mass", "oz", ["oz", "ounce", "ounces"], 28.349523125),
        linear("mass", "lb", ["lb", "lbs", "pound", "pounds"], 453.59237),

        linear("volume", "ml", ["ml", "milliliter", "milliliters"], 1),
        linear("volume", "L", ["l", "liter", "liters"], 1000),
        linear("volume", "tsp", ["tsp", "teaspoon", "teaspoons"], 4.92892159375),
        linear("volume", "tbsp", ["tbsp", "tablespoon", "tablespoons"], 14.78676478125),
        linear("volume", "cup", ["cup", "cups"], 236.5882365),
        linear("volume", "fl oz", ["floz", "floz."], 29.5735295625),
        linear("volume", "gal", ["gal", "gallon", "gallons"], 3785.411784),

        UnitSpec(dimension: "temp", label: "°C", names: ["c", "celsius"], toBase: { $0 }, fromBase: { $0 }),
        UnitSpec(dimension: "temp", label: "°F", names: ["f", "fahrenheit"], toBase: { ($0 - 32) * 5 / 9 }, fromBase: { $0 * 9 / 5 + 32 }),
        UnitSpec(dimension: "temp", label: "K", names: ["k", "kelvin"], toBase: { $0 - 273.15 }, fromBase: { $0 + 273.15 }),

        linear("speed", "mph", ["mph"], 0.44704),
        linear("speed", "km/h", ["kph", "kmh", "km/h"], 1000.0 / 3600),
        linear("speed", "m/s", ["mps", "m/s"], 1),

        linear("data", "B", ["b", "byte", "bytes"], 1),
        linear("data", "KB", ["kb", "kilobyte", "kilobytes"], 1000),
        linear("data", "MB", ["mb", "megabyte", "megabytes"], 1_000_000),
        linear("data", "GB", ["gb", "gigabyte", "gigabytes"], 1_000_000_000),
        linear("data", "TB", ["tb", "terabyte", "terabytes"], 1_000_000_000_000)
    ]
}
