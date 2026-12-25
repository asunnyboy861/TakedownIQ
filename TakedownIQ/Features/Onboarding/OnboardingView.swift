import SwiftUI
import SwiftData

struct OnboardingView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var profiles: [UserProfile]
    @State private var page = 0
    @State private var level = WrestlerLevel.beginner
    @State private var position = WrestlerPosition.all
    @State private var weeksToEvent = 8.0
    @State private var weeklyDays = 4
    @State private var targetClassLB = 0
    @State private var generating = false
    @State private var showDemo = false
    @AppStorage("notif.daily.enabled") private var dailyReminderEnabled = false
    @AppStorage("notif.daily.minutes") private var dailyReminderMinutes = 17 * 60 + 30

    private let weightClasses = [106, 113, 120, 126, 132, 138, 144, 150, 157, 165, 175, 190, 215, 285]

    var body: some View {
        ZStack {
            Color.matBG.ignoresSafeArea()
            VStack(spacing: 20) {
                if page == 0 { valuePage } else { quizPage }
            }
            .padding(24)
        }
        .sheet(isPresented: $showDemo) {
            DemoBreakdownView(showsAddButton: false)
        }
    }

    private var valuePage: some View {
        VStack(spacing: 12) {
            Spacer()
            Text("FILM")
                .font(.system(size: 64, weight: .heavy)).foregroundStyle(Color.volt)
            Text("FIX")
                .font(.system(size: 64, weight: .heavy)).foregroundStyle(Color.matSuccess)
            Text("WIN")
                .font(.system(size: 64, weight: .heavy)).foregroundStyle(Color.matDanger)
            Spacer()
            Text("Your AI wrestling coach watches your film and tells you exactly which 2 seconds you lost — and the drill that fixes it. No account needed. Watch a sample breakdown before you commit.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                withAnimation { page = 1 }
            } label: {
                Text("GET STARTED")
            }
            .buttonStyle(VoltButtonStyle())
            Button {
                showDemo = true
            } label: {
                Text("SEE A SAMPLE BREAKDOWN FIRST")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.volt)
            }
        }
    }

    private var quizPage: some View {
        VStack(spacing: 12) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Your season,\n4 quick taps.")
                        .font(.largeTitle.weight(.heavy))
                    questionLabel("Where do you want to get better?")
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        ForEach(WrestlerPosition.allCases) { p in
                            choiceChip(title: p.rawValue, selected: position == p) { position = p }
                        }
                    }
                    questionLabel("How long have you been wrestling?")
                    HStack(spacing: 8) {
                        ForEach(WrestlerLevel.allCases) { l in
                            choiceChip(title: l.rawValue, selected: level == l) { level = l }
                        }
                    }
                    questionLabel("Big event in \(Int(weeksToEvent)) weeks")
                    Slider(value: $weeksToEvent, in: 1...24, step: 1)
                        .tint(.volt)
                    questionLabel("Days per week")
                    Stepper("\(weeklyDays) days", value: $weeklyDays, in: 1...7)
                        .tint(.volt)
                    questionLabel("Weight class (optional)")
                    Menu {
                        Button("Not set") { targetClassLB = 0 }
                        ForEach(weightClasses, id: \.self) { weight in
                            Button("\(weight) lb") { targetClassLB = weight }
                        }
                    } label: {
                        HStack {
                            Text(targetClassLB > 0 ? "\(targetClassLB) lb" : "Choose your class")
                                .foregroundStyle(targetClassLB > 0 ? Color.primary : Color.volt)
                            Spacer()
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(12)
                        .background(Color.matSurface, in: RoundedRectangle(cornerRadius: 12))
                    }
                    Text("Used by Safe Cut to keep your weight cut at or under 1% per week.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
            Button(action: finish) {
                if generating {
                    ProgressView().tint(.black)
                } else {
                    Text("BUILD MY PLAN")
                }
            }
            .buttonStyle(VoltButtonStyle())
            .disabled(generating)
        }
    }

    private func questionLabel(_ text: String) -> some View {
        Text(text).font(.headline).foregroundStyle(Color.volt)
    }

    private func choiceChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(.subheadline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.caption)
            }
            .padding(12)
            .background(selected ? Color.volt.opacity(0.15) : Color.matSurface, in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(selected ? Color.volt : Color.white.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
    }

    private func finish() {
        generating = true
        let profile = profiles.first ?? {
            let p = UserProfile()
            modelContext.insert(p)
            return p
        }()
        profile.level = level
        profile.position = position
        profile.weeksToEvent = Int(weeksToEvent)
        profile.weeklyDays = weeklyDays
        profile.weightClassLB = Double(targetClassLB)
        profile.onboarded = true
        try? modelContext.save()

        Task {
            let plan = await generatePlan(profile: profile)
            let today = Calendar.current.startOfDay(for: .now)
            for (index, drill) in plan.drills.enumerated() {
                let item = DrillItem()
                item.day = today
                item.title = drill.title
                item.minutes = drill.minutes
                item.focusRaw = drill.focus
                item.cue = drill.cue
                item.order = index
                modelContext.insert(item)
            }
            try? modelContext.save()

            // 首次进入就建立真实留存回路：请求通知权限并默认开启每日训练提醒。
            let granted = await NotificationManager.shared.requestAuthorization()
            if granted {
                await NotificationManager.shared.applyDailyDrill(
                    enabled: true,
                    hour: dailyReminderMinutes / 60,
                    minute: dailyReminderMinutes % 60
                )
                await MainActor.run { dailyReminderEnabled = true }
            }
            await MainActor.run { generating = false }
        }
    }

    /// 首次进入必须快：Apple Intelligence 6 秒内没给出计划就直接用模板，避免新用户卡在转圈。
    private func generatePlan(profile: UserProfile) async -> DrillPlanDraft {
        guard AppleAICoach.available else { return PlanTemplates.todayPlan(profile: profile) }
        let aiPlan: DrillPlanDraft? = await withTaskGroup(of: DrillPlanDraft?.self) { group in
            group.addTask { try? await AppleAICoach.todayPlan(profile: profile) }
            group.addTask {
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                return nil
            }
            var value: DrillPlanDraft?
            for await item in group {
                if let item {
                    value = item
                    break
                }
            }
            group.cancelAll()
            return value
        }
        return aiPlan ?? PlanTemplates.todayPlan(profile: profile)
    }
}
