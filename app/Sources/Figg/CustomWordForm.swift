import FiggConfig
import SwiftUI

/// Adds one entry to the custom word list. Nothing is saved until Add, so a
/// half-typed word never reaches config.yaml.
struct CustomWordForm: View {
    @EnvironmentObject var settings: AppSettings
    @State private var heard = ""
    @State private var write = ""
    /// Called after an entry was added.
    private let onAdd: () -> Void

    init(onAdd: @escaping () -> Void = {}) { self.onAdd = onAdd }

    var body: some View {
        HStack {
            TextField("figg typed", text: $heard, prompt: Text("figg typed"))
            Image(systemName: "arrow.right").foregroundStyle(.secondary)
            TextField("Should be", text: $write, prompt: Text("Should be"))
            Button("Add", action: add).disabled(isBlank(heard) || isBlank(write))
        }
        .labelsHidden()
        .textFieldStyle(.roundedBorder)
        .onSubmit(add)
    }

    private func isBlank(_ s: String) -> Bool { s.allSatisfy(\.isWhitespace) }

    private func add() {
        guard !isBlank(heard), !isBlank(write) else { return }
        settings.config.dictation.setWord(heard: heard, write: write)
        (heard, write) = ("", "")
        onAdd()
    }
}
