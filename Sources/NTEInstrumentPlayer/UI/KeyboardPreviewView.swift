import NTEInstrumentPlayerCore
import SwiftUI

struct KeyboardPreviewView: View {
    let settings: PlaybackSettings
    let layout: LayoutMode

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                ForEach([PianoRow.tre, .mid, .bas]) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.displayName)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                        LazyVGrid(columns: columns, spacing: 6) {
                            ForEach(keys(for: row)) { key in
                                KeyPreviewCell(key: key, showsDegree: layout != .akaneGuitar)
                            }
                        }
                    }
                }
            }
        } label: {
            Label("Keyboard Layout", systemImage: "keyboard")
        }
    }

    private var columns: [GridItem] {
        let count = layout == .nte21Natural ? 7 : 12
        return Array(repeating: GridItem(.flexible(minimum: 42), spacing: 6), count: count)
    }

    private func keys(for row: PianoRow) -> [PianoKey] {
        NTELayout.keys(for: layout, baseMidiNote: settings.baseMidiNoteForBAS1)[row] ?? []
    }
}

private struct KeyPreviewCell: View {
    let key: PianoKey
    let showsDegree: Bool

    var body: some View {
        VStack(spacing: 2) {
            if showsDegree {
                Text(key.degreeLabel)
                    .font(.caption2.weight(.semibold))
            }
            Text(key.keyboardLabel)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
            Text(key.noteName)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 48)
        .padding(.vertical, 5)
        .background(background)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(key.noteName), key \(key.keyboardLabel)")
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.secondary.opacity(0.18), lineWidth: 1)
        )
    }

    private var background: Color {
        switch key.modifier {
        case .none: Color(nsColor: .controlBackgroundColor)
        case .shift: Color.blue.opacity(0.12)
        case .control: Color.green.opacity(0.12)
        }
    }
}

private extension PianoRow {
    var displayName: String {
        switch self {
        case .tre: "Treble"
        case .mid: "Middle"
        case .bas: "Bass"
        }
    }
}
