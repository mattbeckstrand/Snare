import SwiftUI

struct UnifiedLoadingView: View {
    @ObservedObject private var loadingStateManager = LoadingStateManager.shared
    
    var body: some View {
        if loadingStateManager.isLoading {
            VStack(spacing: 16) {
                ProgressView()
                    .scaleEffect(1.2)
                    .progressViewStyle(CircularProgressViewStyle(tint: .blue))
                
                if !loadingStateManager.loadingMessage.isEmpty {
                    Text(loadingStateManager.loadingMessage)
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                        .foregroundColor(.primary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(.ultraThinMaterial)
                    .shadow(radius: 8)
            )
        }
    }
}

struct UnifiedErrorView: View {
    @ObservedObject private var loadingStateManager = LoadingStateManager.shared
    let onRetry: (() -> Void)?
    
    init(onRetry: (() -> Void)? = nil) {
        self.onRetry = onRetry
    }
    
    var body: some View {
        if let error = loadingStateManager.error {
            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 32))
                    .foregroundColor(.orange)
                
                Text("Something went wrong")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.primary)
                
                Text(error)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                
                if let onRetry = onRetry {
                    Button("Try Again") {
                        loadingStateManager.clearError()
                        onRetry()
                    }
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(.blue)
                    )
                } else {
                    Button("Dismiss") {
                        loadingStateManager.clearError()
                    }
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.blue)
                }
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(.ultraThinMaterial)
                    .shadow(radius: 8)
            )
        }
    }
}

// Overlay modifier for easy use
struct LoadingOverlay: ViewModifier {
    let onRetry: (() -> Void)?
    
    func body(content: Content) -> some View {
        content
            .overlay(
                ZStack {
                    UnifiedLoadingView()
                    UnifiedErrorView(onRetry: onRetry)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.clear)
            )
    }
}

extension View {
    func loadingOverlay(onRetry: (() -> Void)? = nil) -> some View {
        modifier(LoadingOverlay(onRetry: onRetry))
    }
}

// Preview
struct UnifiedLoadingView_Previews: PreviewProvider {
    static var previews: some View {
        VStack(spacing: 40) {
            UnifiedLoadingView()
                .onAppear {
                    LoadingStateManager.shared.startLoading("preview", message: "Loading preview...")
                }
            
            UnifiedErrorView {
                print("Retry tapped")
            }
            .onAppear {
                LoadingStateManager.shared.setError("Preview error message")
            }
        }
        .padding()
        .background(Color(.systemGroupedBackground))
    }
}