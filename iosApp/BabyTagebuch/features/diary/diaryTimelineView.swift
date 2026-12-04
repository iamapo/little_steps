import Shared
import SwiftUI

/// Wide layout (iPad): horizontal month timeline, entries of the selected month as cards below.
struct DiaryTimelineView<Header: View>: View {
    /// Newest month first, as in `DiaryUiState`.
    let sections: [DiarySection]
    let child: Child?
    let authors: DiaryAuthors?
    let onOpen: (Entry) -> Void
    let onDelete: (Entry) -> Void
    @ViewBuilder let header: Header
    /// Selected life month (-1 = pregnancy); nil follows the newest month.
    @State private var selectedMonth: Int?

    private let columns = [GridItem(.adaptive(minimum: 300), spacing: 16, alignment: .top)]

    var body: some View {
        let index = sections.firstIndex { Self.month(of: $0) == selectedMonth } ?? 0
        // One vertical scroll view, so the navigation title can show large like on the phone.
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.horizontal, 20)
                if !sections.isEmpty {
                    timeline(selected: index)
                    Text(Formatting.section(lifeMonth: sections[index].lifeMonth))
                        .font(.title2.weight(.semibold))
                        .padding(.horizontal, 20)
                        .padding(.bottom, 8)
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 16) {
                        ForEach(sections[index].entries) { entry in
                            card(for: entry)
                        }
                    }
                    .padding([.horizontal, .bottom], 20)
                }
            }
        }
    }

    /// Oldest on the left; opens scrolled to the newest month.
    private func timeline(selected: Int) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            ZStack(alignment: .top) {
                Rectangle()
                    .fill(Color.accentSoft)
                    .frame(height: 3)
                    .padding(.top, 10)
                    .padding(.horizontal, 40)
                HStack(spacing: 0) {
                    ForEach(sections.indices.reversed(), id: \.self) { i in
                        Button {
                            selectedMonth = Self.month(of: sections[i])
                        } label: {
                            timelinePoint(lifeMonth: sections[i].lifeMonth, isSelected: i == selected)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 12)
        }
        // Starts at the newest month; a short timeline stays left-aligned.
        .defaultScrollAnchor(.trailing, for: .initialOffset)
        .defaultScrollAnchor(.leading, for: .alignment)
        .padding(.vertical, 12)
    }

    private static func month(of section: DiarySection) -> Int {
        section.lifeMonth?.intValue ?? -1
    }

    private func timelinePoint(lifeMonth: KotlinInt?, isSelected: Bool) -> some View {
        let size: CGFloat = isSelected ? 22 : 14
        return VStack(spacing: 6) {
            Circle()
                // Pregnancy as an open ring, months after birth filled.
                .fill(lifeMonth == nil ? Color.appBackground : Color.accentColor)
                .stroke(Color.accentColor, lineWidth: lifeMonth == nil ? 3 : 0)
                .frame(width: size, height: size)
                .padding(4)
                .background(isSelected ? Color.accentSoft : .clear, in: Circle())
                .frame(height: 30)
            Text(lifeMonth.map { "\($0.intValue + 1). Monat" } ?? String(localized: "Schwangerschaft"))
                .font(.caption.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Color.accentColor : .secondary)
        }
        .frame(width: 96)
        .contentShape(Rectangle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func card(for entry: Entry) -> some View {
        Button {
            onOpen(entry)
        } label: {
            EntryRowView(entry: entry, child: child, authors: authors)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Bearbeiten", systemImage: "pencil") { onOpen(entry) }
            Button("Löschen", systemImage: "trash", role: .destructive) { onDelete(entry) }
        }
    }
}
