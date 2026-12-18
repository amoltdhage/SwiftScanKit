import PhotosUI
import SwiftUI
import SwiftScanKit

struct BusinessCardDemoScreen: View {
    @State private var selectedItem: PhotosPickerItem?
    @State private var card: BusinessCard?
    @State private var saveStatus: String?
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                PhotosPicker("Pick Business Card Photo", selection: $selectedItem, matching: .images)
            }

            if let errorMessage {
                Section("Error") {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }

            if let card {
                Section("Parsed Fields") {
                    LabeledContent("Name", value: card.name ?? "—")
                    LabeledContent("Title", value: card.title ?? "—")
                    LabeledContent("Company", value: card.company ?? "—")
                    LabeledContent("Emails", value: card.emails.joined(separator: ", "))
                    LabeledContent("Phones", value: card.phones.joined(separator: ", "))
                    LabeledContent("Websites", value: card.websites.joined(separator: ", "))
                    LabeledContent("Address", value: card.address ?? "—")
                }

                Section {
                    Button("Add to Contacts") {
                        Task {
                            do {
                                try await ContactExporter.saveToContacts(card)
                                saveStatus = "Saved to Contacts."
                            } catch {
                                saveStatus = error.localizedDescription
                            }
                        }
                    }
                    if let saveStatus {
                        Text(saveStatus).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Business Card")
        .onChange(of: selectedItem) { newItem in
            Task {
                guard let data = try? await newItem?.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else { return }
                do {
                    card = try await BusinessCardParser.parse(image: image)
                    errorMessage = nil
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}

struct IDCardDemoScreen: View {
    @State private var showPDF417Scanner = false
    @State private var selectedItem: PhotosPickerItem?
    @State private var selectedProfile: Int = 0
    @State private var idCard: IDCard?
    @State private var showRedacted = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section("Route A — AAMVA PDF417 Barcode") {
                Button("Scan Driver's License Barcode") {
                    showPDF417Scanner = true
                }
            }

            Section("Route B — Visual OCR Fallback") {
                Picker("Country Profile", selection: $selectedProfile) {
                    Text("US License").tag(0)
                    Text("India ID").tag(1)
                    Text("Generic").tag(2)
                }
                PhotosPicker("Pick ID Front Photo", selection: $selectedItem, matching: .images)
            }

            if let errorMessage {
                Section("Error") {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }

            if let idCard {
                let displayed = showRedacted ? idCard.redacted() : idCard
                Section("Parsed ID Card") {
                    Toggle("Redact Sensitive Fields", isOn: $showRedacted)
                    LabeledContent("Type", value: displayed.documentType.rawValue)
                    LabeledContent("Full Name", value: displayed.fullName ?? "—")
                    LabeledContent("Document #", value: displayed.documentNumber ?? "—")
                    LabeledContent("DOB", value: displayed.dateOfBirthString ?? "—")
                    LabeledContent("Expiry", value: displayed.expiryDateString ?? "—")
                    LabeledContent("Authority", value: displayed.issuingAuthority ?? "—")
                }
            }
        }
        .navigationTitle("ID Card Parser")
        .sheet(isPresented: $showPDF417Scanner) {
            NavigationStack {
                BarcodeScannerView(symbologies: [.pdf417]) { code in
                    guard let payload = code.payloadString else { return }
                    do {
                        idCard = try IDCardParser.parse(aamva: payload)
                        errorMessage = nil
                        showPDF417Scanner = false
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                }
                .navigationTitle("Scan PDF417")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showPDF417Scanner = false }
                    }
                }
            }
        }
        .onChange(of: selectedItem) { newItem in
            Task {
                guard let data = try? await newItem?.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else { return }
                let profile: IDCardProfile = switch selectedProfile {
                case 0: .us
                case 1: .india
                default: .generic
                }
                do {
                    idCard = try await IDCardParser.parse(image: image, profile: profile)
                    errorMessage = nil
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}

struct CameraCoreDemoScreen: View {
    @State private var cameraStatus = PermissionManager.status(for: .camera)
    @State private var session = CameraSession()
    @State private var isRunning = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 16) {
            // Recommended pre-permission explainer pattern
            VStack(alignment: .leading, spacing: 8) {
                Label("Camera Permission: \(cameraStatus.rawValue)", systemImage: "camera.circle")
                    .font(.headline)
                Text("SwiftScanKit never requests camera access on launch. Prompt users only when they start a camera workflow.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))

            CameraPreview(session: session)
                .frame(height: 300)
                .clipShape(RoundedRectangle(cornerRadius: 16))

            Button(isRunning ? "Stop Session" : "Start Camera Session") {
                Task {
                    if isRunning {
                        await session.stop()
                        isRunning = false
                    } else {
                        do {
                            try await session.start()
                            cameraStatus = PermissionManager.status(for: .camera)
                            isRunning = true
                            errorMessage = nil
                        } catch {
                            cameraStatus = PermissionManager.status(for: .camera)
                            errorMessage = error.localizedDescription
                        }
                    }
                }
            }
            .buttonStyle(.borderedProminent)

            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundStyle(.red)
            }
            Spacer()
        }
        .padding()
        .navigationTitle("Camera Core")
        .onDisappear {
            Task { await session.stop() }
        }
    }
}
