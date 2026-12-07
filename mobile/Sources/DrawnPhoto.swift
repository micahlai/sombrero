import SwiftUI
import PetCore

struct DrawnPhoto: View {
    let image: UIImage
    @Binding var strokes: [PhotoStroke]
    let isDrawing: Bool
    let erases: Bool
    let color: UIColor
    let width: CGFloat
    @State private var liveStroke: PhotoStroke?

    var body: some View {
        GeometryReader { geometry in
            let rect = photoRect(in: geometry.size)
            ZStack {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                Canvas { context, size in
                    context.withCGContext { surface in
                        surface.translateBy(x: 0, y: size.height)
                        surface.scaleBy(x: 1, y: -1)
                        let target = CGRect(x: rect.minX, y: size.height - rect.maxY, width: rect.width, height: rect.height)
                        PhotoStroke.render(liveStroke.map { strokes + [$0] } ?? strokes, in: target, context: surface)
                    }
                }
                if isDrawing {
                    Color.clear.contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                            let point = CGPoint(x: (drag.location.x - rect.minX) / rect.width,
                                                y: 1 - (drag.location.y - rect.minY) / rect.height)
                            if liveStroke != nil {
                                liveStroke?.points.append(point)
                            } else {
                                var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 1
                                color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
                                liveStroke = PhotoStroke(points: [point], width: width / rect.width,
                                                         color: erases ? nil : [red, green, blue, alpha])
                            }
                        }.onEnded { _ in
                            if let liveStroke { strokes.append(liveStroke) }
                            liveStroke = nil
                        })
                }
            }
        }
        .clipped()
        .accessibilityLabel("Photo")
    }

    private func photoRect(in bounds: CGSize) -> CGRect {
        let scale = max(bounds.width / image.size.width, bounds.height / image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        return CGRect(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2,
                      width: size.width, height: size.height)
    }

    static func flatten(_ image: UIImage, strokes: [PhotoStroke]) throws -> URL {
        let scale = min(1, 2600 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let result = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let rect = CGRect(origin: .zero, size: size)
            image.draw(in: rect)
            let context = renderer.cgContext
            context.translateBy(x: 0, y: size.height)
            context.scaleBy(x: 1, y: -1)
            PhotoStroke.render(strokes, in: rect, context: context)
        }
        guard let data = result.jpegData(compressionQuality: 0.9), data.count <= MessageMediaTypes.maximumImageBytes else {
            throw MessageServiceError.mediaTooLarge
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("jpg")
        try data.write(to: url, options: .atomic)
        return url
    }
}
