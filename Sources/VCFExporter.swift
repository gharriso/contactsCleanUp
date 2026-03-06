import Contacts
import Foundation

enum VCFExporter {
    /// Exports contacts to .vcf files in the app's iCloud Documents directory.
    /// Returns the URL of the directory where files were saved.
    static func export(_ contacts: [CNContact], to directory: URL) throws -> [URL] {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var saved: [URL] = []
        for contact in contacts {
            let data = try CNContactVCardSerialization.data(with: [contact])
            let name = sanitizedFilename(for: contact)
            let url = uniqueURL(in: directory, name: name, ext: "vcf")
            try data.write(to: url)
            saved.append(url)
        }
        return saved
    }

    static func iCloudArchiveDirectory() -> URL? {
        FileManager.default.url(forUbiquityContainerIdentifier: "iCloud.com.gharriso.ContactsCleanUp")?
            .appendingPathComponent("Documents/ArchivedContacts", isDirectory: true)
    }

    // MARK: - Helpers

    private static func sanitizedFilename(for contact: CNContact) -> String {
        let full = [contact.givenName, contact.familyName]
            .filter { !$0.isEmpty }
            .joined(separator: "_")
        let safe = full.isEmpty ? contact.identifier : full
        return safe
            .components(separatedBy: CharacterSet.alphanumerics.union(.init(charactersIn: "_-")).inverted)
            .joined(separator: "_")
    }

    private static func uniqueURL(in directory: URL, name: String, ext: String) -> URL {
        var url = directory.appendingPathComponent("\(name).\(ext)")
        var counter = 1
        while FileManager.default.fileExists(atPath: url.path) {
            url = directory.appendingPathComponent("\(name)_\(counter).\(ext)")
            counter += 1
        }
        return url
    }
}
