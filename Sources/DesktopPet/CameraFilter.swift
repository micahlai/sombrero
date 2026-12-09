import CoreImage
import Vision

struct CameraFilters: Equatable, Codable, Sendable {
    var color: CameraColorFilter = .none
    var distortion: CameraDistortionFilter = .none

    var isEmpty: Bool { color == .none && distortion == .none }

    mutating func step<Filter: CaseIterable & Equatable>(_ keyPath: WritableKeyPath<Self, Filter>, by offset: Int) {
        let options = Array(Filter.allCases)
        guard let index = options.firstIndex(of: self[keyPath: keyPath]) else { return }
        self[keyPath: keyPath] = options[(index + offset % options.count + options.count) % options.count]
    }

    func apply(to image: CIImage, face: CGRect? = nil) -> CIImage {
        color.apply(to: distortion.apply(to: image, face: face))
    }
}

enum CameraColorFilter: String, CaseIterable, Codable, Sendable {
    case none = "None"
    case sepia = "Sepia"
    case blackAndWhite = "Black & White"
    case vivid = "Vivid"
    case noir = "Noir"
    case faded = "Faded"
    case instant = "Instant"
    case chrome = "Chrome"
    case process = "Process"
    case transfer = "Transfer"
    case warm = "Warm"
    case cool = "Cool"
    case rose = "Rose"
    case emerald = "Emerald"
    case violet = "Violet"
    case thermal = "Thermal"
    case ember = "Ember"
    case glacier = "Glacier"
    case ultraviolet = "Ultraviolet"
    case aurora = "Aurora"
    case magma = "Magma"
    case xRay = "X-Ray"
    case custom = "Custom"

    // Each palette maps shadows through midtones to highlights.
    private static let emberRamp = colorRamp([0x170507, 0x671013, 0xCA3210, 0xFF9E24, 0xFFF4BD])
    private static let glacierRamp = colorRamp([0x050D2B, 0x163C85, 0x247DD2, 0x57E4F4, 0xE9FCFF])
    private static let ultravioletRamp = colorRamp([0x120625, 0x472093, 0x992AC7, 0xFB5FDC, 0xFFDFEF])
    private static let auroraRamp = colorRamp([0x071526, 0x214B80, 0x1BB3A0, 0x82EB64, 0xFBFFD0])
    private static let magmaRamp = colorRamp([0x08051B, 0x331274, 0xB71976, 0xF76631, 0xFFEA6B])

    private static func colorRamp(_ colors: [UInt32]) -> CIImage {
        let pixels = colors.flatMap { color -> [UInt8] in
            [UInt8(truncatingIfNeeded: color >> 16), UInt8(truncatingIfNeeded: color >> 8),
             UInt8(truncatingIfNeeded: color), 255]
        }
        return CIImage(bitmapData: Data(pixels), bytesPerRow: pixels.count,
                       size: CGSize(width: colors.count, height: 1), format: .RGBA8,
                       colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
    }

    private func applyColorRamp(_ ramp: CIImage, to image: CIImage) -> CIImage {
        image.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0])
            .applyingFilter("CIColorMap", parameters: [kCIInputGradientImageKey: ramp])
    }

    func apply(to image: CIImage) -> CIImage {
        func tone(_ color: CIColor, intensity: Double = 1) -> CIImage {
            image.applyingFilter("CIColorMonochrome", parameters: [kCIInputColorKey: color, kCIInputIntensityKey: intensity])
        }

        let output: CIImage
        switch self {
        case .none, .custom: return image
        case .sepia:
            output = image.applyingFilter("CISepiaTone", parameters: [kCIInputIntensityKey: 0.9])
        case .blackAndWhite:
            output = image.applyingFilter("CIPhotoEffectMono")
        case .vivid:
            output = image.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.65, kCIInputContrastKey: 1.12])
        case .noir: output = image.applyingFilter("CIPhotoEffectNoir")
        case .faded: output = image.applyingFilter("CIPhotoEffectFade")
        case .instant: output = image.applyingFilter("CIPhotoEffectInstant")
        case .chrome: output = image.applyingFilter("CIPhotoEffectChrome")
        case .process: output = image.applyingFilter("CIPhotoEffectProcess")
        case .transfer: output = image.applyingFilter("CIPhotoEffectTransfer")
        case .warm:
            output = image.applyingFilter("CITemperatureAndTint", parameters: ["inputTargetNeutral": CIVector(x: 4400, y: 0)])
        case .cool:
            output = image.applyingFilter("CITemperatureAndTint", parameters: ["inputTargetNeutral": CIVector(x: 9200, y: 0)])
        case .rose: output = tone(CIColor(red: 0.94, green: 0.47, blue: 0.55), intensity: 0.7)
        case .emerald: output = tone(CIColor(red: 0.28, green: 0.77, blue: 0.57), intensity: 0.7)
        case .violet: output = tone(CIColor(red: 0.59, green: 0.43, blue: 0.92), intensity: 0.75)
        case .thermal: output = image.applyingFilter("CIThermal")
        case .ember: output = applyColorRamp(Self.emberRamp, to: image)
        case .glacier: output = applyColorRamp(Self.glacierRamp, to: image)
        case .ultraviolet: output = applyColorRamp(Self.ultravioletRamp, to: image)
        case .aurora: output = applyColorRamp(Self.auroraRamp, to: image)
        case .magma: output = applyColorRamp(Self.magmaRamp, to: image)
        case .xRay: output = image.applyingFilter("CIXRay")
        }
        return output.cropped(to: image.extent)
    }
}

enum CameraDistortionFilter: String, CaseIterable, Codable, Sendable {
    case none = "None"
    case bulge = "Bulge"
    case dent = "Dent"
    case twirl = "Twirl"
    case squeeze = "Squeeze"
    case mirror = "Mirror"
    case lightTunnel = "Light Tunnel"
    case fishEye = "Fish Eye"
    case stretch = "Stretch"
    case spaceAlien = "Space Alien"
    case noseTwirl = "Nose Twirl"
    case chipmunk = "Chipmunk"
    case blockhead = "Blockhead"
    case bugOut = "Bug Out"
    case frog = "Frog"
    case bigNose = "Big Nose"
    case tinyNose = "Tiny Nose"
    case bigMouth = "Big Mouth"
    case tinyMouth = "Tiny Mouth"
    case bigChin = "Big Chin"
    case unevenEyes = "Uneven Eyes"
    case longFace = "Long Face"
    case squashedFace = "Squashed Face"
    case custom = "Custom"

    var tracksFace: Bool {
        switch self {
        case .spaceAlien, .noseTwirl, .chipmunk, .blockhead, .bugOut, .frog,
             .bigNose, .tinyNose, .bigMouth, .tinyMouth, .bigChin, .unevenEyes,
             .longFace, .squashedFace: return true
        default: return false
        }
    }

    // Map a rounded face toward a square while fading the warp into the surrounding image.
    private static let blockheadWarp = CIWarpKernel(source: """
        kernel vec2 squareFace(vec2 center, vec2 radius) {
            vec2 point = destCoord();
            vec2 p = (point - center) / radius;
            float distance = length(p);
            float squareDistance = max(abs(p.x), abs(p.y));
            float blend = 1.0 - smoothstep(0.65, 1.65, distance);
            float scale = mix(1.0, squareDistance / max(distance, 0.0001), blend);
            return center + p * scale * radius;
        }
        """)

    // An elliptical falloff keeps the stretch local to the face.
    private static let faceStretchWarp = CIWarpKernel(source: """
        kernel vec2 stretchFace(vec2 center, vec2 radius, vec2 sourceScale) {
            vec2 offset = destCoord() - center;
            float amount = 1.0 - smoothstep(0.15, 1.15, length(offset / radius));
            return center + offset * mix(vec2(1.0), sourceScale, amount);
        }
        """)

    static func detectFace(in image: CIImage) -> CGRect? {
        let request = VNDetectFaceRectanglesRequest()
        try? VNImageRequestHandler(ciImage: image).perform([request])
        return request.results?.max {
            $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height
        }?.boundingBox
    }

    func apply(to image: CIImage, face: CGRect? = nil) -> CIImage {
        let extent = image.extent
        let radius = min(extent.width, extent.height) * 0.48
        let center = CIVector(x: extent.midX, y: extent.midY)
        let face = face ?? CGRect(x: 0.28, y: 0.24, width: 0.44, height: 0.52)
        func feature(_ x: CGFloat, _ y: CGFloat) -> CIVector {
            CIVector(x: extent.minX + (face.minX + x * face.width) * extent.width,
                     y: extent.minY + (face.minY + y * face.height) * extent.height)
        }
        let faceWidth = face.width * extent.width
        let faceHeight = face.height * extent.height
        let faceScale = min(faceWidth, faceHeight)
        func distortion(_ name: String, at point: CIVector, radius: CGFloat, amount: Double,
                        key: String = kCIInputScaleKey, source: CIImage? = nil) -> CIImage {
            (source ?? image).applyingFilter(name, parameters: [
                kCIInputCenterKey: point, kCIInputRadiusKey: radius, key: amount
            ])
        }
        func bump(_ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ strength: Double, source: CIImage? = nil) -> CIImage {
            distortion("CIBumpDistortion", at: feature(x, y), radius: faceScale * size, amount: strength, source: source)
        }
        func linear(_ point: CIVector, _ radius: CGFloat, _ amount: Double, source: CIImage? = nil) -> CIImage {
            distortion("CIBumpDistortionLinear", at: point, radius: radius, amount: amount, source: source)
        }
        let output: CIImage
        switch self {
        case .none, .custom: return image
        case .bulge:
            output = distortion("CIBumpDistortion", at: center, radius: radius, amount: 0.8)
        case .dent:
            output = distortion("CIBumpDistortion", at: center, radius: radius, amount: -0.85)
        case .twirl:
            output = distortion("CITwirlDistortion", at: center, radius: radius, amount: 3.1, key: kCIInputAngleKey)
        case .squeeze:
            output = distortion("CIPinchDistortion", at: center, radius: radius, amount: 0.85)
        case .mirror:
            let split = extent.midX.rounded(.up)
            let right = CGRect(x: split, y: extent.minY, width: extent.maxX - split, height: extent.height)
            let reflection = image.transformed(by: CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: extent.midX * 2, ty: 0))
            output = reflection.cropped(to: right).composited(over: image)
        case .lightTunnel:
            output = distortion("CILightTunnel", at: center, radius: radius * 0.62, amount: 0.82, key: "inputRotation")
        case .fishEye:
            output = distortion("CIBumpDistortion", at: center, radius: radius * 1.65, amount: 0.53)
        case .stretch:
            output = linear(center, extent.width * 0.64, 0.7, source: image.clampedToExtent())
        case .spaceAlien:
            let forehead = bump(0.50, 0.88, 0.75, 0.7)
            output = bump(0.50, 0.16, 0.45, -0.7, source: forehead)
        case .noseTwirl:
            output = distortion("CITwirlDistortion", at: feature(0.50, 0.49), radius: faceScale * 0.35,
                                amount: 3.6, key: kCIInputAngleKey)
        case .chipmunk:
            let left = bump(0.23, 0.37, 0.35, 0.78)
            output = bump(0.77, 0.37, 0.35, 0.78, source: left)
        case .blockhead:
            let faceRadius = CIVector(x: faceWidth * 0.5, y: faceHeight * 0.5)
            output = Self.blockheadWarp?.apply(extent: extent, roiCallback: { _, rect in
                rect.insetBy(dx: -faceRadius.x, dy: -faceRadius.y)
            }, image: image, arguments: [feature(0.5, 0.5), faceRadius]) ?? image
        case .bugOut:
            let left = bump(0.28, 0.68, 0.28, 0.9)
            output = bump(0.72, 0.68, 0.28, 0.9, source: left)
        case .frog:
            let eyes = bump(0.28, 0.74, 0.25, 0.62)
            let bothEyes = bump(0.72, 0.74, 0.25, 0.62, source: eyes)
            output = linear(feature(0.5, 0.28), faceScale * 0.43, 0.75, source: bothEyes)
        case .bigNose:
            output = bump(0.50, 0.49, 0.31, 0.92)
        case .tinyNose:
            output = bump(0.50, 0.49, 0.28, -0.90)
        case .bigMouth:
            output = bump(0.50, 0.29, 0.39, 0.88)
        case .tinyMouth:
            output = bump(0.50, 0.29, 0.34, -0.85)
        case .bigChin:
            output = bump(0.50, 0.12, 0.43, 0.90)
        case .unevenEyes:
            let left = bump(0.28, 0.68, 0.30, 0.92)
            output = bump(0.72, 0.68, 0.26, -0.82, source: left)
        case .longFace, .squashedFace:
            let faceRadius = CIVector(x: faceWidth * 0.77, y: faceHeight * 0.79)
            let sourceScale = self == .longFace ? CIVector(x: 1.23, y: 0.56) : CIVector(x: 0.65, y: 1.48)
            output = Self.faceStretchWarp?.apply(extent: extent, roiCallback: { _, rect in
                rect.insetBy(dx: -faceRadius.x, dy: -faceRadius.y)
            }, image: image.clampedToExtent(), arguments: [feature(0.5, 0.5), faceRadius, sourceScale]) ?? image
        }
        return output.cropped(to: extent)
    }
}
