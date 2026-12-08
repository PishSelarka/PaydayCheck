import SwiftUI
import SwiftData
import StoreKit

@main
struct PaydayCheckApp: App {
    @State private var pro = ProAccess()
    private let container: ModelContainer
    private let isDemo: Bool
    private let transactionListener = ProAccess.listenForTransactions()

    init() {
        #if DEBUG
        if ScreenshotData.isEnabled {
            let memory = try! ModelContainer(for: PaySlip.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
            ScreenshotData.insert(into: memory.mainContext)
            container = memory
            isDemo = true
            let demoPro = ProAccess()
            demoPro.enableForScreenshots()
            _pro = State(initialValue: demoPro)
            return
        }
        #endif
        container = try! ModelContainer(for: PaySlip.self)
        isDemo = false
    }

    var body: some Scene {
        WindowGroup {
            DashboardView()
                .environment(pro)
                .subscriptionStatusTask(for: ProAccess.groupID) { state in
                    guard !isDemo else { return }
                    switch state {
                    case .success(let statuses): pro.update(from: statuses)
                    case .failure: pro.markStatusUnavailable()
                    case .loading: break
                    @unknown default: break
                    }
                }
        }
        .modelContainer(container)
    }
}
