//
//  SnareApp.swift
//  Snare
//
//  Created by Jack Cook on 3/28/25.
//

import SwiftUI
import UIKit
import MusicKit
import Supabase
import PhotosUI
import BackgroundTasks

@main
struct SnareApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Environment(\.scenePhase) var scenePhase
    @StateObject private var musicPlatformAuthViewModel = MusicPlatformAuthViewModel.shared
    
    init() {
        // Register background sync task
        BGTaskScheduler.shared.register(forTaskWithIdentifier: "com.yourcompany.snare.sync", using: nil) { task in
            handleSyncTask(task: task as! BGAppRefreshTask)
        }
    }
    
    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(musicPlatformAuthViewModel)
                .onOpenURL { url in
                    print("[Debug] Received URL: \(url)")
                    // Handle the callback URL from Spotify
                    if url.scheme == "snare" && url.host == "callback" {
                        print("[Debug] URL is a Spotify callback. Handling...")
                        musicPlatformAuthViewModel.handleSpotifyCallback(url: url)
                    }
                }
                .onChange(of: scenePhase) { newPhase in
                    if newPhase == .background {
                        scheduleBackgroundSync()
                    }
                }
        }
    }
}

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        // No need to trigger sync here; handled in RootView.swift after authentication
        return true
    }
    
    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey : Any] = [:]) -> Bool {
        // Handle OAuth callback
        if url.scheme == "snare" {
            // The onOpenURL modifier in SwiftUI will handle this
            return true
        }
        return false
    }
}

// Add an enum to track onboarding step
enum OnboardingStep {
    case selectProvider
    case createProfile(provider: MusicProvider, providerUserID: String)
    case complete
}

// Enum for music provider
enum MusicProvider {
    case appleMusic
    case spotify
}

struct RootOnboardingView: View {
    @State private var onboardingStep: OnboardingStep = .selectProvider
    @State private var providerUserID: String = ""
    @State private var selectedProvider: MusicProvider? = nil
    @State private var profileCreated = false
    
    var body: some View {
        switch onboardingStep {
        case .selectProvider:
            MusicProviderSelectionView(onProviderConnected: { _, _ in
                self.onboardingStep = .createProfile(provider: .appleMusic, providerUserID: "")
            })
        case .createProfile(_, _):
            ProfileCreationView()
        case .complete:
            ContentView()
        }
    }
}

// Update MusicProviderSelectionView to accept a callback
struct MusicProviderSelectionView: View {
    var onProviderConnected: (MusicProvider, String) -> Void
    @State private var isLoading = false
    @State private var error: String?
    let supabase = SupabaseClient(supabaseURL: URL(string: AppConfig.shared.supabaseUrl)!, supabaseKey: AppConfig.shared.supabaseAnonKey)
    let redirectURL = URL(string: "snare://callback")!
    var body: some View {
        VStack(spacing: 32) {
            Spacer()
            Text("Choose your music provider")
                .font(.largeTitle)
                .fontWeight(.bold)
            Text("Sign in with your preferred music service to get started.")
                .font(.title3)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Button(action: {
                Task {
                    isLoading = true
                    error = nil
                    do {
                        // Only request Apple Music authorization, do not fetch user token
                        try await AppleMusicAuthService.shared.requestAuthorization()
                        let status = await AppleMusicAuthService.shared.getCurrentAuthStatus()
                        if status == .authorized {
                            onProviderConnected(.appleMusic, "") // Proceed to profile creation
                        } else {
                            self.error = "Apple Music permission denied. Please enable access in Settings."
                        }
                    } catch {
                        self.error = error.localizedDescription
                    }
                    isLoading = false
                }
            }) {
                HStack {
                    Image(systemName: "applelogo")
                    Text("Continue with Apple Music")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.purple.opacity(0.2))
                .foregroundColor(.purple)
                .cornerRadius(12)
            }
            .padding(.horizontal)
            .disabled(isLoading)
            Button(action: {
                Task {
                    isLoading = true
                    error = nil
                    do {
                        // Spotify: Start OAuth, then fetch user ID from token
                        let session = try await supabase.auth.signInWithOAuth(provider: .spotify, redirectTo: redirectURL)
                        // Fetch Spotify user ID from session.user.id
                        onProviderConnected(.spotify, session.user.id.uuidString)
                    } catch {
                        self.error = error.localizedDescription
                    }
                    isLoading = false
                }
            }) {
                HStack {
                    Image(systemName: "music.note")
                    Text("Continue with Spotify")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.green.opacity(0.2))
                .foregroundColor(.green)
                .cornerRadius(12)
            }
            .padding(.horizontal)
            .disabled(isLoading)
            if isLoading {
                ProgressView("Connecting...")
                    .padding()
            }
            if let error = error {
                Text(error)
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            Spacer()
        }
    }
}

struct EmailAuthView: View {
    @Binding var isAuthenticated: Bool
    @State private var email = ""
    @State private var password = ""
    @State private var error: String?
    let supabase = SupabaseClient(supabaseURL: URL(string: AppConfig.shared.supabaseUrl)!, supabaseKey: AppConfig.shared.supabaseAnonKey)
    var body: some View {
        VStack(spacing: 24) {
            Text("Sign Up or Sign In")
                .font(.title)
                .fontWeight(.bold)
            TextField("Email", text: $email)
                .autocapitalization(.none)
                .textFieldStyle(RoundedBorderTextFieldStyle())
            SecureField("Password", text: $password)
                .textFieldStyle(RoundedBorderTextFieldStyle())
            Button("Sign Up") {
                Task {
                    do {
                        _ = try await supabase.auth.signUp(email: email, password: password)
                        isAuthenticated = true
                    } catch {
                        self.error = error.localizedDescription
                    }
                }
            }
            Button("Sign In") {
                Task {
                    do {
                        _ = try await supabase.auth.signIn(email: email, password: password)
                        isAuthenticated = true
                    } catch {
                        self.error = error.localizedDescription
                    }
                }
            }
            if let error = error {
                Text(error).foregroundColor(.red)
            }
        }
        .padding()
    }
}

// MARK: - Background Sync Logic

func scheduleBackgroundSync() {
    let request = BGAppRefreshTaskRequest(identifier: "music-sync")
    request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60) // 15 minutes from now
    
    do {
        try BGTaskScheduler.shared.submit(request)
    } catch {
        // Could not schedule app refresh
    }
}

func handleSyncTask(task: BGAppRefreshTask) {
    // Schedule the next sync
    scheduleBackgroundSync()
    
    task.expirationHandler = {
        task.setTaskCompleted(success: false)
    }
    
    Task {
        do {
            try await ListeningHistoryService.shared.syncAllPlatforms()
            task.setTaskCompleted(success: true)
        } catch {
            task.setTaskCompleted(success: false)
        }
    }
}

// NOTE: Add 'com.yourcompany.snare.sync' to Info.plist under 'Permitted background task scheduler identifiers' for BGTaskScheduler to work.

func requestAppleMusicAuthorization(completion: @escaping (Bool, String?) -> Void) {
    Task {
        do {
            let status = await MusicAuthorization.request()
            if status == .authorized {
                await MainActor.run {
                    completion(true, nil)
                }
            } else {
                await MainActor.run {
                    completion(false, "Apple Music permission denied. Please enable access in Settings.")
                }
            }
        } catch {
            await MainActor.run {
                completion(false, error.localizedDescription)
            }
        }
    }
}
