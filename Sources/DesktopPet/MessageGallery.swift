import AVFoundation
import ImageIO
import PetCore
import SwiftUI
#if os(macOS)
import PetAssets
#endif

struct MessageGallery: View {
    static let aspectRatio: CGFloat = 1137.0 / 1383.0
    private static let columns = 3
    private static let rows = 4
    private static let pageSize = columns * rows
    private static let ink = Color(red: 0.33, green: 0.23, blue: 0.14)
    private static let paper = artwork("gallery-paper")
    private static let border = artwork("gallery-square")
    #if os(iOS)
    private static let star = artwork("gallery-star")
    #endif

    let messages: [ChatMessage]
    let attachmentURL: (ChatMessage) async throws -> URL?
    let select: (ChatMessage) -> Void
    let close: () -> Void
    #if os(iOS)
    var favoriteIDs: Set<String> = []
    var toggleFavorite: ((ChatMessage) -> Void)?
    #endif
    @State private var page: Int = 0

    private var orderedMedia: [ChatMessage] {
        messages.filter { $0.attachment != nil }.sorted {
            if $0.createdAt == $1.createdAt { return $0.id > $1.id }
            return $0.createdAt > $1.createdAt
        }
    }

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let height = geometry.size.height
            let media = orderedMedia
            let lastPage = max(0, (media.count - 1) / Self.pageSize)
            let currentPage = min(page, lastPage)
            let visible = Array(media.dropFirst(currentPage * Self.pageSize).prefix(Self.pageSize))
            let gap = width * 0.018
            let tile = max(1, min((width * 0.87 - gap * 2) / 3, (height * 0.77 - gap * 3) / 4))
            let gridWidth = tile * CGFloat(Self.columns) + gap * CGFloat(Self.columns - 1)

            ZStack {
                Self.paper?.resizable().accessibilityHidden(true)
                #if os(macOS)
                GalleryWindowDragArea()
                    .frame(width: width, height: height * 0.11)
                    .position(x: width / 2, y: height * 0.068)
                    .accessibilityHidden(true)
                #endif
                Text(dateRange(visible))
                    .font(Self.font(max(12, min(19, width * 0.043))))
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .frame(width: width * 0.68)
                    .position(x: width / 2, y: height * 0.073)
                    .allowsHitTesting(false)
                    .accessibilityAddTraits(.isHeader)
                control(.close, label: "Close gallery", action: close)
                    .position(x: width * 0.11, y: height * 0.073)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(tile), spacing: gap), count: Self.columns),
                          alignment: .leading, spacing: gap) {
                    ForEach(visible) { message in
                        photo(message, size: tile)
                    }
                }
                .frame(width: gridWidth, height: tile * CGFloat(Self.rows) + gap * CGFloat(Self.rows - 1),
                       alignment: .topLeading)
                .position(x: width / 2, y: height * 0.5)
                HStack(spacing: 0) {
                    control(.left, label: "Newer photos") { page = currentPage - 1 }
                        .disabled(currentPage == 0)
                        .opacity(currentPage == 0 ? 0.32 : 1)
                    Spacer()
                    Text(media.isEmpty ? "0/0" : "\(currentPage + 1)/\(lastPage + 1)")
                        .font(Self.font(max(12, min(19, width * 0.043))))
                        .accessibilityLabel(media.isEmpty ? "No pages" : "Page \(currentPage + 1) of \(lastPage + 1)")
                    Spacer()
                    control(.right, label: "Older photos") { page = currentPage + 1 }
                        .disabled(currentPage == lastPage)
                        .opacity(currentPage == lastPage ? 0.32 : 1)
                }
                .frame(width: gridWidth, height: height * 0.10)
                .position(x: width / 2, y: height * 0.934)
            }
            .foregroundStyle(Self.ink)
            .onChange(of: lastPage) { last in page = min(page, last) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Message gallery")
    }

    private func dateRange(_ visible: [ChatMessage]) -> String {
        guard let oldest = visible.last?.createdAt, let newest = visible.first?.createdAt else { return "" }
        let start = oldest.formatted(date: .abbreviated, time: .omitted)
        let end = newest.formatted(date: .abbreviated, time: .omitted)
        return start == end ? start : "\(start) – \(end)"
    }

    @ViewBuilder
    private func photo(_ message: ChatMessage, size: CGFloat) -> some View {
        let isVideo = message.attachment?.isVideo == true
        let label = "\(isVideo ? "Video" : "Photo"), \(message.createdAt.formatted(date: .abbreviated, time: .shortened))"
        #if os(iOS)
        if !isVideo, let toggleFavorite {
            let isStarred = favoriteIDs.contains(message.id)
            tile(message, size: size, isVideo: false)
                .overlay(alignment: .topTrailing) {
                    if isStarred {
                        Self.star?.resizable().scaledToFit()
                            .frame(width: size * 0.28, height: size * 0.28)
                            .padding(size * 0.06)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)
                    }
                }
                .gesture(TapGesture(count: 2).onEnded {
                    select(message)
                    toggleFavorite(message)
                }.exclusively(before: TapGesture().onEnded { select(message) }))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                .accessibilityValue(isStarred ? "Starred" : "")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { select(message) }
                .accessibilityAction(named: Text(isStarred ? "Remove from widget" : "Add to widget")) {
                    toggleFavorite(message)
                }
        } else {
            Button { select(message) } label: { tile(message, size: size, isVideo: isVideo) }
                .buttonStyle(.plain)
                .accessibilityLabel(label)
        }
        #else
        Button { select(message) } label: { tile(message, size: size, isVideo: isVideo) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
        #endif
    }

    private func tile(_ message: ChatMessage, size: CGFloat, isVideo: Bool) -> some View {
        ZStack {
            GalleryThumbnail(isVideo: isVideo) { try await attachmentURL(message) }
                .padding(size * 0.061)
            Self.border?.resizable().allowsHitTesting(false)
        }
        .frame(width: size, height: size)
        .contentShape(Rectangle())
    }

    private func control(_ mark: GalleryMark, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            mark.stroke(style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .frame(width: 13, height: 13)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private static func artwork(_ name: String) -> Image? {
        #if os(macOS)
        MessageArtwork.galleryImage(named: name).map(Image.init(nsImage:))
        #else
        Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "Polaroid")
            .flatMap { UIImage(contentsOfFile: $0.path) }.map(Image.init(uiImage:))
        #endif
    }

    private static func font(_ size: CGFloat) -> Font {
        #if os(macOS)
        Font(AppTypography.font(size: size))
        #else
        CardStyle.swiftFont(size)
        #endif
    }
}

#if os(macOS)
private struct GalleryWindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) {}

    final class DragView: NSView {
        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}
#endif

private enum GalleryMark: Shape {
    case left, right, close

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch self {
        case .left, .right:
            let tip = self == .left ? rect.minX : rect.maxX
            let ends = self == .left ? rect.maxX : rect.minX
            path.move(to: CGPoint(x: ends, y: rect.minY))
            path.addLine(to: CGPoint(x: tip, y: rect.midY))
            path.addLine(to: CGPoint(x: ends, y: rect.maxY))
        case .close:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
        return path
    }
}

private struct GalleryThumbnail: View {
    let isVideo: Bool
    let loadURL: () async throws -> URL?
    @State private var thumbnail: CGImage?

    var body: some View {
        Color(red: 0.48, green: 0.30, blue: 0.15).opacity(0.13)
            .overlay {
                if let thumbnail {
                    Image(decorative: thumbnail, scale: 1)
                        .resizable().scaledToFill()
                }
            }
            .clipped()
            .accessibilityHidden(true)
            .task {
                guard thumbnail == nil, let url = try? await loadURL(), !Task.isCancelled else { return }
                if isVideo {
                    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
                    generator.appliesPreferredTrackTransform = true
                    generator.maximumSize = CGSize(width: 360, height: 360)
                    thumbnail = try? await generator.image(at: .zero).image
                } else if let source = CGImageSourceCreateWithURL(url as CFURL, nil) {
                    thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                        kCGImageSourceCreateThumbnailFromImageAlways: true,
                        kCGImageSourceCreateThumbnailWithTransform: true,
                        kCGImageSourceThumbnailMaxPixelSize: 360
                    ] as CFDictionary)
                }
            }
    }
}
