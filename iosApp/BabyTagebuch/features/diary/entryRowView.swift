import Shared
import SwiftUI

struct EntryRowView: View {
    let entry: Entry
    /// Enables pregnancy labels ("SSW 12+3", "Bauchfoto") for entries before birth.
    var child: Child?
    /// Set only for shared diaries; shows who added the entry and, if mixed, each photo.
    var authors: DiaryAuthors?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: Self.symbol(for: entry.type))
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 40, height: 40)
                    .background(Color.accentSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(headline)
                        .font(.headline)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        if let author {
                            Circle()
                                .fill(Self.color(for: author))
                                .frame(width: 8, height: 8)
                        }
                        Text(subtitle)
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            if !measurementTiles.isEmpty {
                HStack(spacing: 8) {
                    ForEach(measurementTiles, id: \.label) { tile in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tile.label)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(tile.value)
                                .font(.title3.monospacedDigit())
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Color.appBackground, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }
            if !entry.photos.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(entry.photos) { photo in
                            PhotoThumbnail(fileName: photo.fileName, maxPixelSize: 400)
                                .frame(width: entry.photos.count == 1 ? 220 : 120, height: entry.photos.count == 1 ? 220 : 120)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(alignment: .bottomTrailing) {
                                    if let author = photoAuthorMap[photo.id] {
                                        Text(author.initial)
                                            .font(.caption2.weight(.bold))
                                            .foregroundStyle(.white)
                                            .frame(width: 22, height: 22)
                                            .background(Self.color(for: author), in: Circle())
                                            .overlay(Circle().stroke(.white, lineWidth: 2))
                                            .padding(6)
                                            .accessibilityLabel("Foto von \(author.name)")
                                    }
                                }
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
            if let drawing = entry.drawing {
                HandwrittenNoteImage(base64: drawing)
                    .frame(maxWidth: .infinity, maxHeight: 160, alignment: .leading)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .task(id: entry.id) {
            if let coordinate = entry.coordinate {
                await PlaceNames.shared.resolve([coordinate])
            }
        }
    }

    /// Per-photo authors, only when the photos come from more than one person.
    private var photoAuthorMap: [String: DiaryAuthors.Author] {
        guard let authors else { return [:] }
        let photoAuthorMap = Dictionary(uniqueKeysWithValues: entry.photos.map { ($0.id, authors.author(photoId: $0.id)) })
        return Set(photoAuthorMap.values.map(\.isMe)).count > 1 ? photoAuthorMap : [:]
    }

    private static func color(for author: DiaryAuthors.Author) -> Color {
        author.isMe ? .accentColor : .partnerAccent
    }

    private var occurredAt: Date {
        Date(epochMillis: entry.occurredAt)
    }

    private var author: DiaryAuthors.Author? {
        authors?.author(entryId: entry.id)
    }

    /// "von Anna · SSW 34+0 · 30. Nov. 2026 · Oldenburg" – parts without data are left out.
    private var subtitle: String {
        [
            author.map { String(localized: "von \($0.name)") },
            child?.pregnancyWeek(at: occurredAt),
            occurredAt.formatted(date: .abbreviated, time: .omitted),
            entry.coordinate.flatMap { PlaceNames.shared.name(for: $0) },
        ]
        .compactMap { $0 }
        .joined(separator: " · ")
    }

    private var headline: String {
        if !entry.title.isEmpty {
            return entry.title
        }
        switch entry.type {
        case .measurement: return String(localized: "Messung")
        case .milestone: return String(localized: "Entdeckung")
        case .note: return String(localized: "Notiz")
        default:
            guard entry.isMonthlyPhoto else { return String(localized: "Foto") }
            return child?.isPrenatal(at: occurredAt) == true ? String(localized: "Bauchfoto") : String(localized: "Monatsfoto")
        }
    }

    private var measurementTiles: [(label: String, value: String)] {
        [
            entry.weightGrams.map { (String(localized: "Gewicht"), Formatting.weight(grams: $0.int32Value)) },
            entry.heightMm.map { (String(localized: "Größe"), Formatting.length(millimetres: $0.int32Value)) },
            entry.headCircumferenceMm.map { (String(localized: "Kopf"), Formatting.length(millimetres: $0.int32Value)) },
        ].compactMap { $0 }
    }

    static func symbol(for type: EntryType) -> String {
        switch type {
        case .measurement: return "ruler"
        case .milestone: return "sparkles"
        case .note: return "pencil.and.scribble"
        default: return "photo"
        }
    }
}
