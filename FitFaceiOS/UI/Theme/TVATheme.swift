import SwiftUI
import UIKit

/// Apple Human Interface Guidelines Dark Mode palette infused with
/// Time Variance Authority (TVA) retro-futuristic Amber & Burnt Orange accents.
public enum TVATheme {
    public static let background = Color(red: 0.055, green: 0.047, blue: 0.043)       // #0E0C0B
    public static let surface = Color(red: 0.102, green: 0.086, blue: 0.075)          // #1A1613
    public static let surfaceElevated = Color(red: 0.145, green: 0.122, blue: 0.102)  // #251F1A
    public static let border = Color(red: 0.290, green: 0.212, blue: 0.133).opacity(0.65)

    public static let amber = Color(red: 1.000, green: 0.620, blue: 0.133)            // #FF9E22
    public static let burntOrange = Color(red: 0.910, green: 0.365, blue: 0.016)      // #E85D04
    public static let cream = Color(red: 0.949, green: 0.878, blue: 0.714)            // #F2E0B6
    public static let mutedText = Color(red: 0.678, green: 0.608, blue: 0.525)        // #AD9B86

    public static let success = Color(red: 0.286, green: 0.808, blue: 0.486)
    public static let warning = Color(red: 1.000, green: 0.722, blue: 0.200)
    public static let danger = Color(red: 1.000, green: 0.267, blue: 0.227)           // #FF443A
}

/// Proportional Redmi Watch 3 Active (`240×280`, `R=55px` corner radius) hardware bezel preview.
public struct WatchBezelPreview: View {
    public let image: UIImage?
    public let fallbackTitle: String
    public let width: CGFloat
    public var showHardwareSpecs: Bool = false

    private var screenHeight: CGFloat {
        width * (CGFloat(RedmiWatch3ActiveSpec.screenHeight) / CGFloat(RedmiWatch3ActiveSpec.screenWidth))
    }

    private var scaledCornerRadius: CGFloat {
        width * (RedmiWatch3ActiveSpec.cornerRadiusPx / CGFloat(RedmiWatch3ActiveSpec.screenWidth))
    }

    public init(image: UIImage?, fallbackTitle: String, width: CGFloat = 156, showHardwareSpecs: Bool = false) {
        self.image = image
        self.fallbackTitle = fallbackTitle
        self.width = width
        self.showHardwareSpecs = showHardwareSpecs
    }

    public var body: some View {
        VStack(spacing: 8) {
            ZStack(alignment: .trailing) {
                // Physical side button on right bezel of Redmi Watch 3 Active
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.38), Color(white: 0.18)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: max(4, width * 0.032), height: screenHeight * 0.17)
                    .offset(x: max(4, width * 0.025), y: -screenHeight * 0.06)

                // Metallic case frame
                RoundedRectangle(cornerRadius: scaledCornerRadius + 7, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.26), Color(white: 0.11), Color(white: 0.20)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: width + 16, height: screenHeight + 16)
                    .overlay(
                        RoundedRectangle(cornerRadius: scaledCornerRadius + 7, style: .continuous)
                            .stroke(TVATheme.amber.opacity(0.35), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.6), radius: 14, x: 0, y: 8)

                // Exact 240x280 rounded display viewport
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
                                Text("240 × 280")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(TVATheme.mutedText)
                            }
                        }
                    }
                }
                .frame(width: width, height: screenHeight)
                .clipShape(RoundedRectangle(cornerRadius: scaledCornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: scaledCornerRadius, style: .continuous)
                        .stroke(Color.white.opacity(0.10), lineWidth: 0.8)
                )
                .padding(8)
            }

            if showHardwareSpecs {
                Text("Redmi Watch 3 Active (M2235W1) • 240×280 px • R55")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(TVATheme.mutedText)
            }
        }
    }
}

public struct StatusPill: View {
    public let text: String
    public let color: Color
    public let systemImage: String?

    public init(_ text: String, color: Color, systemImage: String? = nil) {
        self.text = text
        self.color = color
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.caption2.weight(.semibold))
            }
            Text(text)
                .font(.caption2.weight(.semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(color.opacity(0.14), in: Capsule())
        .overlay(Capsule().stroke(color.opacity(0.35), lineWidth: 0.8))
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
            .background(TVATheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(TVATheme.border, lineWidth: 0.9)
            )
    }
}
