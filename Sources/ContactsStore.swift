import Contacts
import ContactsUI
import SwiftUI

@MainActor
class ContactsStore: ObservableObject {
    @Published var contacts: [CNContact] = []
    @Published var authorizationStatus: CNAuthorizationStatus = .notDetermined
    @Published var errorMessage: String?

    private let store = CNContactStore()

    static let fetchKeys: [CNKeyDescriptor] = [
        CNContactIdentifierKey as CNKeyDescriptor,
        CNContactGivenNameKey as CNKeyDescriptor,
        CNContactFamilyNameKey as CNKeyDescriptor,
        CNContactMiddleNameKey as CNKeyDescriptor,
        CNContactNamePrefixKey as CNKeyDescriptor,
        CNContactNameSuffixKey as CNKeyDescriptor,
        CNContactNicknameKey as CNKeyDescriptor,
        CNContactOrganizationNameKey as CNKeyDescriptor,
        CNContactJobTitleKey as CNKeyDescriptor,
        CNContactDepartmentNameKey as CNKeyDescriptor,
        CNContactPhoneNumbersKey as CNKeyDescriptor,
        CNContactEmailAddressesKey as CNKeyDescriptor,
        CNContactPostalAddressesKey as CNKeyDescriptor,
        CNContactUrlAddressesKey as CNKeyDescriptor,
        CNContactSocialProfilesKey as CNKeyDescriptor,
        CNContactInstantMessageAddressesKey as CNKeyDescriptor,
        CNContactBirthdayKey as CNKeyDescriptor,
        CNContactNonGregorianBirthdayKey as CNKeyDescriptor,
        CNContactDatesKey as CNKeyDescriptor,
        CNContactNoteKey as CNKeyDescriptor,
        CNContactImageDataKey as CNKeyDescriptor,
        CNContactThumbnailImageDataKey as CNKeyDescriptor,
        CNContactRelationsKey as CNKeyDescriptor,
        CNContactViewController.descriptorForRequiredKeys()
    ]

    func requestAccess() async {
        do {
            let granted = try await store.requestAccess(for: .contacts)
            authorizationStatus = CNContactStore.authorizationStatus(for: .contacts)
            if granted {
                await loadContacts()
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func loadContacts() async {
        do {
            var fetched: [CNContact] = []
            let request = CNContactFetchRequest(keysToFetch: Self.fetchKeys)
            request.sortOrder = .givenName
            try store.enumerateContacts(with: request) { contact, _ in
                fetched.append(contact)
            }
            contacts = fetched
        } catch {
            errorMessage = "Failed to load contacts: \(error.localizedDescription)"
        }
    }

    func deleteContacts(_ contactsToDelete: [CNContact]) async throws {
        let saveRequest = CNSaveRequest()
        for contact in contactsToDelete {
            let mutable = contact.mutableCopy() as! CNMutableContact
            saveRequest.delete(mutable)
        }
        try store.execute(saveRequest)
        await loadContacts()
    }

    func saveContact(_ contact: CNMutableContact) async throws {
        let saveRequest = CNSaveRequest()
        saveRequest.add(contact, toContainerWithIdentifier: nil)
        try store.execute(saveRequest)
        await loadContacts()
    }

    func updateContact(_ contact: CNMutableContact) async throws {
        let saveRequest = CNSaveRequest()
        saveRequest.update(contact)
        try store.execute(saveRequest)
        await loadContacts()
    }
}
