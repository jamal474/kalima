import SwiftUI

/// Root view: sign-in, then the dashboard.
struct ContentView: View {
    @ObservedObject var auth = AuthManager.shared

    var body: some View {
        if auth.isLoggedIn {
            DashboardView()
        } else {
            LoginView()
        }
    }
}

#Preview {
    ContentView()
}
