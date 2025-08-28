import SwiftUI
import AVFoundation
import Combine
import UIKit

struct MusicReelsView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel = MusicReelsViewModel()
    @State private var currentIndex = 0
    @State private var dragOffset: CGFloat = 0
    @State private var isDragging = false
    
    var body: some View {
                ZStack {
            // Full screen background with subtle swipe movement
            Color.black.ignoresSafeArea()
                .offset(y: isDragging ? dragOffset * 0.1 : 0)
                .animation(.easeOut(duration: 0.3), value: isDragging)
            
            if viewModel.isLoading {
                VStack {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(1.5)
                    Text("Loading recommendations...")
                        .foregroundColor(.white)
                        .font(.headline)
                        .padding(.top)
                }
            } else if viewModel.recommendations.isEmpty {
                VStack(spacing: 20) {
                    Image(systemName: "music.note.list")
                        .font(.system(size: 60))
                        .foregroundColor(.gray)
                    Text("No recommendations available")
                        .font(.title2)
                        .foregroundColor(.white)
                    Text("Connect your music platform to get personalized recommendations")
                        .font(.body)
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
            } else {
                // Main content with vertical TikTok-style layout
                VStack(spacing: 0) {
                    // Top bar with close button
                    HStack {
                        Button(action: { dismiss() }) {
                            ZStack {
                                Circle()
                                    .fill(Color.black.opacity(0.2))
                                    .frame(width: 44, height: 44)
                                
                                Image(systemName: "xmark")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundColor(.white)
                            }
                        }
                        .padding(.leading, 20)
                        .padding(.top, 50)
                        
                        Spacer()
                        
                        // Simple title
                        Text("Music Reels")
                            .font(.system(size: 20, weight: .semibold, design: .rounded))
                            .foregroundColor(.white)
                            .padding(.top, 50)
                        
                        Spacer()
                        
                        // Invisible spacer for balance
                        Circle()
                            .fill(Color.clear)
                            .frame(width: 44, height: 44)
                            .padding(.trailing, 20)
                            .padding(.top, 50)
                    }
                    
                    Spacer()
                    
                    // Current song content with swipe feedback
                    if !viewModel.recommendations.isEmpty {
                        let currentSong = viewModel.recommendations[currentIndex]
                        
                        VStack(spacing: 25) {
                            // Swipe feedback overlay
                            if isDragging {
                                VStack {
                                    if dragOffset < 0 {
                                        // Swipe up feedback
                                        VStack(spacing: 8) {
                                            Image(systemName: "chevron.up")
                                                .font(.system(size: 32, weight: .bold))
                                                .foregroundColor(.white)
                                            Text("Next Song")
                                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                                .foregroundColor(.white)
                                        }
                                        .padding(.top, 20)
                                        .opacity(min(abs(dragOffset) / 100.0, 1.0))
                                    } else if dragOffset > 0 && currentIndex > 0 {
                                        // Swipe down feedback
                                        VStack(spacing: 8) {
                                            Image(systemName: "chevron.down")
                                                .font(.system(size: 32, weight: .bold))
                                                .foregroundColor(.white)
                                            Text("Previous Song")
                                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                                .foregroundColor(.white)
                                        }
                                        .padding(.top, 20)
                                        .opacity(min(abs(dragOffset) / 100.0, 1.0))
                                    } else if dragOffset > 0 && currentIndex == 0 {
                                        // Swipe down to dismiss feedback
                                        VStack(spacing: 8) {
                                            Image(systemName: "xmark.circle")
                                                .font(.system(size: 32, weight: .bold))
                                                .foregroundColor(.white)
                                            Text("Dismiss")
                                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                                .foregroundColor(.white)
                                        }
                                        .padding(.top, 20)
                                        .opacity(min(abs(dragOffset) / 100.0, 1.0))
                                    }
                                }
                                .transition(.opacity.combined(with: .scale))
                                .animation(.easeInOut(duration: 0.2), value: isDragging)
                            }
                            // Album artwork with swipe feedback
                            if !currentSong.albumArtUrl.isEmpty {
                                AsyncImage(url: URL(string: currentSong.albumArtUrl)) { image in
                                    image
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                        .frame(width: 280, height: 280)
                                        .clipped()
                                        .cornerRadius(20)
                                        .shadow(color: .black.opacity(0.5), radius: 20, x: 0, y: 10)
                                        .scaleEffect(isDragging ? 1.05 : 1.0)
                                        .animation(.easeInOut(duration: 0.2), value: isDragging)
                                } placeholder: {
                                    RoundedRectangle(cornerRadius: 20)
                                        .fill(LinearGradient(
                                            gradient: Gradient(colors: [Color.purple.opacity(0.6), Color.blue.opacity(0.6)]),
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        ))
                                        .frame(width: 280, height: 280)
                                        .overlay(
                                            Image(systemName: "music.note")
                                                .font(.system(size: 80))
                                                .foregroundColor(.white.opacity(0.7))
                                        )
                                        .scaleEffect(isDragging ? 1.05 : 1.0)
                                        .animation(.easeInOut(duration: 0.2), value: isDragging)
                                }
                            } else {
                                RoundedRectangle(cornerRadius: 20)
                                    .fill(LinearGradient(
                                        gradient: Gradient(colors: [Color.purple.opacity(0.6), Color.blue.opacity(0.6)]),
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ))
                                    .frame(width: 280, height: 280)
                                    .overlay(
                                        Image(systemName: "music.note")
                                            .font(.system(size: 80))
                                            .foregroundColor(.white.opacity(0.7))
                                    )
                                    .scaleEffect(isDragging ? 1.05 : 1.0)
                                    .animation(.easeInOut(duration: 0.2), value: isDragging)
                            }
                            
                            // Song info below album cover
                            VStack(spacing: 12) {
                                Text(currentSong.title)
                                    .font(.system(size: 24, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(2)
                                
                                Text(currentSong.artist)
                                    .font(.system(size: 18, weight: .medium, design: .rounded))
                                    .foregroundColor(.white.opacity(0.9))
                                    .multilineTextAlignment(.center)
                                    .lineLimit(1)
                                
                                if !currentSong.album.isEmpty {
                                    Text(currentSong.album)
                                        .font(.system(size: 16, weight: .regular, design: .rounded))
                                        .foregroundColor(.white.opacity(0.7))
                                        .multilineTextAlignment(.center)
                                        .lineLimit(1)
                                }
                            }
                            
                            // Play/Pause button for 30-second preview
                            Button(action: {
                                if viewModel.currentPlayingSong?.id == currentSong.id && viewModel.isPlaying {
                                    viewModel.pausePlayback()
                                } else {
                                    viewModel.togglePlayback(for: currentSong)
                                }
                            }) {
                                ZStack {
                                    Circle()
                                        .fill(Color.white.opacity(0.2))
                                        .frame(width: 60, height: 60)
                                    
                                    Image(systemName: viewModel.currentPlayingSong?.id == currentSong.id && viewModel.isPlaying ? "pause.fill" : "play.fill")
                                        .font(.system(size: 24, weight: .bold))
                                        .foregroundColor(.white)
                                }
                            }
                            .padding(.top, 15)
                            
                            // 30-second preview indicator
                            if viewModel.currentPlayingSong?.id == currentSong.id && viewModel.isPlaying {
                                VStack(spacing: 8) {
                                    Text("30s Preview Playing")
                                        .font(.system(size: 14, weight: .medium, design: .rounded))
                                        .foregroundColor(.white.opacity(0.8))
                                    
                                    // Simple progress indicator
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(Color.white.opacity(0.3))
                                        .frame(width: 200, height: 4)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 2)
                                                .fill(Color.white)
                                                .frame(width: 200, height: 4)
                                                .scaleEffect(x: 0.3, y: 1.0, anchor: .leading)
                                        )
                                }
                                .padding(.top, 10)
                            }
                            
                            // Add to Library button
                            Button(action: {
                                Task {
                                    await viewModel.addToLibrary(currentSong)
                                }
                            }) {
                                HStack(spacing: 12) {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.system(size: 20, weight: .semibold))
                                        .foregroundColor(.white)
                                    
                                    Text("Add to Library")
                                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                                        .foregroundColor(.white)
                                }
                                .padding(.horizontal, 30)
                                .padding(.vertical, 16)
                                .background(
                                    RoundedRectangle(cornerRadius: 25)
                                        .fill(Color.white.opacity(0.2))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 25)
                                                .stroke(Color.white.opacity(0.3), lineWidth: 1)
                                        )
                                )
                            }
                        }
                    }
                    
                    Spacer()
                    
                    // Enhanced swipe hint at bottom
                    VStack(spacing: 12) {
                        // Dynamic swipe indicator
                        if isDragging {
                            HStack(spacing: 20) {
                                // Previous song hint
                                if currentIndex > 0 {
                                    VStack(spacing: 6) {
                                        Image(systemName: "chevron.down")
                                            .font(.system(size: 18, weight: .medium))
                                            .foregroundColor(.white.opacity(0.8))
                                        Text("Previous")
                                            .font(.system(size: 12, weight: .medium, design: .rounded))
                                            .foregroundColor(.white.opacity(0.6))
                                    }
                                }
                                
                                // Next song hint
                                if currentIndex < viewModel.recommendations.count - 1 {
                                    VStack(spacing: 6) {
                                        Image(systemName: "chevron.up")
                                            .font(.system(size: 18, weight: .medium))
                                            .foregroundColor(.white.opacity(0.8))
                                        Text("Next")
                                            .font(.system(size: 12, weight: .medium, design: .rounded))
                                            .foregroundColor(.white.opacity(0.6))
                                    }
                                }
                            }
                            .transition(.opacity.combined(with: .scale))
                            .animation(.easeInOut(duration: 0.2), value: isDragging)
                        } else {
                            // Static hint when not swiping
                            VStack(spacing: 8) {
                                Image(systemName: "chevron.up")
                                    .font(.system(size: 20, weight: .medium))
                                    .foregroundColor(.white.opacity(0.7))
                                Text("Swipe up for next song")
                                    .font(.system(size: 14, weight: .medium, design: .rounded))
                                    .foregroundColor(.white.opacity(0.7))
                            }
                        }
                    }
                    .padding(.bottom, 60)
                }
                .gesture(
                    DragGesture()
                        .onChanged { value in
                            if !isDragging {
                                isDragging = true
                            }
                            dragOffset = value.translation.height
                        }
                        .onEnded { value in
                            isDragging = false
                            let threshold: CGFloat = 50 // Lower threshold for more responsive swiping
                            
                            if abs(value.translation.height) > threshold {
                                if value.translation.height < 0 && currentIndex < viewModel.recommendations.count - 1 {
                                    // Swipe up - next song (TikTok style!)
                                    // Haptic feedback for next song
                                    let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
                                    impactFeedback.impactOccurred()
                                    
                                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8, blendDuration: 0)) {
                                        currentIndex += 1
                                    }
                                } else if value.translation.height > 0 && currentIndex > 0 {
                                    // Swipe down - previous song
                                    // Haptic feedback for previous song
                                    let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
                                    impactFeedback.impactOccurred()
                                    
                                    withAnimation(.spring(response: 0.4, dampingFraction: 0.8, blendDuration: 0)) {
                                        currentIndex -= 1
                                    }
                                } else if value.translation.height > 0 && currentIndex == 0 {
                                    // Swipe down from first song - dismiss
                                    // Haptic feedback for dismiss
                                    let impactFeedback = UIImpactFeedbackGenerator(style: .heavy)
                                    impactFeedback.impactOccurred()
                                    
                                    withAnimation(.easeInOut(duration: 0.3)) {
                                        dismiss()
                                    }
                                }
                            }
                            dragOffset = 0
                        }
                )
                .onChange(of: currentIndex) { _, newIndex in
                    viewModel.onSongChanged(to: newIndex)
                }
                
            }
        }
        .navigationBarHidden(true)
        .statusBarHidden(true)
        .onAppear {
            viewModel.loadRecommendations()
        }
        .onDisappear {
            viewModel.cleanup()
        }
    }
}
