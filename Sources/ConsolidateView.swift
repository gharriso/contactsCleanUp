import SwiftUI
import Contacts

struct ConsolidateView: View {
    @EnvironmentObject private var store: ContactsStore
    @State private var groups: [[CNContact]] = []
    @State private var searchText = ""
    @State private var selectedGroup: [CNContact]?
    @State private var isScanning = false

    private var filteredGroups: [[CNContact]] {
        if searchText.isEmpty { return groups }
        let q = searchText.lowercased()
        return groups.filter { group in
            group.first { contact in contact.fullName.lowercased().contains(q) } != nil
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if isScanning {
                    ProgressView("Scanning for duplicates…")
                } else if groups.isEmpty {
                    ContentUnavailableView(
                        "No Duplicate Contacts",
                        systemImage: "person.2.slash",
                        description: Text("No contacts share the same name. Tap Scan to refresh.")
                    )
                } else {
                    duplicatesList
                }
            }
            .navigationTitle("Consolidate")
            .searchable(text: $searchText, prompt: "Search duplicates")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Scan") { Task { await scan() } }
                }
            }
            .task { await scan() }
            .sheet(item: Binding(
                get: { selectedGroup.map { GroupWrapper(contacts: $0) } },
                set: { selectedGroup = $0?.contacts }
            )) { wrapper in
                MergeDetailView(contacts: wrapper.contacts) {
                    selectedGroup = nil
                    Task { await scan() }
                }
            }
        }
    }

    private var duplicatesList: some View {
        List {
            ForEach(filteredGroups.indices, id: \.self) { i in
                let group = filteredGroups[i]
                Button {
                    selectedGroup = group
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(group[0].fullName)
                            .font(.headline)
                        Text("\(group.count) contacts with this name")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        let phones = group.flatMap { c in c.phoneNumbers.map { $0.value.stringValue } }
                        if !phones.isEmpty {
                            Text(phones.prefix(3).joined(separator: ", "))
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .foregroundStyle(.primary)
            }
        }
        .listStyle(.plain)
    }

    private func scan() async {
        isScanning = true
        defer { isScanning = false }
        await store.loadContacts()
        groups = findDuplicateGroups(in: store.contacts)
    }

    private func findDuplicateGroups(in contacts: [CNContact]) -> [[CNContact]] {
        var byName: [String: [CNContact]] = [:]
        for contact in contacts {
            let key = normalizedNameKey(contact)
            if !key.isEmpty {
                byName[key, default: []].append(contact)
            }
        }
        let dupes = byName.values.filter { $0.count > 1 }
        return dupes.sorted { a, b in a[0].fullName < b[0].fullName }
    }

    private func normalizedNameKey(_ contact: CNContact) -> String {
        let parts = [contact.givenName, contact.familyName]
            .map { $0.lowercased().trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return parts.joined(separator: " ")
    }
}

// MARK: - Helpers

private struct GroupWrapper: Identifiable {
    let id = UUID()
    let contacts: [CNContact]
}

// MARK: - Merge Detail View

struct MergeDetailView: View {
    let contacts: [CNContact]
    let onComplete: () -> Void

    @EnvironmentObject private var store: ContactsStore
    @State private var proposal: MergeProposal?
    @State private var isMerging = false
    @State private var errorMessage: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if let proposal = proposal {
                    mergeForm(proposal: Binding(
                        get: { proposal },
                        set: { self.proposal = $0 }
                    ))
                } else {
                    ProgressView("Preparing merge…")
                }
            }
            .navigationTitle("Merge Contacts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Create Merged") {
                        Task { await performMerge() }
                    }
                    .disabled(proposal == nil || isMerging)
                    .fontWeight(.semibold)
                }
            }
            .overlay {
                if isMerging {
                    ProgressView("Merging…")
                        .padding(32)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                }
            }
            .alert("Merge Failed", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .task { proposal = ContactMerger.propose(merging: contacts) }
    }

    @ViewBuilder
    private func mergeForm(proposal: Binding<MergeProposal>) -> some View {
        Form {
            Section {
                Text("A new contact named \"\(contacts[0].fullName) (merged)\" will be created with the fields you select below. The original contacts are left untouched — use Bulk Archive to remove them later.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Contacts Being Merged") {
                ForEach(contacts, id: \.identifier) { contact in
                    HStack {
                        Image(systemName: "person.circle")
                            .foregroundStyle(.secondary)
                        Text(contact.fullName)
                    }
                }
            }

            Section("Name (from first contact)") {
                Text(proposal.wrappedValue.merged.fullName)
                    .foregroundStyle(.secondary)
            }

            if !proposal.wrappedValue.phoneNumbers.isEmpty {
                Section("Phone Numbers") {
                    ForEach(proposal.phoneNumbers) { $choice in
                        Toggle(isOn: $choice.keep) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(choice.displayValue)
                                Text(choice.displayLabel)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            if !proposal.wrappedValue.emailAddresses.isEmpty {
                Section("Email Addresses") {
                    ForEach(proposal.emailAddresses) { $choice in
                        Toggle(isOn: $choice.keep) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(choice.displayValue)
                                Text(choice.displayLabel)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            if !proposal.wrappedValue.postalAddresses.isEmpty {
                Section("Addresses") {
                    ForEach(proposal.postalAddresses) { $choice in
                        Toggle(isOn: $choice.keep) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(choice.displayValue)
                                    .font(.caption)
                                Text(choice.displayLabel)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            if !proposal.wrappedValue.urlAddresses.isEmpty {
                Section("URLs") {
                    ForEach(proposal.urlAddresses) { $choice in
                        Toggle(isOn: $choice.keep) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(choice.displayValue)
                                Text(choice.displayLabel)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    private func performMerge() async {
        guard let p = proposal else { return }
        isMerging = true
        defer { isMerging = false }

        // Apply user's keep choices to the merged contact
        p.merged.phoneNumbers = p.phoneNumbers.filter(\.keep).map(\.value)
        p.merged.emailAddresses = p.emailAddresses.filter(\.keep).map(\.value)
        p.merged.postalAddresses = p.postalAddresses.filter(\.keep).map(\.value)
        p.merged.urlAddresses = p.urlAddresses.filter(\.keep).map(\.value)

        // Suffix the name so the merged contact is easy to spot and review
        if !p.merged.familyName.isEmpty {
            p.merged.familyName += " (merged)"
        } else if !p.merged.givenName.isEmpty {
            p.merged.givenName += " (merged)"
        } else {
            p.merged.organizationName += " (merged)"
        }

        do {
            // Save the merged contact — originals are left intact for manual review/deletion
            try await store.saveContact(p.merged)
            dismiss()
            onComplete()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

