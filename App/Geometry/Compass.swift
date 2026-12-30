import Foundation

enum Compass {
    private static let names = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]

    static func direction(_ degrees: Double?) -> String? {
        guard let degrees else { return nil }
        let index = Int(sf_octant(degrees))
        return names.indices.contains(index) ? names[index] : nil
    }
}

/// An independent worksheet. Neither its inputs nor its output enter a home.
struct LineDemo {
    struct Point: Equatable {
        let x: Double
        let y: Double
    }

    enum Outcome: Equatable {
        case incomplete
        case invalidCoordinate
        case invalidError
        case tooShort
        case parallel
        case coincident
        case nearParallel
        case uncertain
        case candidate(point: Point, maxShift: Double?)
    }

    var coordinates = Array(repeating: "", count: 8)
    var radius = ""

    private static func decimal(_ text: String) -> Double? {
        let value = text.replacingOccurrences(of: "−", with: "-")
        guard value.allSatisfy({ "0123456789.+-".contains($0) }),
              let number = Double(value), number.isFinite else { return nil }
        return number
    }

    var points: [Point] {
        let numbers = coordinates.compactMap {
            Self.decimal($0.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        guard numbers.count == 8, numbers.allSatisfy({ abs($0) <= SF_COORDINATE_LIMIT_M })
        else { return [] }
        return stride(from: 0, to: 8, by: 2).map {
            Point(x: numbers[$0], y: numbers[$0 + 1])
        }
    }

    var outcome: Outcome {
        guard coordinates.count == 8,
              !coordinates.contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        else { return .incomplete }
        let input = points.map { SFPoint(x: $0.x, y: $0.y) }
        guard input.count == 4 else { return .invalidCoordinate }

        let field = radius.trimmingCharacters(in: .whitespacesAndNewlines)
        let error: Double
        if field.isEmpty {
            error = 0
        } else {
            guard let value = Self.decimal(field),
                  (SF_MIN_ERROR_M...SF_COORDINATE_LIMIT_M).contains(value)
            else { return .invalidError }
            error = value
        }

        let result = sf_intersect(input[0], input[1], input[2], input[3], error)
        switch Int(result.status) {
        case Int(SF_INTERSECTION_OK):
            let point = Point(x: result.point.x, y: result.point.y)
            return .candidate(point: point, maxShift: field.isEmpty ? nil : result.maxShift)
        case Int(SF_INTERSECTION_SHORT): return .tooShort
        case Int(SF_INTERSECTION_PARALLEL): return .parallel
        case Int(SF_INTERSECTION_COINCIDENT): return .coincident
        case Int(SF_INTERSECTION_NEAR_PARALLEL): return .nearParallel
        case Int(SF_INTERSECTION_UNCERTAIN): return .uncertain
        default: return .invalidCoordinate
        }
    }
}
