import AppKit
import SwiftUI

public enum MenuBarTextMetrics {
    public static let fontSize: CGFloat = 13
    public static let horizontalPadding: CGFloat = 12
    public static let statusBarHeight: CGFloat = 22

    @MainActor
    public static func measuredWidth(for text: String) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        let font = NSFont.systemFont(ofSize: fontSize, weight: .medium)
        let attributes: [NSAttributedString.Key: Any] = [.font: font]
        let size = (text as NSString).size(withAttributes: attributes)
        return ceil(size.width)
    }
}

public struct MenuBarLabelView: View {
    public let text: String
    public let measuredTextWidth: CGFloat
    public let maxWidth: CGFloat
    public let enableMarquee: Bool

    private let gap: CGFloat = 32
    private let scrollSpeed: CGFloat = 24 // points per second
    private let pauseDuration: Double = 2.0

    public init(text: String, measuredTextWidth: CGFloat, maxWidth: CGFloat, enableMarquee: Bool) {
        self.text = text
        self.measuredTextWidth = measuredTextWidth
        self.maxWidth = maxWidth
        self.enableMarquee = enableMarquee
    }

    private var contentWidth: CGFloat {
        max(maxWidth - MenuBarTextMetrics.horizontalPadding, 20)
    }

    private var needsScroll: Bool {
        enableMarquee && measuredTextWidth > contentWidth + 1
    }

    public var body: some View {
        Group {
            if needsScroll {
                marqueeContent
            } else {
                Text(text)
                    .font(.system(size: MenuBarTextMetrics.fontSize, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: contentWidth, alignment: .leading)
            }
        }
        .padding(.horizontal, MenuBarTextMetrics.horizontalPadding / 2)
        .frame(height: MenuBarTextMetrics.statusBarHeight)
    }

    private var marqueeContent: some View {
        let cycleDistance = measuredTextWidth + gap
        let scrollDuration = Double(cycleDistance / scrollSpeed)
        let totalCycle = pauseDuration + scrollDuration

        return TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let elapsed = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: totalCycle)
            let scrollTime = max(0, elapsed - pauseDuration)
            let offset = -CGFloat(scrollTime) * scrollSpeed

            HStack(spacing: gap) {
                Text(text)
                    .font(.system(size: MenuBarTextMetrics.fontSize, weight: .medium))
                    .foregroundStyle(.primary)
                    .fixedSize()
                Text(text)
                    .font(.system(size: MenuBarTextMetrics.fontSize, weight: .medium))
                    .foregroundStyle(.primary)
                    .fixedSize()
            }
            .offset(x: offset)
            .frame(width: contentWidth, alignment: .leading)
            .clipped()
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black, location: 0.05),
                        .init(color: .black, location: 0.93),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        }
    }
}
