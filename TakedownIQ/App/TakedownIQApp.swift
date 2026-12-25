import SwiftUI
import SwiftData

@main
struct TakedownIQApp: App {
    let container: ModelContainer

    init() {
        let schema = Schema([
            UserProfile.self, BreakdownResult.self, EventObservation.self,
            DrillItem.self, MatchRecord.self, WeighIn.self, StreakState.self, ChatMessage.self
        ])
        #if DEBUG
        // UI 测试使用内存库：每次启动都是干净状态，且不触碰 CloudKit。
        if ProcessInfo.processInfo.arguments.contains("-uiTest") {
            let config = ModelConfiguration("TakedownIQ", schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            container = (try? ModelContainer(for: schema, configurations: [config])) ?? {
                fatalError("Unable to create in-memory ModelContainer")
            }()
            return
        }
        #endif
        do {
            let config = ModelConfiguration("TakedownIQ", schema: schema, cloudKitDatabase: .private("iCloud.com.zzoutuo.TakedownIQ"))
            container = try ModelContainer(for: schema, configurations: [config])
        } catch {
            let config = ModelConfiguration("TakedownIQ", schema: schema)
            container = (try? ModelContainer(for: schema, configurations: [config])) ?? {
                fatalError("Unable to create ModelContainer: \(error)")
            }()
        }
    }

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .modelContainer(container)
                .environmentObject(FilmViewModel())
                .tint(.volt)
                .preferredColorScheme(.dark)
        }
    }
}
