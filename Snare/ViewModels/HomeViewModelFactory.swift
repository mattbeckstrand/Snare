import SwiftUI

@MainActor
class HomeViewModelFactory {
    static func create() -> HomeViewModel {
        return HomeViewModel()
    }
} 