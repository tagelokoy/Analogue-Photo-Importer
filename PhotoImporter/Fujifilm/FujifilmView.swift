import SwiftUI
import UniformTypeIdentifiers

struct FujifilmView: View {
    let edge: EdgeState

    private enum PickerTarget { case card, storage }

    @State private var model = FujifilmModel()
    @State private var pickerTarget = PickerTarget.card
    @State private var isPicking = false
    @AppStorage("fujifilmAlbum") private var album = "X-T5"
    @Environment(\.scenePhase) private var scenePhase
    #if os(iOS)
    @State private var detector = CameraDetector()
    @State private var isTesting = false
    #endif

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Fujifilm")
                #if os(iOS)
                .toolbar {
                    if case .start = model.phase {
                        ToolbarItem(placement: .primaryAction) {
                            Button("Test tilkobling", systemImage: "cable.connector") { isTesting = true }
                        }
                    }
                }
                #endif
        }
        .onChange(of: model.edge, initial: true) { _, snapshot in
            #if DEBUG
            if ProcessInfo.processInfo.environment["PHOTOIMPORTER_EDGE"] != nil { return }
            #endif
            edge.show(snapshot)
        }
        .task { await model.watchCard() }
        #if os(iOS)
        .sheet(isPresented: $isTesting) {
            ConnectionTestView(detector: detector, model: model)
        }
        .onAppear {
            if CameraDetector.isEnabled { detector.start() }
        }
        .onChange(of: detector.deviceName) { model.detectedDevice = detector.deviceName }
        #endif
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [.folder]) { result in
            switch (result, pickerTarget) {
            case (.success(let url), .card): model.openCard(url)
            case (.success(let url), .storage): model.storage.choose(url)
            case (.failure(let error), _): model.errorMessage = error.localizedDescription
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
        .onChange(of: scenePhase) {
            if scenePhase == .active { model.storage.reconnect() }
        }
        #if DEBUG
        .task {
            // Lets automated tests open the app with a prepared card.
            let environment = ProcessInfo.processInfo.environment
            if let path = environment["PHOTOIMPORTER_STORAGE"] { model.storage.choose(URL(filePath: path)) }
            if let path = environment["PHOTOIMPORTER_CARD"] { model.openCard(URL(filePath: path)) }
        }
        #endif
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .start:
            startView
        case .scanning(let found):
            ProgressView(found == 0 ? "Leser kortet …" : "Leser kortet … \(found) filer")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .review:
            reviewView
        case .importing(let progress):
            ImportingView(progress: progress, cancel: model.cancel)
        case .finished(let report):
            ReportView(report: report, notImported: model.notImportedCount, isInICloud: model.storage.isInICloud, retry: model.reviewAgain, done: model.reset)
        }
    }

    private func pick(_ target: PickerTarget) {
        pickerTarget = target
        isPicking = true
    }

    // MARK: - Start

    private var startView: some View {
        Form {
            Section {
                if model.isLastCardConnected {
                    Button {
                        model.reopenLastCard()
                    } label: {
                        Label("Åpne kortet som er tilkoblet", systemImage: "sdcard.fill")
                            .font(.headline)
                    }
                }
                Button {
                    pick(.card)
                } label: {
                    Label("Velg minnekort", systemImage: "sdcard")
                        .font(.headline)
                }
                #if os(iOS)
                if let name = detector.deviceName {
                    LabeledContent("Funnet av iPaden", value: name)
                }
                #endif
            } footer: {
                Text("Sett kortet i en kortleser, velg det under Steder og trykk Åpne. Appen endrer eller sletter aldri noe på kortet.")
            }
            storageSection
        }
        .formStyle(.grouped)
    }

    private var storageSection: some View {
        Section {
            LabeledContent {
                Button(model.storage.name == nil ? "Velg" : "Endre") { pick(.storage) }
            } label: {
                Label(model.storage.name ?? "Ikke valgt", systemImage: model.storage.isInICloud ? "icloud" : "externaldrive")
                if model.storage.name != nil, !model.storage.isAvailable {
                    Text("Ikke tilkoblet")
                }
            }
        } header: {
            Text("Lagringsmappe")
        } footer: {
            #if os(iOS)
            Text("Velg en innboks i iCloud Drive, så flytter Photo Importer på Mac-en RAW og video til grading videre til disken din.")
            #else
            Text("RAW legges i RAF, og video til grading i ColorLab/Footage, i en mappe for hver dag.")
            #endif
        }
    }

    // MARK: - Review

    private var reviewView: some View {
        Form {
            if model.scan.items.isEmpty {
                ContentUnavailableView(
                    "Ingen bilder eller video",
                    systemImage: "sdcard",
                    description: Text("Fant ingenting å importere i «\(model.cardName)».")
                )
            } else {
                Section("På «\(model.cardName)»") {
                    ForEach(model.kindsOnCard) { kind in
                        KindRow(
                            kind: kind,
                            items: model.items(of: kind),
                            destination: model.destination(for: kind),
                            isOn: Binding(
                                get: { !model.disabledKinds.contains(kind) },
                                set: { isOn in
                                    if isOn { model.disabledKinds.remove(kind) } else { model.disabledKinds.insert(kind) }
                                }
                            )
                        )
                    }
                }

                if model.kindsOnCard.contains(.unknownVideo) {
                    Section {
                        Picker("Send usikker video til", selection: $model.unknownVideoDestination) {
                            Text(Destination.storage.title).tag(Destination.storage)
                            Text(Destination.photos.title).tag(Destination.photos)
                        }
                    } footer: {
                        Text("Disse videoene mangler Fujifilms merking, så appen vet ikke om de trenger grading.")
                    }
                }

                if model.alreadyImportedCount > 0 {
                    Section {
                        Toggle("Hopp over \(model.alreadyImportedCount) som er importert før", isOn: $model.skipsImported)
                    }
                }

                storageSection

                Section {
                    LabeledContent("Album i Bilder-appen") {
                        TextField("Album", text: $album, prompt: Text("Uten album"))
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                    }
                }
            }

            if !model.scan.unreadable.isEmpty {
                Section {
                    Label("\(model.scan.unreadable.count) filer kunne ikke leses. Ikke tøm kortet før du har sjekket dem.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
        }
        .formStyle(.grouped)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Avbryt", action: model.reset)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !model.scan.items.isEmpty { importBar }
        }
    }

    private var importBar: some View {
        let count = model.jobs.count
        let blocker = model.blocker
        return VStack(spacing: 8) {
            if let blocker {
                Text(blocker)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Button {
                model.startImport(album: album)
            } label: {
                Text(count == 1 ? "Importer 1 fil" : "Importer \(count) filer")
                    .frame(maxWidth: 360)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(blocker != nil)
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(.bar)
    }
}

private struct KindRow: View {
    let kind: MediaKind
    let items: [CardItem]
    let destination: Destination
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(items.count) \(kind.title)")
                    Text("\(size) → \(destination.title)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } icon: {
                Image(systemName: kind.symbol)
                    .foregroundStyle(Color(.sRGB, red: kind.color.red, green: kind.color.green, blue: kind.color.blue))
            }
        }
        .disabled(items.isEmpty)
    }

    private var size: String {
        items.reduce(0) { $0 + $1.size }.formatted(.byteCount(style: .file))
    }
}

private struct ImportingView: View {
    let progress: ImportProgress
    let cancel: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            ProgressView(value: progress.fraction) {
                Text("Importerer \(min(progress.finishedFiles + 1, progress.totalFiles)) av \(progress.totalFiles)")
                    .font(.headline)
            } currentValueLabel: {
                Text(progress.currentName)
            }
            .monospacedDigit()
            Text("La appen være åpen, og ikke koble fra kortet eller disken.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Stopp", role: .cancel, action: cancel)
        }
        .frame(maxWidth: 420)
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ReportView: View {
    let report: ImportReport
    let notImported: Int
    let isInICloud: Bool
    let retry: () -> Void
    let done: () -> Void

    var body: some View {
        Form {
            Section {
                Label {
                    Text(title).font(.headline)
                } icon: {
                    Image(systemName: report.isComplete ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(report.isComplete ? .green : .orange)
                }
                LabeledContent("Lagt i Bilder-appen", value: "\(report.toPhotos)")
                LabeledContent("Kopiert til lagringsmappen", value: "\(report.toStorage)")
                if report.alreadyInStorage > 0 {
                    LabeledContent("Lå der fra før", value: "\(report.alreadyInStorage)")
                }
                if report.notStarted > 0 {
                    LabeledContent("Ikke importert", value: "\(report.notStarted)")
                }
            } footer: {
                if report.toStorage > 0 {
                    Text(isInICloud
                        ? "Filene lastes nå opp til iCloud. Mac-en flytter dem videre når de er framme."
                        : "Kopiene i lagringsmappen er lest tilbake og er like originalene.")
                }
            }

            Section {
                if notImported == 0 {
                    Label("Alt på kortet er importert. Du kan formatere det i kameraet.", systemImage: "checkmark.shield")
                } else {
                    Label("Ikke formater kortet ennå. \(notImported) filer der er ikke importert.", systemImage: "exclamationmark.shield")
                        .foregroundStyle(.orange)
                }
            }

            if !report.failures.isEmpty {
                Section("Feilet") {
                    ForEach(report.failures) { failure in
                        VStack(alignment: .leading) {
                            Text(failure.name)
                            Text(failure.reason).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section {
                if !report.isComplete {
                    Button("Prøv resten på nytt", action: retry)
                }
                Button("Ferdig", action: done)
            }
        }
        .formStyle(.grouped)
    }

    private var title: String {
        if let reason = report.stoppedReason { return reason }
        if report.wasCancelled { return "Importen ble stoppet" }
        return report.failures.isEmpty ? "Alt er importert" : "\(report.failures.count) filer feilet"
    }
}
