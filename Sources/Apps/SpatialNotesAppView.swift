import Foundation
import Observation
import SwiftUI

private struct SpatialNote: Identifiable, Codable, Equatable {
    var id = UUID()
    var text: String
    var isDone = false
}

@Observable
private final class NotesStore {
    var notes: [SpatialNote] {
        didSet { save() }
    }

    @ObservationIgnored private let key = "spatial.notes"

    init() {
        if let data = UserDefaults.standard.data(forKey: "spatial.notes"),
           let saved = try? JSONDecoder().decode([SpatialNote].self, from: data) {
            notes = saved
        } else {
            notes = [SpatialNote(text: "Drag a window by its title bar"),
                     SpatialNote(text: "Tilt your phone to see parallax")]
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(notes) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

struct SpatialNotesAppView: View {
    @State private var store = NotesStore()
    @State private var draft = ""

    private var trimmedDraft: String {
        draft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                SpatialField("New note or task", text: $draft, onSubmit: add)
                Button(action: add) {
                    Image(systemName: "plus.circle.fill").font(.title)
                }
                .disabled(trimmedDraft.isEmpty)
                .accessibilityLabel("Add note")
                .handTap(add)
            }

            if store.notes.isEmpty {
                ContentUnavailableView("No notes", systemImage: "note.text",
                                       description: Text("Add your first spatial note above."))
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(store.notes) { note in
                            row(note)
                        }
                    }
                }
                .handClipping()
            }
        }
        .padding(16)
    }

    private func row(_ note: SpatialNote) -> some View {
        HStack(spacing: 12) {
            Button {
                toggle(note)
            } label: {
                Image(systemName: note.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(note.isDone ? Color.green : Color.white)
            }
            .accessibilityLabel(note.isDone ? "Mark as not done" : "Mark as done")
            .handTap { toggle(note) }

            Text(note.text)
                .strikethrough(note.isDone)
                .opacity(note.isDone ? 0.5 : 1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                delete(note)
            } label: {
                Image(systemName: "trash").foregroundStyle(.red)
            }
            .accessibilityLabel("Delete note")
            .handTap { delete(note) }
        }
        .padding(14)
        .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func add() {
        guard !trimmedDraft.isEmpty else { return }
        Haptics.tap()
        withAnimation(.spring) {
            store.notes.insert(SpatialNote(text: trimmedDraft), at: 0)
        }
        draft = ""
    }

    private func toggle(_ note: SpatialNote) {
        guard let index = store.notes.firstIndex(of: note) else { return }
        Haptics.tap()
        store.notes[index].isDone.toggle()
    }

    private func delete(_ note: SpatialNote) {
        Haptics.heavy()
        withAnimation(.spring) {
            store.notes.removeAll { $0.id == note.id }
        }
    }
}
