//
//  SnareApp.swift
//  Snare
//
//  Created by Jack Cook on 3/28/25.
//

import SwiftUI
import UIKit
import MusicKit

@main
struct SnareApp: App {
    @StateObject private var authViewModel = AuthViewModel()
    @StateObject private var appConfig = AppConfig.shared
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    init() {
        // Request Apple Music authorization when app starts
        Task {
            do {
                _ = try await AppleMusicAuthService.shared.requestAuthorization()
            } catch {
                print("Failed to request Apple Music authorization: \(error)")
            }
        }
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(authViewModel)
                .environmentObject(appConfig)
                .onOpenURL { url in
                    // Handle OAuth callback
                    authViewModel.handleOAuthCallback(url: url)
                }
        }
    }
}

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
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
