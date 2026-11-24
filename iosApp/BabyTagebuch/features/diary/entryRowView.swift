import Shared
import SwiftUI

struct EntryRowView: View {
    let entry: Entry
    /// Enables pregnancy labels ("SSW 12+3", "Bauchfoto") for entries before birth.
    var child: Child?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Label {
                    Text(headline)
                        .font(.headline)
                } icon: {
                    Image(systemName: Self.symbol(for: entry.type))
                        .foregroundStyle(.tint)
                }
                Spacer()
                Text(dateLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if let summary = measurementSummary {
                Text(summary)
                    .font(.subheadline.monospacedDigit())
            }
            if !entry.photos.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(entry.photos) { photo in
                            PhotoThumbnail(fileName: photo.fileName, maxPixelSize: 400)
                                .frame(width: entry.photos.count == 1 ? 220 : 120, height: entry.photos.count == 1 ? 220 : 120)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
            }
            if !entry.note.isEmpty {
                Text(entry.note)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var occurredAt: Date {
        Date(epochMillis: entry.occurredAt)
    }

    private var dateLabel: String {
        let date = occurredAt.formatted(date: .abbreviated, time: .omitted)
        guard let week = child?.pregnancyWeek(at: occurredAt) else { return date }
        return "\(week) · \(date)"
    }

    private var headline: String {
        if !entry.title.isEmpty {
            return entry.title
        }
        switch entry.type {
        case .measurement: return String(localized: "Messung")
        case .milestone: return String(localized: "Entdeckung")
        default:
            guard entry.isMonthlyPhoto else { return String(localized: "Foto") }
            return child?.isPrenatal(at: occurredAt) == true ? String(localized: "Bauchfoto") : String(localized: "Monatsfoto")
        }
    }

    private var measurementSummary: String? {
        let parts = [
            entry.weightGrams.map { Formatting.weight(grams: $0.int32Value) },
            entry.heightMm.map { Formatting.length(millimetres: $0.int32Value) },
            entry.headCircumferenceMm.map { String(localized: "Kopf \(Formatting.length(millimetres: $0.int32Value))") },
        ].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    static func symbol(for type: EntryType) -> String {
        switch type {
        case .measurement: return "ruler"
        case .milestone: return "sparkles"
        default: return "photo"
        }
    }
}
