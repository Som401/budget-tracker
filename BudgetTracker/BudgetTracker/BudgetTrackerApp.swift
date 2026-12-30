import SwiftUI

@main
struct BudgetTrackerApp: App {
    @StateObject private var store = Store.shared
    @StateObject private var backup = Backup.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(backup)
                .tint(Theme.accent)
        }
        .onChange(of: phase) { _, now in
            if now == .background { backup.runIfNeeded(store) }
        }
    }
}

extension Store {
    static let shared: Store = {
        #if DEBUG
        if let demo = Demo.store() { return demo }
        #endif
        return Store(folder: URL.documentsDirectory)
    }()
}

struct RootView: View {
    enum Tab: Hashable { case month, activity }

    @EnvironmentObject private var store: Store
    @State private var tab = Tab.month
    @State private var month = BudgetMonth(index: 0)
    @State private var filter = ActivityFilter()
    @State private var adding = false

    var body: some View {
        TabView(selection: $tab) {
            MonthView(month: $month) { category in
                filter = ActivityFilter(category: category)
                tab = .activity
            }
            .tabItem { Label("Month", systemImage: "calendar") }
            .tag(Tab.month)

            ActivityView(month: $month, filter: $filter)
                .tabItem { Label("Activity", systemImage: "list.bullet") }
                .tag(Tab.activity)
        }
        .overlay(alignment: .bottomTrailing) { addButton.ignoresSafeArea() }
        .onAppear {
            if month.index == 0 { month = store.data.calendar.month(containing: .today) }
            #if DEBUG
            Demo.open(tab: &tab, adding: &adding)
            #endif
        }
        .sheet(isPresented: $adding) { PaymentForm(mode: .add) }
        .alert("Something went wrong", isPresented: Binding(get: { store.problem != nil }, set: { if !$0 { store.problem = nil } })) {
            Button("OK") {}
        } message: {
            Text(store.problem ?? "")
        }
    }

    private var addButton: some View {
        Button { adding = true } label: {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.onAccent)
                .frame(width: 60, height: 60)
                .background(Theme.accent, in: .circle)
                .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
        }
        .accessibilityLabel("Add a payment")
        .padding(.trailing, 20)
        .padding(.bottom, -12)  // level with the floating tab bar
    }
}
