import SwiftUI

/// The privacy policy, readable offline. Keep it in step with Website/privacy.html.
struct PrivacyView: View {
    var body: some View {
        List {
            Section {
                Label("Your payslips stay on your iPhone", systemImage: "lock.iphone")
                    .font(.headline)
                Text("Payday Check does not collect, store or share your personal information. There's no account, no tracking and no server.")
                    .foregroundStyle(.secondary)
            }

            Section("What stays on your device") {
                Text("Payslip details you enter or scan, payslip photos and reminders are kept only in the app on this iPhone. They are included in your iPhone backups if you use iCloud Backup or a computer.")
            }

            Section("Camera and photos") {
                Text("The camera is used only when you tap Scan payslip. When you choose a photo, the app receives only that photo. Text is read on your iPhone and images are never uploaded.")
            }

            Section("Subscriptions") {
                Text("Apple processes payments and manages Payday Check Pro. The app only asks the App Store whether your subscription is active. It never sees your name, Apple Account or payment details.")
            }

            Section("Deleting your data") {
                Text("Delete a payslip from its screen or by swiping it on the main list. Deleting the app erases everything it stored.")
            }

            if let url = AppLinks.privacyPolicy {
                Section {
                    Link("Read the full privacy policy", destination: url)
                }
            }
        }
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack { PrivacyView() }
}
