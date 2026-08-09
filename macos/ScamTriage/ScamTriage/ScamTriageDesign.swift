import SwiftUI

enum ScamTriagePalette {
    static let brand = Color(red: 0.20, green: 0.34, blue: 0.78)
    static let safe = Color(red: 0.16, green: 0.48, blue: 0.31)
    static let warning = Color(red: 0.70, green: 0.42, blue: 0.08)
    static let danger = Color(red: 0.72, green: 0.22, blue: 0.23)
    static let uncertain = Color(red: 0.39, green: 0.43, blue: 0.50)

    static let canvas = Color(nsColor: .windowBackgroundColor)
    static let sidebar = Color(nsColor: .underPageBackgroundColor)
    static let card = Color(nsColor: .controlBackgroundColor)
    static let elevatedCard = Color(nsColor: .textBackgroundColor)
    static let hairline = Color(nsColor: .separatorColor)
    static let quietFill = Color.primary.opacity(0.035)
}

/// A single neutral grouping surface. The interface intentionally avoids
/// stacking or nesting these: typography and dividers do most of the work.
struct SurfaceCard<Content: View>: View {
    private let content: Content
    private let padding: CGFloat

    init(padding: CGFloat = 22, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ScamTriagePalette.card, in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .stroke(ScamTriagePalette.hairline.opacity(0.55), lineWidth: 0.5)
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
        VStack(alignment: .leading, spacing: 6) {
            if let eyebrow {
                Text(eyebrow.uppercased())
                    .font(.caption2.weight(.semibold))
                    .tracking(0.9)
                    .foregroundStyle(.tertiary)
            }
            Text(title)
                .font(.system(size: 28, weight: .semibold))
            Text(detail)
                .font(.callout)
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
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(title)
                .lineLimit(1)
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
    }
}

/// Kept for compact action surfaces outside the home screen. It is a plain
/// row rather than the former icon-tile feature card.
struct FeatureActionCard: View {
    let title: String
    let detail: String
    let systemImage: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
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
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.medium))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

struct SignalBadge: View {
    let title: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(ScamTriagePalette.warning)
                .frame(width: 5, height: 5)
            Text(title)
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
    }
}

struct UnderlineTab<Value: Hashable>: Identifiable {
    let value: Value
    let title: String
    var id: String { title }
}

struct UnderlineTabPicker<Value: Hashable>: View {
    @Binding var selection: Value
    let tabs: [UnderlineTab<Value>]

    var body: some View {
        HStack(spacing: 28) {
            ForEach(tabs) { tab in
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        selection = tab.value
                    }
                } label: {
                    VStack(spacing: 9) {
                        Text(tab.title)
                            .font(.callout.weight(selection == tab.value ? .semibold : .regular))
                            .foregroundStyle(selection == tab.value ? .primary : .secondary)
                        Rectangle()
                            .fill(selection == tab.value ? ScamTriagePalette.brand : .clear)
                            .frame(height: 2)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(ScamTriagePalette.hairline.opacity(0.55))
                .frame(height: 0.5)
        }
        .accessibilityElement(children: .contain)
    }
}

struct QuietMetric: View {
    let label: String
    let value: String
    var color: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(color)
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
        case .scam: "exclamationmark"
        case .suspicious: "exclamationmark"
        case .safe: "checkmark"
        case .uncertain: "questionmark"
        }
    }
}
