import SwiftUI
import WidgetKit

private struct SombreroEntry: TimelineEntry {
    let date: Date
    let photoURL: URL?
    let idlePose: Int
}

private struct SombreroTimeline: TimelineProvider {
    // Original idle poses only. A widget can change poses at timeline updates.
    static let idleFrames = ["1a0000", "1b0012", "1c0008", "3a0004", "3b0009", "3a0000"]
    private static let interval: TimeInterval = 30 * 60

    func placeholder(in context: Context) -> SombreroEntry {
        .init(date: .now, photoURL: nil, idlePose: 0)
    }

    func getSnapshot(in context: Context, completion: @escaping (SombreroEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entries(count: 1)[0])
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SombreroEntry>) -> Void) {
        let timeline = entries(count: 8)
        let nextRefresh = timeline.last!.date.addingTimeInterval(Self.interval)
        completion(Timeline(entries: timeline, policy: .after(nextRefresh)))
    }

    private func entries(count: Int) -> [SombreroEntry] {
        let now = Date.now
        let selection = WidgetPhotoLibrary.directory.flatMap { try? WidgetPhotoLibrary.load(from: $0) }
        let photos = WidgetPhotoLibrary.directory.map { directory in
            (selection?.photos ?? []).map { WidgetPhotoLibrary.url(for: $0, in: directory) }
                .filter { FileManager.default.isReadableFile(atPath: $0.path) }
        } ?? []
        let anchor = selection?.changedAt ?? Date(timeIntervalSinceReferenceDate: 0)
        let slot = max(0, Int(now.timeIntervalSince(anchor) / Self.interval))
        let nextBoundary = anchor.addingTimeInterval(Double(slot + 1) * Self.interval)
        return (0..<count).map { offset in
            let date = offset == 0 ? now : nextBoundary.addingTimeInterval(Double(offset - 1) * Self.interval)
            let index = slot + offset
            return SombreroEntry(date: date, photoURL: photos.isEmpty ? nil : photos[index % photos.count],
                                 idlePose: index % Self.idleFrames.count)
        }
    }
}

private struct SombreroWidgetView: View {
    let entry: SombreroEntry

    var body: some View {
        GeometryReader { geometry in
            if let url = entry.photoURL, let photo = UIImage(contentsOfFile: url.path) {
                photoView(photo).scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                    .privacySensitive()
                    .accessibilityLabel("Starred Sombrero photo")
            } else {
                Image(SombreroTimeline.idleFrames[entry.idlePose])
                    .resizable()
                    .scaledToFit()
                    .padding(geometry.size.width * 0.10)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .id(entry.idlePose)
                    .transition(.opacity)
                    .accessibilityLabel("Sombrero")
            }
        }
        .containerBackground(Color.white, for: .widget)
    }

    @ViewBuilder
    private func photoView(_ photo: UIImage) -> some View {
        if #available(iOS 18, *) {
            Image(uiImage: photo).resizable().widgetAccentedRenderingMode(.fullColor)
        } else {
            Image(uiImage: photo).resizable()
        }
    }
}

@main
struct SombreroWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetPhotoLibrary.kind, provider: SombreroTimeline()) { entry in
            SombreroWidgetView(entry: entry)
        }
        .configurationDisplayName("Sombrero")
        .description("Shows your starred photos or Sombrero’s idle poses.")
        .supportedFamilies([.systemSmall, .systemLarge])
        .contentMarginsDisabled()
    }
}
