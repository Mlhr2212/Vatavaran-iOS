import SwiftUI

// MARK: - Card style

/// A soft card: rounded corners, a hairline edge, and a very light shadow.
struct CardStyle: ViewModifier {
    var fill: Color
    var padding: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(fill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Theme.divider.opacity(0.7), lineWidth: 0.5)
            )
            .shadow(color: Theme.ink.opacity(0.06), radius: 8, x: 0, y: 3)
    }
}

extension View {
    func card(fill: Color = Theme.surface, padding: CGFloat = 16) -> some View {
        modifier(CardStyle(fill: fill, padding: padding))
    }
}

// MARK: - Small pieces

struct Pill: View {
    let text: String
    let background: Color
    let foreground: Color

    var body: some View {
        Text(text)
            .font(AppFont.caption.weight(.semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(background, in: Capsule())
    }
}

/// A round icon button like the ones in the Figma headers.
struct RoundIconButton: View {
    let systemName: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .frame(width: 36, height: 36)
                .background(Theme.surface, in: Circle())
        }
        .accessibilityLabel(label)
    }
}

/// Shown when a request fails. Every screen that loads data uses this.
struct ErrorCard: View {
    let title: String
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: "exclamationmark.triangle")
                .font(AppFont.rowTitle)
                .foregroundStyle(Theme.ink)
            Text(message)
                .font(AppFont.secondary)
                .foregroundStyle(Theme.muted)
            Button("Try again", action: retry)
                .font(AppFont.body.weight(.semibold))
                .foregroundStyle(Theme.link)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// Temporary screen for tabs that are built in a later step.
struct ComingSoonView: View {
    let title: String
    let message: String
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(AppFont.pageTitle)
                .foregroundStyle(Theme.ink)
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: systemImage)
                    .font(.system(size: 28, weight: .regular))
                    .foregroundStyle(Theme.accent)
                Text(message)
                    .font(AppFont.body)
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.background)
    }
}

/// The six-band US air quality scale with a marker for the current reading.
struct AQIScaleBar: View {
    let aqi: Int

    private let bounds: [Double] = [0, 50, 100, 150, 200, 300, 500]

    /// Where the marker sits, from 0 (left) to 1 (right). Each band gets an equal share of the bar.
    private var fraction: CGFloat {
        let value = Double(min(max(aqi, 0), 500))
        var index = 0
        for i in 0..<6 where value >= bounds[i] {
            index = i
        }
        let low = bounds[index]
        let high = bounds[index + 1]
        let within = (value - low) / (high - low)
        return CGFloat((Double(index) + within) / 6)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                HStack(spacing: 4) {
                    ForEach(0..<6, id: \.self) { i in
                        Capsule()
                            .fill(Theme.aqiBands[i])
                            .frame(height: 6)
                    }
                }
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.teal)
                    .frame(width: 4, height: 14)
                    .offset(x: max(0, min(proxy.size.width - 4, proxy.size.width * fraction - 2)))
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}
