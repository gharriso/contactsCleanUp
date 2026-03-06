import Contacts

struct MergeProposal {
    /// All contacts being merged.
    let sources: [CNContact]
    /// The proposed merged contact, pre-populated with deduplicated fields.
    let merged: CNMutableContact
    /// Phone numbers with duplicates removed, paired with a keep flag.
    var phoneNumbers: [FieldChoice<CNLabeledValue<CNPhoneNumber>>]
    /// Email addresses with duplicates removed.
    var emailAddresses: [FieldChoice<CNLabeledValue<NSString>>]
    /// Postal addresses (unique by formatted value).
    var postalAddresses: [FieldChoice<CNLabeledValue<CNPostalAddress>>]
    /// URL addresses.
    var urlAddresses: [FieldChoice<CNLabeledValue<NSString>>]
}

struct FieldChoice<T>: Identifiable {
    let id = UUID()
    let value: T
    var keep: Bool = true
    let displayLabel: String
    let displayValue: String
}

enum ContactMerger {
    static func propose(merging contacts: [CNContact]) -> MergeProposal {
        guard !contacts.isEmpty else {
            fatalError("Need at least one contact to merge")
        }
        let merged = CNMutableContact()

        // --- Scalar fields: prefer first non-empty value ---
        merged.namePrefix    = contacts.first(where: { !$0.namePrefix.isEmpty })?.namePrefix ?? ""
        merged.givenName     = contacts.first(where: { !$0.givenName.isEmpty })?.givenName ?? ""
        merged.middleName    = contacts.first(where: { !$0.middleName.isEmpty })?.middleName ?? ""
        merged.familyName    = contacts.first(where: { !$0.familyName.isEmpty })?.familyName ?? ""
        merged.nameSuffix    = contacts.first(where: { !$0.nameSuffix.isEmpty })?.nameSuffix ?? ""
        merged.nickname      = contacts.first(where: { !$0.nickname.isEmpty })?.nickname ?? ""
        merged.organizationName = contacts.first(where: { !$0.organizationName.isEmpty })?.organizationName ?? ""
        merged.jobTitle      = contacts.first(where: { !$0.jobTitle.isEmpty })?.jobTitle ?? ""
        merged.departmentName = contacts.first(where: { !$0.departmentName.isEmpty })?.departmentName ?? ""
        merged.imageData     = contacts.first(where: { $0.imageData != nil })?.imageData

        // Birthday
        merged.birthday = contacts.first(where: { $0.birthday != nil })?.birthday
        merged.nonGregorianBirthday = contacts.first(where: { $0.nonGregorianBirthday != nil })?.nonGregorianBirthday

        // Note: concatenate unique notes
        let notes = contacts.map(\.note).filter { !$0.isEmpty }
        merged.note = Array(OrderedSet(notes)).joined(separator: "\n")

        // --- Phone numbers: deduplicate ---
        let allPhones = contacts.flatMap(\.phoneNumbers)
        let uniquePhones = deduplicatePhones(allPhones)

        // --- Email addresses: deduplicate case-insensitively ---
        let allEmails = contacts.flatMap(\.emailAddresses)
        let uniqueEmails = deduplicateEmails(allEmails)

        // --- Postal addresses: deduplicate by formatted string ---
        let allAddresses = contacts.flatMap(\.postalAddresses)
        let uniqueAddresses = deduplicatePostalAddresses(allAddresses)

        // --- URL addresses ---
        let allURLs = contacts.flatMap(\.urlAddresses)
        let uniqueURLs = deduplicateURLs(allURLs)

        // Apply all to merged contact so it's ready to save
        merged.phoneNumbers = uniquePhones
        merged.emailAddresses = uniqueEmails
        merged.postalAddresses = uniqueAddresses
        merged.urlAddresses = uniqueURLs

        let phoneChoices: [FieldChoice<CNLabeledValue<CNPhoneNumber>>] = uniquePhones.map { lv in
            FieldChoice(
                value: lv,
                displayLabel: CNLabeledValue<CNPhoneNumber>.localizedString(forLabel: lv.label ?? ""),
                displayValue: lv.value.stringValue
            )
        }

        let emailChoices: [FieldChoice<CNLabeledValue<NSString>>] = uniqueEmails.map { lv in
            FieldChoice(
                value: lv,
                displayLabel: CNLabeledValue<NSString>.localizedString(forLabel: lv.label ?? ""),
                displayValue: lv.value as String
            )
        }

        let addressChoices: [FieldChoice<CNLabeledValue<CNPostalAddress>>] = uniqueAddresses.map { lv in
            FieldChoice(
                value: lv,
                displayLabel: CNLabeledValue<CNPostalAddress>.localizedString(forLabel: lv.label ?? ""),
                displayValue: CNPostalAddressFormatter.string(from: lv.value, style: .mailingAddress)
            )
        }

        let urlChoices: [FieldChoice<CNLabeledValue<NSString>>] = uniqueURLs.map { lv in
            FieldChoice(
                value: lv,
                displayLabel: CNLabeledValue<NSString>.localizedString(forLabel: lv.label ?? ""),
                displayValue: lv.value as String
            )
        }

        return MergeProposal(
            sources: contacts,
            merged: merged,
            phoneNumbers: phoneChoices,
            emailAddresses: emailChoices,
            postalAddresses: addressChoices,
            urlAddresses: urlChoices
        )
    }

    // MARK: - Deduplication helpers

    private static func deduplicatePhones(
        _ phones: [CNLabeledValue<CNPhoneNumber>]
    ) -> [CNLabeledValue<CNPhoneNumber>] {
        var seen: Set<String> = []
        return phones.filter { lv in
            let key = PhoneNormalizer.canonicalKey(lv.value.stringValue)
            return seen.insert(key).inserted
        }
    }

    private static func deduplicateEmails(
        _ emails: [CNLabeledValue<NSString>]
    ) -> [CNLabeledValue<NSString>] {
        var seen: Set<String> = []
        return emails.filter { lv in
            let key = (lv.value as String).lowercased().trimmingCharacters(in: .whitespaces)
            return seen.insert(key).inserted
        }
    }

    private static func deduplicatePostalAddresses(
        _ addresses: [CNLabeledValue<CNPostalAddress>]
    ) -> [CNLabeledValue<CNPostalAddress>] {
        var seen: Set<String> = []
        return addresses.filter { lv in
            let key = CNPostalAddressFormatter.string(from: lv.value, style: .mailingAddress)
                .lowercased()
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return seen.insert(key).inserted
        }
    }

    private static func deduplicateURLs(
        _ urls: [CNLabeledValue<NSString>]
    ) -> [CNLabeledValue<NSString>] {
        var seen: Set<String> = []
        return urls.filter { lv in
            let key = (lv.value as String).lowercased().trimmingCharacters(in: .whitespaces)
            return seen.insert(key).inserted
        }
    }
}

/// Maintains insertion order while removing duplicates (like NSOrderedSet).
private struct OrderedSet<T: Hashable>: Sequence {
    private var set: Set<T> = []
    private var array: [T] = []

    mutating func append(_ value: T) {
        if set.insert(value).inserted {
            array.append(value)
        }
    }

    init(_ values: [T]) {
        for v in values { append(v) }
    }

    func makeIterator() -> IndexingIterator<[T]> { array.makeIterator() }
}
