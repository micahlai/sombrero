import CoreImage

struct PhotoColor: Codable, Equatable {
    var red: Double
    var green: Double
    var blue: Double

    static let black = Self(red: 0, green: 0, blue: 0)
    static let white = Self(red: 1, green: 1, blue: 1)

    init(red: Double, green: Double, blue: Double) {
        self.red = red; self.green = green; self.blue = blue
    }

    init(hue: Double, saturation: Double, value: Double) {
        let hue = (hue - floor(hue)) * 6
        func component(_ offset: Double) -> Double {
            let phase = (hue + offset).truncatingRemainder(dividingBy: 6)
            return value * (1 - saturation * max(0, min(phase, 4 - phase, 1)))
        }
        self.init(red: component(5), green: component(3), blue: component(1))
    }

    func mix(_ other: Self, amount: Double) -> Self {
        Self(red: red + (other.red - red) * amount,
             green: green + (other.green - green) * amount,
             blue: blue + (other.blue - blue) * amount)
    }

    // Display-referred sRGB components with Rec.709 luma coefficients.
    var luma: Double { 0.2126 * red + 0.7152 * green + 0.0722 * blue }
    var isValid: Bool { [red, green, blue].allSatisfy { (0...1).contains($0) } }
}

extension Double {
    var unit: Double { min(1, max(0, self)) }
}

struct GradeCurve: Codable, Equatable {
    var points = [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1)]

    func value(at input: Double) -> Double {
        guard let index = points.firstIndex(where: { $0.x >= input }), index > 0 else {
            return input <= 0 ? points[0].y : points[points.count - 1].y
        }
        let left = points[index - 1], right = points[index]
        return left.y + (right.y - left.y) * (input - left.x) / (right.x - left.x)
    }

    var isValid: Bool {
        points.first?.x == 0 && points.last?.x == 1
            && points.allSatisfy { (0...1).contains($0.y) }
            && zip(points, points.dropFirst()).allSatisfy { $0.x < $1.x }
    }
}

struct GradeWheel: Codable, Equatable {
    var offset = CGPoint.zero
    var luminance = 0.0

    var isValid: Bool { hypot(offset.x, offset.y) <= 1.000001 && (-1...1).contains(luminance) }

    var lift: CIVector {
        let amount = 0.42 * hypot(offset.x, offset.y)
        let pigment = PhotoColor(hue: atan2(offset.y, offset.x) / (2 * .pi), saturation: 1, value: 1)
        let light = 0.46 * luminance - pigment.luma * amount
        return CIVector(x: pigment.red * amount + light, y: pigment.green * amount + light, z: pigment.blue * amount + light)
    }
}

struct GradeStop: Codable, Equatable {
    var id = UUID()
    var position: Double
    var color: PhotoColor

    static func sample(_ stops: [Self], at input: Double) -> PhotoColor {
        guard let index = stops.firstIndex(where: { $0.position >= input }), index > 0 else {
            return input <= 0 ? stops[0].color : stops[stops.count - 1].color
        }
        let left = stops[index - 1], right = stops[index]
        return left.color.mix(right.color, amount: (input - left.position) / (right.position - left.position))
    }
}

struct PhotoGrade: Codable, Equatable {
    var basic = [0.0, 0, 0, 0]
    var wheels = Array(repeating: GradeWheel(), count: 3)
    var curves = Array(repeating: GradeCurve(), count: 4)
    var stops = [GradeStop(position: 0, color: .black), GradeStop(position: 1, color: .white)]
    var mapAmount = 0.0

    var isIdentity: Bool {
        basic.allSatisfy { $0 == 0 } && wheels.allSatisfy { $0 == GradeWheel() }
            && curves.allSatisfy { $0 == GradeCurve() } && mapAmount == 0
    }

    var isValid: Bool {
        basic.count == 4 && basic.allSatisfy { (-1...1).contains($0) }
            && wheels.count == 3 && wheels.allSatisfy(\.isValid)
            && curves.count == 4 && curves.allSatisfy(\.isValid)
            && stops.first?.position == 0 && stops.last?.position == 1
            && Set(stops.map(\.id)).count == stops.count && stops.allSatisfy { $0.color.isValid }
            && zip(stops, stops.dropFirst()).allSatisfy { $0.position < $1.position }
            && (0...1).contains(mapAmount)
    }

    func ramp(at input: Double) -> PhotoColor {
        GradeStop.sample(stops, at: input)
    }
}

struct PhotoRecipe: Codable, Equatable {
    var version = 1
    var filters = CameraFilters()
    var grade = PhotoGrade()
    var warp: [PhotoPush] = []
    var ink: [PhotoStroke] = []
    var framingAspect: Double?

    var isValid: Bool {
        version == 1 && grade.isValid && warp.allSatisfy(\.isValid)
            && (framingAspect.map { (0.01...100).contains($0) } ?? true)
    }
}
