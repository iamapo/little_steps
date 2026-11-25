import Shared
import SwiftUI

struct MonthlyGalleryView: View {
    let environment: AppEnvironment
    let holder: ViewModelHolder<DiaryViewModel, DiaryUiState>
    @State private var isCameraPresented = false
    @State private var editorRequest: EditorRequest?
    @State private var selectedMonth: Int32?

    private let columns = [GridItem(.adaptive(minimum: 150), spacing: 12)]

    var body: some View {
        let state = holder.state
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(state.monthlyPhotos, id: \.lifeMonth) { item in
                        Button {
                            selectedMonth = item.lifeMonth
                        } label: {
                            PhotoThumbnail(fileName: item.photo.fileName, maxPixelSize: 500)
                                .frame(minWidth: 0, maxWidth: .infinity)
                                .aspectRatio(3 / 4, contentMode: .fill)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .overlay(alignment: .bottomLeading) {
                                    Text("\(item.lifeMonth + 1). Monat")
                                        .font(.caption.bold())
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(.ultraThinMaterial, in: Capsule())
                                        .padding(6)
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Formatting.lifeMonth(item.lifeMonth))
                    }
                }
                .padding(.horizontal, 16)
            }
            .background(Color.appBackground)
            .overlay {
                if state.monthlyPhotos.isEmpty {
                    ContentUnavailableView {
                        Label("Noch keine Monatsfotos", systemImage: "camera.viewfinder")
                    } description: {
                        Text("Mach jeden Monat ein Foto in derselben Pose – die Kamera blendet das letzte Monatsfoto zum Vergleich ein.")
                    } actions: {
                        Button("Monatsfoto aufnehmen") { isCameraPresented = true }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle("Monatsfotos")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Monatsfoto aufnehmen", systemImage: "camera") { isCameraPresented = true }
                }
            }
            .fullScreenCover(isPresented: $isCameraPresented) {
                OverlayCameraView(overlayFileName: state.lastMonthlyPhoto?.fileName) { fileName in
                    isCameraPresented = false
                    if let fileName {
                        editorRequest = EditorRequest(type: .photo, initialFileName: fileName, isMonthlyPhoto: true)
                    }
                }
            }
            .sheet(item: $editorRequest) { request in
                EntryEditorView(environment: environment, childId: state.child?.id ?? "", request: request, overlayFileName: state.lastMonthlyPhoto?.fileName)
            }
            .fullScreenCover(item: $selectedMonth) { month in
                MonthlyPagerView(photos: state.monthlyPhotos, selection: month)
            }
        }
    }
}

extension Int32: @retroactive Identifiable {
    public var id: Int32 { self }
}

/// Swipe through the monthly photos to see the baby grow.
private struct MonthlyPagerView: View {
    let photos: [MonthlyPhoto]
    @State var selection: Int32
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            TabView(selection: $selection) {
                ForEach(photos, id: \.lifeMonth) { item in
                    VStack {
                        if let image = PhotoStore.shared.image(item.photo.fileName) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                        }
                        if !item.entry.note.isEmpty {
                            Text(item.entry.note)
                                .foregroundStyle(.secondary)
                                .padding()
                        }
                    }
                    .tag(item.lifeMonth)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .automatic))
            .navigationTitle(Formatting.lifeMonth(selection))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
        }
    }
}
