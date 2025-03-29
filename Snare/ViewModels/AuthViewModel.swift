import SwiftUI
import Combine

class AuthViewModel: ObservableObject, @unchecked Sendable {
    @Published var isAuthenticated = false
    @Published var user: User?
    @Published var error: String?
    
    private var cancellables = Set<AnyCancellable>()
    private let supabaseService = SupabaseService.shared
    
    init() {
        checkCurrentUser()
    }
    
    func checkCurrentUser() {
        if let session = supabaseService.getCurrentSession() {
            self.isAuthenticated = true
            fetchUserProfile()
        } else {
            self.isAuthenticated = false
            self.user = nil
        }
    }
    
    func signIn(email: String, password: String) {
        supabaseService.signIn(email: email, password: password)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case .failure(let error) = completion {
                    self?.error = error.localizedDescription
                }
            } receiveValue: { [weak self] session in
                self?.isAuthenticated = true
                self?.fetchUserProfile()
            }
            .store(in: &cancellables)
    }
    
    func signUp(email: String, password: String, username: String) {
        supabaseService.signUp(email: email, password: password, username: username)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case .failure(let error) = completion {
                    self?.error = error.localizedDescription
                }
            } receiveValue: { [weak self] session in
                self?.isAuthenticated = true
                self?.fetchUserProfile()
            }
            .store(in: &cancellables)
    }
    
    func signOut() {
        supabaseService.signOut()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case .failure(let error) = completion {
                    self?.error = error.localizedDescription
                }
            } receiveValue: { [weak self] _ in
                self?.isAuthenticated = false
                self?.user = nil
            }
            .store(in: &cancellables)
    }
    
    private func fetchUserProfile() {
        supabaseService.fetchCurrentUserProfile()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] completion in
                if case .failure(let error) = completion {
                    self?.error = error.localizedDescription
                }
            } receiveValue: { [weak self] user in
                self?.user = user
            }
            .store(in: &cancellables)
    }
} 