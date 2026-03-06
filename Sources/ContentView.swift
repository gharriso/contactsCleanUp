import SwiftUI
import Contacts

struct ContentView: View {
    @StateObject private var contactsStore = ContactsStore()

    var body: some View {
        TabView {
            BulkArchiveView()
                .tabItem {
                    Label("Archive", systemImage: "archivebox")
                }

            ConsolidateView()
                .tabItem {
                    Label("Consolidate", systemImage: "person.2")
                }
        }
        .environmentObject(contactsStore)
        .task {
            await contactsStore.requestAccess()
        }
    }
}
