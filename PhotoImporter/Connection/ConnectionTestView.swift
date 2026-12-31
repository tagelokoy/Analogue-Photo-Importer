#if os(iOS)
import SwiftUI
import UIKit

/// Shows what iPadOS tells the app when a card or a camera is plugged in.
struct ConnectionTestView: View {
    let detector: CameraDetector
    let model: FujifilmModel

    @Environment(\.dismiss) private var dismiss
    @State private var hasCopied = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if detector.isRunning {
                        Label("Testen kjører", systemImage: "dot.radiowaves.left.and.right")
                    } else {
                        Button("Start testen") { detector.start() }
                            .font(.headline)
                    }
                } footer: {
                    Text("""
                    1. Start testen, og svar ja hvis iPaden spør om tilgang.
                    2. Koble til kortleseren med kortet i. Vent 20 sekunder, og dra den ut.
                    3. Koble kameraet til med kabel og slå det på. Vent 20 sekunder.
                    4. Trykk Kopier, og lim inn resultatet i chatten med Claude.
                    """)
                }

                Section("Resultat") {
                    LabeledContent("Kortet fra sist", value: model.rememberedCardStatus)
                    if detector.lines.isEmpty {
                        Text("Ingenting ennå").foregroundStyle(.secondary)
                    }
                    ForEach(Array(detector.lines.enumerated()), id: \.offset) { _, line in
                        Text(line).font(.footnote.monospaced()).textSelection(.enabled)
                    }
                }
            }
            .navigationTitle("Test av tilkobling")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Lukk") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(hasCopied ? "Kopiert" : "Kopier") {
                        UIPasteboard.general.string = (["Kortet fra sist: \(model.rememberedCardStatus)"] + detector.lines)
                            .joined(separator: "\n")
                        hasCopied = true
                    }
                }
            }
            .onChange(of: detector.lines.count) { hasCopied = false }
        }
    }
}
#endif
