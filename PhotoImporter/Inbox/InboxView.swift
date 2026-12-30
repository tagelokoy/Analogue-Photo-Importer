#if os(macOS)
import SwiftUI
import UniformTypeIdentifiers

struct InboxView: View {
    private enum PickerTarget { case inbox, storage }

    @Bindable private var model = InboxModel.shared
    @State private var pickerTarget = PickerTarget.inbox
    @State private var isPicking = false

    var body: some View {
        Form {
            Section {
                folderRow("Innboks", folder: model.inbox, symbol: "icloud", target: .inbox)
                folderRow("Flyttes til", folder: model.storage, symbol: "externaldrive", target: .storage)
            } footer: {
                Text("Velg den samme mappen i iCloud Drive som du bruker som lagringsmappe på iPaden. RAF og video til grading flyttes til disken, og en fil slettes fra iCloud først når kopien er kontrollert.")
            }

            Section {
                LabeledContent {
                    Button("Tøm nå") { Task { await model.emptyInbox() } }
                        .disabled(!model.isSetUp || isMoving)
                } label: {
                    Label(model.statusText, systemImage: model.symbol)
                }
                Toggle("Start når jeg logger inn", isOn: Binding(
                    get: { model.startsAtLogin },
                    set: { model.setStartsAtLogin($0) }
                ))
            } footer: {
                Text("Innboksen tømmes hvert kvarter så lenge Photo Importer ligger i menylinjen, også når vinduet er lukket.")
            }

            if !model.failures.isEmpty {
                Section("Ble ikke flyttet") {
                    ForEach(model.failures) { failure in
                        VStack(alignment: .leading) {
                            Text(failure.name)
                            Text(failure.reason).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let url):
                (pickerTarget == .inbox ? model.inbox : model.storage).choose(url)
                Task { await model.emptyInbox() }
            case .failure(let error):
                model.errorMessage = error.localizedDescription
            }
        }
        .alert(
            "Noe gikk galt",
            isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })
        ) {
            Button("OK") {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private var isMoving: Bool {
        if case .moving = model.status { true } else { false }
    }

    private func folderRow(_ title: String, folder: SavedFolder, symbol: String, target: PickerTarget) -> some View {
        LabeledContent {
            Button(folder.name == nil ? "Velg" : "Endre") {
                pickerTarget = target
                isPicking = true
            }
        } label: {
            Label(title, systemImage: symbol)
            Text(folder.name ?? "Ikke valgt")
        }
    }
}

/// The menu behind the icon in the menu bar.
struct InboxMenu: View {
    private let model = InboxModel.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text(model.statusText)
        Button("Tøm innboksen nå") { Task { await model.emptyInbox() } }
            .disabled(!model.isSetUp)
        Divider()
        Button("Åpne Photo Importer") {
            NSApp.setActivationPolicy(.regular)
            openWindow(id: MainWindow.id)
            NSApp.activate()
        }
        Button("Avslutt Photo Importer") { NSApp.terminate(nil) }
    }
}
#endif
