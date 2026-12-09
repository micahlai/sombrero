import CoreImage

/// Each render queue owns a renderer and its grade/warp caches. The photograph
/// and recipe are immutable inputs to a render; ink is composited by PhotoStroke.
final class PhotoRenderer {
    static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    private let context = CIContext(options: [
        .cacheIntermediates: false,
        .workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!
    ])
    private let gradeRenderer = PhotoGradeRenderer()
    private var previewSource: (original: CIImage, aspect: Double?, limit: CGFloat, prepared: CIImage)?
    private var pushes: [PhotoPush] = []
    private var field: PhotoPushField?
    private var activeField: PhotoPushField?
    private var activeStroke: PhotoPush?
    private var aspect = 0.0
    private var mappedExtent: CGRect?
    private var displacement: CIImage?

    private static let warpKernel = CIKernel(source: """
        kernel vec4 photoPush(sampler photo, sampler field, vec4 rect) {
            vec2 position = destCoord();
            vec2 uv = sample(field, samplerTransform(field, position)).rg;
            vec2 center = clamp(uv * rect.zw + rect.xy, rect.xy + 0.5, rect.xy + rect.zw - 0.5);
            return sample(photo, samplerTransform(photo, center));
        }
        """)

    private var faceSource: CIImage?
    private var faceAspect: Double?
    private var detectedFace: CGRect?

    func face(in source: CIImage, recipe: PhotoRecipe) -> CGRect? {
        guard recipe.filters.distortion.tracksFace else { return nil }
        if faceSource !== source || faceAspect != recipe.framingAspect {
            faceSource = source; faceAspect = recipe.framingAspect
            let framed = Self.framed(source, aspect: faceAspect)
            let scale = min(1, 640 / max(framed.extent.width, framed.extent.height))
            detectedFace = CameraDistortionFilter.detectFace(in: framed.transformed(by: CGAffineTransform(scaleX: scale, y: scale)))
        }
        return detectedFace
    }

    static func framed(_ source: CIImage, aspect: Double?) -> CIImage {
        guard let aspect else { return source }
        let extent = source.extent
        let width = min(extent.width, (extent.height * aspect).rounded())
        let height = min(extent.height, (extent.width / aspect).rounded())
        let crop = CGRect(x: (extent.midX - width / 2).rounded(), y: (extent.midY - height / 2).rounded(),
                          width: width, height: height)
        return source.cropped(to: crop)
    }

    func render(_ source: CIImage, recipe: PhotoRecipe, face: CGRect?, maximumDimension: CGFloat? = nil,
                activePush: PhotoPush? = nil, cachesSource: Bool = false) -> CGImage? {
        let image = prepare(source, aspect: recipe.framingAspect, limit: maximumDimension, cachesSource: cachesSource)
        let bounds = image.extent
        let distorted: CIImage
        if recipe.filters.distortion == .custom {
            guard let warped = warp(image, pushes: recipe.warp, active: activePush) else { return nil }
            distorted = warped
        } else {
            distorted = recipe.filters.distortion.apply(to: image, face: face)
        }

        let edited: CIImage
        if recipe.filters.color == .custom && !recipe.grade.isIdentity {
            guard let graded = gradeRenderer.apply(recipe.grade, to: distorted) else { return nil }
            edited = graded
        } else {
            edited = recipe.filters.color.apply(to: distorted)
        }
        return context.createCGImage(edited, from: bounds, format: .RGBA8, colorSpace: Self.colorSpace)
    }

    private func prepare(_ source: CIImage, aspect: Double?, limit: CGFloat?, cachesSource: Bool) -> CIImage {
        if cachesSource, let previewSource, previewSource.original === source,
           previewSource.aspect == aspect, previewSource.limit == limit {
            return previewSource.prepared
        }

        var image = Self.framed(source, aspect: aspect)
        if let limit {
            let scale = min(1, limit / max(image.extent.width, image.extent.height))
            image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        }
        image = image.clampedToExtent().cropped(to: image.extent.integral)
        guard cachesSource, let limit,
              let pixels = context.createCGImage(image, from: image.extent, format: .RGBA8, colorSpace: Self.colorSpace)
        else { return image }

        let prepared = CIImage(cgImage: pixels)
        previewSource = (source, aspect, limit, prepared)
        return prepared
    }

    private func warp(_ image: CIImage, pushes: [PhotoPush], active: PhotoPush?) -> CIImage? {
        let extent = image.extent
        guard !pushes.isEmpty || (active?.points.count ?? 0) > 1 else { return image }
        guard let kernel = Self.warpKernel else { return nil }
        let newAspect = extent.width / extent.height
        if field == nil || abs(newAspect - aspect) > 0.002 || !pushes.starts(with: self.pushes) {
            aspect = newAspect
            field = PhotoPushField(aspect: aspect)
            self.pushes = []
            activeField = nil; activeStroke = nil
            displacement = nil
        }
        for push in pushes.dropFirst(self.pushes.count) {
            if push == activeStroke, let activeField { field = activeField }
            else { field?.append(push) }
            activeField = nil; activeStroke = nil
            displacement = nil
        }
        self.pushes = pushes
        let map: CIImage
        if let active, active.points.count > 1 {
            if let previous = activeStroke, active.radius == previous.radius, active.points.starts(with: previous.points) {
                let suffix = PhotoPush(points: Array(active.points.dropFirst(previous.points.count - 1)), radius: active.radius)
                activeField?.append(suffix)
            } else {
                activeField = field
                activeField?.append(active)
            }
            activeStroke = active
            guard let next = activeField?.image(in: extent) else { return nil }
            map = next
        } else {
            activeField = nil; activeStroke = nil
            if displacement == nil || mappedExtent != extent {
                displacement = field?.image(in: extent); mappedExtent = extent
            }
            guard let displacement else { return nil }
            map = displacement
        }
        return kernel.apply(extent: extent, roiCallback: { index, rect in index == 0 ? extent : rect },
                            arguments: [image.clampedToExtent(), map, CIVector(cgRect: extent)])
    }
}
