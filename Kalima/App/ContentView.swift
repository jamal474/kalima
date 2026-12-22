import SwiftUI

/// Root view: the welcome screen once, then the dashboard.
struct ContentView: View {
    @ObservedObject var auth = AuthManager.shared

    var body: some View {
        if auth.isLoggedIn || auth.isGuest {
            DashboardView()
        } else {
            LoginView()
        }
    }
}

#Preview {
    ContentView()
}
