import SwiftUI
import UniformTypeIdentifiers

struct AnalogView: View {
    @State private var model = AnalogModel()
    @State private var isPicking = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        isPicking = true
                    } label: {
                        Label("Velg mappe med skanninger", systemImage: "folder")
                            .font(.headline)
                    }
                    .disabled(model.importing != nil)
                } footer: {
                    Text("Fikk du en zip-fil på e-post, lagre den i Filer og trykk på den først, så pakkes den ut.")
                }

                if model.isScanning { ProgressView("Leser mappen …") }

                if !model.rolls.isEmpty {
                    Section("Filmruller") {
                        ForEach(model.rolls) { roll in
                            NavigationLink(value: roll.id) { RollRow(roll: roll) }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Analog")
            .navigationDestination(for: FilmRoll.ID.self) { id in
                if let index = model.rolls.firstIndex(where: { $0.id == id }) {
                    RollView(model: model, roll: $model.rolls[index])
                }
            }
        }
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [.folder]) { result in
            switch result {
            case .success(let url): model.open(url)
            case .failure(let error): model.errorMessage = error.localizedDescription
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
}

private struct RollRow: View {
    let roll: FilmRoll

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(roll.displayName)
                Text(roll.remaining.isEmpty ? "Importert" : "\(roll.remaining.count) bilder")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: roll.remaining.isEmpty ? "checkmark.circle.fill" : "film")
        }
    }
}

private struct RollView: View {
    let model: AnalogModel
    @Binding var roll: FilmRoll

    @AppStorage("lastFilmStock") private var lastFilmStock = ""
    @AppStorage("albumName") private var albumName = "Analogue"

    private static let filmStocks = [
        "Kodak Portra 160", "Kodak Portra 400", "Kodak Portra 800", "Kodak Gold 200",
        "Kodak Ultramax 400", "Kodak Ektar 100", "Kodak ColorPlus 200", "Kodak Tri-X 400",
        "Fuji Superia 400", "Fuji C200", "Ilford XP2 Super 400", "Ilford HP5 Plus 400",
        "Ilford FP4 Plus 125", "Ilford Delta 3200", "CineStill 800T",
    ]

    private var isImporting: Bool { model.importing?.roll == roll.id }

    var body: some View {
        Form {
            Section {
                TextField("Navn på rullen", text: $roll.name, prompt: Text("Den med Mitsubishi"))
                DatePicker("Dato", selection: $roll.date, displayedComponents: .date)
                HStack {
                    TextField("Film", text: $roll.filmStock, prompt: Text("Kodak Portra 400"))
                    Menu {
                        ForEach(Self.filmStocks, id: \.self) { stock in
                            Button(stock) { roll.filmStock = stock }
                        }
                    } label: {
                        Label("Vanlige filmer", systemImage: "chevron.up.chevron.down")
                            .labelStyle(.iconOnly)
                    }
                    .fixedSize()
                }
                TextField("Album", text: $albumName, prompt: Text("Uten album"))
            } footer: {
                Text("Navn og film blir bildetekst i Bilder, så du kan søke på dem.")
            }
            .disabled(isImporting)

            Section {
                importControls
            }

            if let failures = model.failures[roll.id] {
                Section("Feilet") {
                    ForEach(failures) { failure in
                        VStack(alignment: .leading) {
                            Text(failure.name)
                            Text(failure.reason).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Section("\(roll.scans.count) skanninger") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 6)], spacing: 6) {
                    ForEach(roll.scans, id: \.self) { ScanThumbnail(url: $0) }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle(roll.displayName)
        .onAppear {
            if roll.filmStock.isEmpty { roll.filmStock = lastFilmStock }
        }
    }

    @ViewBuilder
    private var importControls: some View {
        if isImporting, let done = model.importing?.done {
            ProgressView(value: Double(done), total: Double(max(done, roll.remaining.count))) {
                Text("Importerer \(done) av \(roll.remaining.count)")
            }
        } else if roll.remaining.isEmpty {
            Label("Alle bildene er i Bilder", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        } else {
            Button("Importer \(roll.remaining.count) bilder") {
                lastFilmStock = roll.filmStock
                model.importRoll(roll.id, album: albumName)
            }
            .disabled(roll.name.trimmingCharacters(in: .whitespaces).isEmpty || model.importing != nil)
        }
    }
}

private struct ScanThumbnail: View {
    let url: URL
    @State private var image: CGImage?

    var body: some View {
        Color.secondary.opacity(0.15)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1).resizable().scaledToFill()
                }
            }
            .clipShape(.rect(cornerRadius: 6))
            .task { image = await Thumbnails.make(url, maxPixels: 300) }
            .accessibilityLabel(url.lastPathComponent)
    }
}
