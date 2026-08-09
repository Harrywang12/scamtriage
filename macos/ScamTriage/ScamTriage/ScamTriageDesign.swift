import SwiftUI

enum ScamTriagePalette {
    static let brand = Color(red: 0.145, green: 0.388, blue: 0.922)
    static let safe = Color(red: 0.145, green: 0.529, blue: 0.314)
    static let warning = Color(red: 0.788, green: 0.478, blue: 0.063)
    static let danger = Color(red: 0.784, green: 0.267, blue: 0.267)
    static let uncertain = Color(red: 0.392, green: 0.455, blue: 0.545)

    static let canvas = Color(nsColor: .windowBackgroundColor)
    static let sidebar = Color(nsColor: .underPageBackgroundColor)
    static let card = Color(nsColor: .controlBackgroundColor)
    static let elevatedCard = Color(nsColor: .textBackgroundColor)
    static let hairline = Color(nsColor: .separatorColor)
}

struct SurfaceCard<Content: View>: View {
    private let content: Content
    private let padding: CGFloat

    init(padding: CGFloat = 20, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ScamTriagePalette.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(ScamTriagePalette.hairline.opacity(0.7), lineWidth: 1)
            }
    }
}

struct PageHeading: View {
    let eyebrow: String?
    let title: String
    let detail: String

    init(_ title: String, detail: String, eyebrow: String? = nil) {
        self.eyebrow = eyebrow
        self.title = title
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            if let eyebrow {
                Text(eyebrow.uppercased())
                    .font(.caption.weight(.bold))
                    .tracking(1.2)
                    .foregroundStyle(ScamTriagePalette.brand)
            }
            Text(title)
                .font(.system(size: 30, weight: .bold, design: .rounded))
            Text(detail)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

struct StatusPill: View {
    let title: String
    let color: Color
    let systemImage: String?

    init(_ title: String, color: Color, systemImage: String? = nil) {
        self.title = title
        self.color = color
        self.systemImage = systemImage
    }

    var body: some View {
        HStack(spacing: 7) {
            if let systemImage {
                Image(systemName: systemImage)
            } else {
                Circle()
                    .fill(color)
                    .frame(width: 8, height: 8)
            }
            Text(title)
                .lineLimit(1)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(color.opacity(0.11), in: Capsule())
        .accessibilityElement(children: .combine)
    }
}

struct FeatureActionCard: View {
    let title: String
    let detail: String
    let systemImage: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: systemImage)
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 42, height: 42)
                    .background(tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 11))

                VStack(alignment: .leading, spacing: 5) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Image(systemName: "arrow.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(tint)
            }
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 168, alignment: .leading)
            .background(ScamTriagePalette.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .stroke(ScamTriagePalette.hairline.opacity(0.7), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }
}

struct InformationRow: View {
    let icon: String
    let title: String
    let detail: String
    var tint: Color = ScamTriagePalette.brand
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 13) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 9))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct SignalBadge: View {
    let title: String
    let systemImage: String

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(ScamTriagePalette.warning)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(ScamTriagePalette.warning.opacity(0.1), in: Capsule())
    }
}

extension Verdict {
    var interfaceColor: Color {
        switch self {
        case .scam: ScamTriagePalette.danger
        case .suspicious: ScamTriagePalette.warning
        case .safe: ScamTriagePalette.safe
        case .uncertain: ScamTriagePalette.uncertain
        }
    }

    var interfaceIcon: String {
        switch self {
        case .scam: "exclamationmark.octagon.fill"
        case .suspicious: "exclamationmark.triangle.fill"
        case .safe: "checkmark.shield.fill"
        case .uncertain: "questionmark.diamond.fill"
        }
    }
}
