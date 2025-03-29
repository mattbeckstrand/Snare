//
//  SnareApp.swift
//  Snare
//
//  Created by Jack Cook on 3/28/25.
//

import SwiftUI

@main
struct SnareApp: App {
    @StateObject private var authViewModel = AuthViewModel()
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(authViewModel)
        }
    }
}
