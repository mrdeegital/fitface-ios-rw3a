import SwiftUI
import UIKit

/// OLED-friendly dark mode design system inspired by the Time Variance Authority (TVA).
public enum TVATheme {
    public static let oledBlack = Color(red: 0.020, green: 0.018, blue: 0.016)         // True OLED near-black
    public static let charcoal = Color(red: 0.086, green: 0.075, blue: 0.067)          // #161311
    public static let charcoalElevated = Color(red: 0.133, green: 0.114, blue: 0.098)  // #221D19
    public static let hairline = Color(red: 0.340, green: 0.240, blue: 0.140).opacity(0.55)

    public static let amber = Color(red: 1.000, green: 0.620, blue: 0.133)             // #FF9E22
    public static let burntOrange = Color(red: 0.910, green: 0.365, blue: 0.016)       // #E85D04
    public static let cream = Color(red: 0.953, green: 0.886, blue: 0.729)             // #F3E2BA
    public static let muted = Color(red: 0.635, green: 0.569, blue: 0.494)             // #A2917E

    public static let success = Color(red: 0.247, green: 0.820, blue: 0.490)
    public static let warning = Color(red: 1.000, green: 0.725, blue: 0.200)
    public static let danger = Color(red: 1.000, green: 0.270, blue: 0.230)
}

public enum Haptics {
    public static func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    public static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    public static func notify(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        UINotificationFeedbackGenerator().notificationOccurred(type)
    }
}

/// Hardware-accurate proportional bezel preview for Redmi Watch 3 Active (`240×280`, `R=55px`).
public struct WatchBezelPreview: View {
    public let image: UIImage?
    public let fallbackTitle: String
    public let width: CGFloat
    public var showSpecCaption: Bool = false

    private var height: CGFloat {
        width * (CGFloat(RedmiWatch3ActiveSpec.screenHeight) / CGFloat(RedmiWatch3ActiveSpec.screenWidth))
    }

    private var cornerRadius: CGFloat {
        width * (RedmiWatch3ActiveSpec.cornerRadiusPx / CGFloat(RedmiWatch3ActiveSpec.screenWidth))
    }

    public init(image: UIImage?, fallbackTitle: String, width: CGFloat = 156, showSpecCaption: Bool = false) {
        self.image = image
        self.fallbackTitle = fallbackTitle
        self.width = width
        self.showSpecCaption = showSpecCaption
    }

    public var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .trailing) {
                // Physical side crown button
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.40), Color(white: 0.18)], startPoint: .top, endPoint: .bottom))
                    .frame(width: max(4, width * 0.032), height: height * 0.17)
                    .offset(x: max(4, width * 0.025), y: -height * 0.06)

                // Outer frame
                RoundedRectangle(cornerRadius: cornerRadius + 7, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.25), Color(white: 0.10), Color(white: 0.18)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: width + 16, height: height + 16)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius + 7, style: .continuous)
                            .stroke(TVATheme.amber.opacity(0.38), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.75), radius: 14, x: 0, y: 8)

                // Display surface
                Group {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fill)
                    } else {
                        ZStack {
                            Color.black
                            VStack(spacing: 6) {
                                Image(systemName: "applewatch.watchface")
                                    .font(.system(size: width * 0.22))
                                    .foregroundStyle(TVATheme.amber)
                                Text(fallbackTitle)
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundStyle(TVATheme.cream)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(3)
                                    .padding(.horizontal, 8)
                                Text("240 × 280 V3")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(TVATheme.muted)
                            }
                        }
                    }
                }
                .frame(width: width, height: height)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(Color.white.opacity(0.10), lineWidth: 0.8)
                )
                .padding(8)
            }

            if showSpecCaption {
                Text("Redmi Watch 3 Active (M2235W1) • 240×280 px • R55")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(TVATheme.muted)
            }
        }
    }
}

public struct StatusPill: View {
    public let text: String
    public let color: Color
    public let icon: String?

    public init(_ text: String, color: Color, icon: String? = nil) {
        self.text = text
        self.color = color
        self.icon = icon
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.caption2.weight(.semibold))
            }
            Text(text)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(color.opacity(0.14), in: Capsule())
        .overlay(Capsule().stroke(color.opacity(0.36), lineWidth: 0.8))
    }
}

public struct TVACard<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(TVATheme.charcoal, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(TVATheme.hairline, lineWidth: 0.9)
            )
    }
}
