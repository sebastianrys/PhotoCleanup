import SwiftUI

/// Sheet for choosing which photos to review and in what order.
/// Changes apply only when you tap Apply, so the queue reloads once.
struct FilterView: View {
    @Environment(PhotoLibrary.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var draft: PhotoFilter

    init(filter: PhotoFilter) {
        _draft = State(initialValue: filter)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Show") {
                    Picker("Show", selection: $draft.kind) {
                        ForEach(PhotoFilter.Kind.allCases) { kind in
                            Label(kind.title, systemImage: kind.systemImage).tag(kind)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section {
                    Picker("Order", selection: $draft.order) {
                        ForEach(PhotoFilter.Order.allCases) { order in
                            Text(order.title).tag(order)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } header: {
                    Text("Order")
                } footer: {
                    if draft.order == .largest {
                        Text("Biggest files first, so each swipe frees the most space. Measuring sizes can take a few seconds on a large library.")
                    }
                }

                Section {
                    Picker("Taken", selection: $draft.age) {
                        ForEach(PhotoFilter.Age.allCases) { age in
                            Text(age.title).tag(age)
                        }
                    }
                    Toggle("Skip Favorites", isOn: $draft.skipFavorites)
                } footer: {
                    Text("Skip Favorites hides anything you've hearted in the Photos app.")
                }

                Section {
                    Button("Reset to Default") { draft = PhotoFilter() }
                        .disabled(draft.isDefault)
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        library.apply(draft)
                        dismiss()
                    }
                    .bold()
                }
            }
        }
    }
}
