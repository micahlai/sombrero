import CoreImage

/// Color math runs on the image-processing queue for both preview and Send.
final class PhotoGradeRenderer {
    private static let samples = 1024
    private var curves: [GradeCurve] = []
    private var curveTable: CIImage?
    private var stops: [GradeStop] = []
    private var rampTable: CIImage?

    // Core Image uses extended linear sRGB. The grading controls and curves
    // operate on display-referred RGB, so decode and encode the transfer here.
    private static let kernel = CIKernel(source: """
        float gradeEncode(float c) {
            return c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1.0 / 2.4) - 0.055;
        }
        float gradeDecode(float c) {
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4);
        }
        kernel vec4 watercolorGrade(sampler photo, sampler curves, sampler ramp, vec4 basic,
                                     vec3 shadows, vec3 midtones, vec3 highlights, float amount, float span) {
            vec4 source = unpremultiply(sample(photo, samplerCoord(photo)));
            vec3 linear = clamp(source.rgb, 0.0, 1.0);
            vec3 rgb = vec3(gradeEncode(linear.r), gradeEncode(linear.g), gradeEncode(linear.b));
            vec3 weights = vec3(0.2126, 0.7152, 0.0722);
            rgb = clamp(rgb + vec3(basic.x * 0.15 + basic.y * 0.04, -basic.y * 0.12,
                                   -basic.x * 0.15 + basic.y * 0.04), 0.0, 1.0);
            float chroma = max(rgb.r, max(rgb.g, rgb.b)) - min(rgb.r, min(rgb.g, rgb.b));
            float saturation = max(0.0, 1.0 + basic.z + basic.w * (1.0 - chroma) * 0.9);
            rgb = clamp(mix(vec3(dot(rgb, weights)), rgb, saturation), 0.0, 1.0);
            float luma = dot(rgb, weights);
            float dark = 1.0 - luma;
            rgb = clamp(rgb + shadows * dark * dark + midtones * 2.0 * luma * dark + highlights * luma * luma,
                        0.0, 1.0);
            float r = sample(curves, samplerTransform(curves, vec2(0.5 + rgb.r * span, 0.5))).r;
            float g = sample(curves, samplerTransform(curves, vec2(0.5 + rgb.g * span, 0.5))).g;
            float b = sample(curves, samplerTransform(curves, vec2(0.5 + rgb.b * span, 0.5))).b;
            rgb = vec3(r, g, b);
            if (amount > 0.0) {
                vec3 mapped = sample(ramp, samplerTransform(ramp, vec2(0.5 + dot(rgb, weights) * span, 0.5))).rgb;
                rgb = mix(rgb, mapped, amount);
            }
            return premultiply(vec4(gradeDecode(rgb.r), gradeDecode(rgb.g), gradeDecode(rgb.b), source.a));
        }
        """)

    func apply(_ grade: PhotoGrade, to image: CIImage) -> CIImage? {
        guard let kernel = Self.kernel else { return nil }
        if curves != grade.curves {
            curves = grade.curves
            curveTable = Self.table { x in
                let input = grade.curves[0].value(at: x)
                return PhotoColor(red: grade.curves[1].value(at: input),
                                  green: grade.curves[2].value(at: input),
                                  blue: grade.curves[3].value(at: input))
            }
        }
        if stops != grade.stops {
            stops = grade.stops
            rampTable = Self.table { grade.ramp(at: $0) }
        }
        guard let curveTable, let rampTable else { return nil }
        let basic = CIVector(x: grade.basic[0], y: grade.basic[1], z: grade.basic[2], w: grade.basic[3])
        return kernel.apply(extent: image.extent,
                            roiCallback: { [curves = curveTable.extent, ramp = rampTable.extent] index, rect in
                                switch index {
                                case 1: return curves
                                case 2: return ramp
                                default: return rect
                                }
                            },
                            arguments: [image, curveTable, rampTable, basic, grade.wheels[0].lift,
                                        grade.wheels[1].lift, grade.wheels[2].lift, grade.mapAmount, Self.samples - 1])
    }

    private static func table(_ color: (Double) -> PhotoColor) -> CIImage {
        let pixels = (0..<samples).map { index -> SIMD4<Float> in
            let rgb = color(Double(index) / Double(samples - 1))
            return SIMD4(Float(rgb.red), Float(rgb.green), Float(rgb.blue), 1)
        }
        let data = pixels.withUnsafeBytes { Data($0) }
        return CIImage(bitmapData: data, bytesPerRow: samples * MemoryLayout<SIMD4<Float>>.stride,
                       size: CGSize(width: samples, height: 1), format: .RGBAf, colorSpace: nil)
    }
}
