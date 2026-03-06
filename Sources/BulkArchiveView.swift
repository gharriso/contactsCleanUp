import SwiftUI
import Contacts

struct BulkArchiveView: View {
    @EnvironmentObject private var store: ContactsStore
    @State private var selectedIDs: Set<String> = []
    @State private var isArchiving = false
    @State private var archiveResult: ArchiveResult?
    @State private var showConfirmation = false
    @State private var searchText = ""

    private var filtered: [CNContact] {
        if searchText.isEmpty { return store.contacts }
        let q = searchText.lowercased()
        return store.contacts.filter {
            $0.givenName.lowercased().contains(q) ||
            $0.familyName.lowercased().contains(q) ||
            $0.organizationName.lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if store.authorizationStatus == .denied || store.authorizationStatus == .restricted {
                    ContentUnavailableView("Contacts Access Denied",
                        systemImage: "person.crop.circle.badge.xmark",
                        description: Text("Go to Settings → Privacy → Contacts to allow access."))
                } else if store.contacts.isEmpty {
                    ProgressView("Loading contacts…")
                } else {
                    contactList
                }
            }
            .navigationTitle("Bulk Archive")
            .searchable(text: $searchText, prompt: "Search contacts")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(selectedIDs.isEmpty ? "Select All" : "Deselect All") {
                        if selectedIDs.isEmpty {
                            selectedIDs = Set(filtered.map(\.identifier))
                        } else {
                            selectedIDs.removeAll()
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Archive (\(selectedIDs.count))") {
                        showConfirmation = true
                    }
                    .disabled(selectedIDs.isEmpty)
                    .tint(.red)
                }
            }
            .alert("Archive \(selectedIDs.count) contact(s)?", isPresented: $showConfirmation) {
                Button("Archive", role: .destructive) { Task { await archiveSelected() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Selected contacts will be saved as .vcf files in iCloud and removed from your Contacts.")
            }
            .overlay {
                if isArchiving {
                    ZStack {
                        Color.black.opacity(0.3).ignoresSafeArea()
                        VStack(spacing: 16) {
                            ProgressView()
                            Text("Archiving…")
                                .foregroundStyle(.white)
                        }
                        .padding(32)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                    }
                }
            }
            .sheet(item: $archiveResult) { result in
                ArchiveResultView(result: result)
            }
        }
    }

    private var contactList: some View {
        List(filtered, id: \.identifier, selection: $selectedIDs) { contact in
            ContactRow(contact: contact, isSelected: selectedIDs.contains(contact.identifier))
                .contentShape(Rectangle())
                .onTapGesture {
                    if selectedIDs.contains(contact.identifier) {
                        selectedIDs.remove(contact.identifier)
                    } else {
                        selectedIDs.insert(contact.identifier)
                    }
                }
        }
        .listStyle(.plain)
    }

    private func archiveSelected() async {
        isArchiving = true
        defer { isArchiving = false }

        let toArchive = store.contacts.filter { selectedIDs.contains($0.identifier) }

        guard let iCloudDir = VCFExporter.iCloudArchiveDirectory() else {
            archiveResult = ArchiveResult(
                savedURLs: [],
                error: "iCloud is not available. Make sure you're signed in to iCloud."
            )
            return
        }

        do {
            let urls = try VCFExporter.export(toArchive, to: iCloudDir)
            try await store.deleteContacts(toArchive)
            selectedIDs.removeAll()
            archiveResult = ArchiveResult(savedURLs: urls, error: nil)
        } catch {
            archiveResult = ArchiveResult(savedURLs: [], error: error.localizedDescription)
        }
    }
}

// MARK: - Subviews

struct ContactRow: View {
    let contact: CNContact
    let isSelected: Bool

    var body: some View {
        HStack {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(isSelected ? .blue : .secondary)
                .font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                Text(contact.fullName)
                    .font(.body)
                if !contact.organizationName.isEmpty {
                    Text(contact.organizationName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let phone = contact.phoneNumbers.first?.value.stringValue {
                    Text(phone)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

struct ArchiveResult: Identifiable {
    let id = UUID()
    let savedURLs: [URL]
    let error: String?
}

struct ArchiveResultView: View {
    let result: ArchiveResult
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let error = result.error {
                    Section("Error") {
                        Text(error).foregroundStyle(.red)
                    }
                } else {
                    Section("Archived \(result.savedURLs.count) contact(s)") {
                        ForEach(result.savedURLs, id: \.self) { url in
                            Text(url.lastPathComponent)
                                .font(.caption)
                        }
                    }
                    Section {
                        Text("Files saved to iCloud Drive → ContactsCleanUp → ArchivedContacts")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(result.error == nil ? "Archive Complete" : "Archive Failed")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Helpers

extension CNContact {
    var fullName: String {
        let parts = [namePrefix, givenName, middleName, familyName, nameSuffix]
            .filter { !$0.isEmpty }
        let name = parts.joined(separator: " ")
        return name.isEmpty ? (organizationName.isEmpty ? "No Name" : organizationName) : name
    }
}
