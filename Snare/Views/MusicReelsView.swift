import SwiftUI
import AVFoundation
import Combine
import UIKit

struct MusicReelsView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel = MusicReelsViewModel()
    @State private var currentIndex = 0
    @State private var dragOffset: CGSize = .zero
    @State private var isDragging = false
    @State private var slideOffset: CGFloat = 0
    @State private var isTransitioning = false
    
    var body: some View {
        ZStack {
            // Full screen background
            Color.black.ignoresSafeArea()
            if !viewModel.recommendations.isEmpty {
                let bgSong = viewModel.recommendations[currentIndex]
                if !bgSong.albumArtUrl.isEmpty, let bgUrl = URL(string: bgSong.albumArtUrl) {
                    AsyncImage(url: bgUrl) { image in
                        image
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .clipped()
                            .blur(radius: 30)
                            .opacity(0.35)
                            .ignoresSafeArea()
                    } placeholder: {
                        Color.black.opacity(0.6).ignoresSafeArea()
                    }
                }
                LinearGradient(
                    gradient: Gradient(colors: [Color.black.opacity(0.65), Color.black.opacity(0.4), Color.black.opacity(0.65)]),
                    startPoint: .top,
                    endPoint: .bottom
                )
                .ignoresSafeArea()
            }
            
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
                        
                        // Invisible spacer for balance
                        Circle()
                            .fill(Color.clear)
                            .frame(width: 44, height: 44)
                            .padding(.trailing, 20)
                            .padding(.top, 50)
                    }
                    
                    Spacer()
                        .frame(height: 40)
                    
                    // Current song content with real-time swipe feedback
                    if !viewModel.recommendations.isEmpty {
                        let currentSong = viewModel.recommendations[currentIndex]
                        
                        VStack(spacing: 16) {
                            // Real-time swipe feedback overlay
                            if isDragging {
                                VStack {
                                    if dragOffset.height < 0 {
                                        // Swipe up feedback
                                        VStack(spacing: 8) {
                                            Image(systemName: "chevron.up")
                                                .font(.system(size: 32, weight: .bold))
                                                .foregroundColor(.white)
                                            Text("Next Song")
                                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                                .foregroundColor(.white)
                                        }
                                        .padding(.top, 16)
                                        .opacity(min(abs(dragOffset.height) / 100.0, 1.0))
                                    } else if dragOffset.height > 0 && currentIndex > 0 {
                                        // Swipe down feedback
                                        VStack(spacing: 8) {
                                            Image(systemName: "chevron.down")
                                                .font(.system(size: 32, weight: .bold))
                                                .foregroundColor(.white)
                                            Text("Previous Song")
                                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                                .foregroundColor(.white)
                                        }
                                        .padding(.top, 16)
                                        .opacity(min(abs(dragOffset.height) / 100.0, 1.0))
                                    } else if dragOffset.height > 0 && currentIndex == 0 {
                                        // Swipe down to dismiss feedback
                                        VStack(spacing: 8) {
                                            Image(systemName: "xmark.circle")
                                                .font(.system(size: 32, weight: .bold))
                                                .foregroundColor(.white)
                                            Text("Dismiss")
                                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                                .foregroundColor(.white)
                                        }
                                        .padding(.top, 16)
                                        .opacity(min(abs(dragOffset.height) / 100.0, 1.0))
                                    } else if dragOffset.width > 0 {
                                        // Swipe right feedback
                                        VStack(spacing: 8) {
                                            Image(systemName: "arrow.right.circle")
                                                .font(.system(size: 32, weight: .bold))
                                                .foregroundColor(.white)
                                            Text("Exit")
                                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                                .foregroundColor(.white)
                                        }
                                        .padding(.top, 16)
                                        .opacity(min(abs(dragOffset.width) / 100.0, 1.0))
                                    }
                                }
                                .transition(.opacity.combined(with: .scale))
                                .animation(.easeInOut(duration: 0.2), value: isDragging)
                            }
                            
                            // Album artwork with real-time swipe movement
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
                                        .offset(y: isDragging ? dragOffset.height * 0.3 : 0)
                                        .animation(.easeOut(duration: 0.1), value: isDragging)
                                        .overlay(
                                            // Subtle play indicator overlay only when paused
                                            ZStack {
                                                if viewModel.currentPlayingSong?.id == currentSong.id && !viewModel.isPlaying {
                                                    Image(systemName: "play.fill")
                                                        .font(.system(size: 32, weight: .semibold))
                                                        .foregroundColor(Color.white.opacity(0.85))
                                                }
                                            }
                                            .allowsHitTesting(false)
                                            .opacity(viewModel.currentPlayingSong?.id == currentSong.id && !viewModel.isPlaying ? 1.0 : 0.0)
                                            .animation(.easeInOut(duration: 0.2), value: viewModel.isPlaying)
                                        )
                                        .onTapGesture {
                                            if viewModel.currentPlayingSong?.id == currentSong.id {
                                                viewModel.isPlaying ? viewModel.pausePlayback() : viewModel.resumePlayback()
                                            } else {
                                                viewModel.togglePlayback(for: currentSong)
                                            }
                                        }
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
                                        .offset(y: isDragging ? dragOffset.height * 0.3 : 0)
                                        .animation(.easeOut(duration: 0.1), value: isDragging)
                                        .onTapGesture {
                                            if viewModel.currentPlayingSong?.id == currentSong.id {
                                                viewModel.isPlaying ? viewModel.pausePlayback() : viewModel.resumePlayback()
                                            } else {
                                                viewModel.togglePlayback(for: currentSong)
                                            }
                                        }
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
                                    .offset(y: isDragging ? dragOffset.height * 0.3 : 0)
                                    .animation(.easeOut(duration: 0.1), value: isDragging)
                                    .onTapGesture {
                                        viewModel.togglePlayback(for: currentSong)
                                    }
                            }
                            
                            // Song info below album cover
                            VStack(spacing: 8) {
                                Text(currentSong.title)
                                    .font(.system(size: 24, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(3)
                                    .truncationMode(.tail)
                                    .minimumScaleFactor(0.75)
                                    .padding(.horizontal, 24)
                                    .frame(maxWidth: 340)
                                
                                Text(currentSong.artist)
                                    .font(.system(size: 18, weight: .medium, design: .rounded))
                                    .foregroundColor(.white.opacity(0.9))
                                    .multilineTextAlignment(.center)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                    .minimumScaleFactor(0.85)
                                    .padding(.horizontal, 24)
                                    .frame(maxWidth: 340)
                                
                                if !currentSong.album.isEmpty {
                                    Text(currentSong.album)
                                        .font(.system(size: 16, weight: .regular, design: .rounded))
                                        .foregroundColor(.white.opacity(0.7))
                                        .multilineTextAlignment(.center)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                        .minimumScaleFactor(0.85)
                                        .padding(.horizontal, 24)
                                        .frame(maxWidth: 340)
                                }
                            }
                            .offset(y: isDragging ? dragOffset.height * 0.2 : 0)
                            .animation(.easeOut(duration: 0.1), value: isDragging)
                            
                            // 30-second preview indicator with progress tracking
                            VStack(spacing: 8) {
                                HStack {
                                    Text("\(max(0, viewModel.previewTimeRemaining))s Preview")
                                        .font(.system(size: 14, weight: .medium, design: .rounded))
                                        .foregroundColor(.white.opacity(0.8))
                                    Spacer()
                                    Text("\(max(0, Int(viewModel.previewProgress * 30)))s")
                                        .font(.system(size: 12, weight: .medium, design: .rounded))
                                        .foregroundColor(.white.opacity(0.6))
                                }
                                .frame(width: 200)
                                
                                // Progress bar background
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(Color.white.opacity(0.3))
                                    .frame(width: 200, height: 4)
                                    .overlay(
                                        // Animated progress bar
                                        RoundedRectangle(cornerRadius: 2)
                                            .fill(Color.white)
                                            .frame(width: 200, height: 4)
                                            .scaleEffect(x: max(0.0, min(1.0, viewModel.previewProgress)), y: 1.0, anchor: .leading)
                                            .animation(.linear(duration: 0.1), value: viewModel.previewProgress)
                                    )
                            }
                            .opacity(viewModel.currentPlayingSong?.id == currentSong.id && viewModel.isPlaying && viewModel.previewProgress > 0.0 ? 1.0 : 0.0)
                            .padding(.top, 6)
                            .frame(height: 40) // Reserve space so pause/play does not shift layout
                            .offset(y: isDragging ? dragOffset.height * 0.1 : 0)
                            .animation(.easeOut(duration: 0.1), value: isDragging)
                            
                            // Add to Library button
                            Button(action: {
                                guard !viewModel.isAdding(currentSong) && !viewModel.isAdded(currentSong) else { return }
                                Task {
                                    await viewModel.addToLibrary(currentSong)
                                }
                            }) {
                                HStack(spacing: 12) {
                                    if viewModel.isAdded(currentSong) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 20, weight: .semibold))
                                            .foregroundColor(.white)
                                            .scaleEffect(1.1)
                                            .animation(.easeOut(duration: 0.2), value: viewModel.isAdded(currentSong))
                                    } else if viewModel.isAdding(currentSong) {
                                        ProgressView()
                                            .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                    } else {
                                        Image(systemName: "plus.circle.fill")
                                            .font(.system(size: 20, weight: .semibold))
                                            .foregroundColor(.white)
                                    }
                                    Text(viewModel.isAdded(currentSong) ? "Added" : "Add to Library")
                                        .font(.system(size: 18, weight: .semibold, design: .rounded))
                                        .foregroundColor(.white)
                                }
                                .padding(.horizontal, 30)
                                .padding(.vertical, 16)
                                .background(
                                    RoundedRectangle(cornerRadius: 25)
                                        .fill(viewModel.isAdded(currentSong) ? Color.green.opacity(0.85) : Color.white.opacity(0.2))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 25)
                                                .stroke(Color.white.opacity(viewModel.isAdded(currentSong) ? 0.0 : 0.3), lineWidth: 1)
                                        )
                                )
                                .animation(.easeInOut(duration: 0.2), value: viewModel.isAdded(currentSong))
                                .animation(.easeInOut(duration: 0.2), value: viewModel.isAdding(currentSong))
                            }
                            .disabled(viewModel.isAdding(currentSong) || viewModel.isAdded(currentSong))
                            .offset(y: isDragging ? dragOffset.height * 0.1 : 0)
                            .animation(.easeOut(duration: 0.1), value: isDragging)
                        }
                        .offset(y: slideOffset)
                    }
                    
                    Spacer()
                }
                .onChange(of: currentIndex) { _, newIndex in
                    viewModel.onSongChanged(to: newIndex)
                }
                
            }
        }
        .gesture(
            DragGesture()
                .onChanged { value in
                    if !isTransitioning {
                        if !isDragging {
                            isDragging = true
                        }
                        dragOffset = value.translation
                    }
                }
                .onEnded { value in
                    if !isTransitioning {
                        isDragging = false
                        let verticalThreshold: CGFloat = 80
                        let horizontalThreshold: CGFloat = 120
                        
                        // Check for horizontal swipe first (exit app)
                        if abs(value.translation.width) > horizontalThreshold {
                            if value.translation.width > 0 {
                                // Swipe right - dismiss and return to HomeView
                                let impactFeedback = UIImpactFeedbackGenerator(style: .heavy)
                                impactFeedback.impactOccurred()
                                
                                // Dismiss the MusicReelsView and return to HomeView
                                dismiss()
                            }
                        }
                        // Check for vertical swipes
                        else if abs(value.translation.height) > verticalThreshold {
                            if value.translation.height < 0 && currentIndex < viewModel.recommendations.count - 1 {
                                // Swipe up - next song
                                print("🔄 Swipe UP detected - transitioning to next song")
                                let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
                                impactFeedback.impactOccurred()
                                isTransitioning = true
                                
                                // Slide current content up and out of view
                                print("📱 Sliding current content UP and out of view")
                                withAnimation(.easeInOut(duration: 0.3)) {
                                    slideOffset = -UIScreen.main.bounds.height
                                }
                                
                                // Change to next song after animation
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                    print("🔄 Changing to next song, index: \(currentIndex) -> \(currentIndex + 1)")
                                    currentIndex += 1
                                    
                                    // Immediately set new content to start from BOTTOM (no animation)
                                    print("⬇️ Setting new content to start from BOTTOM (slideOffset = \(UIScreen.main.bounds.height))")
                                    withAnimation(nil) {
                                        slideOffset = UIScreen.main.bounds.height
                                    }
                                    
                                    // Force layout update before animation
                                    DispatchQueue.main.async {
                                        // Slide new content down from top to center
                                        print("⬆️ Animating new content from bottom to center")
                                        withAnimation(.easeOut(duration: 0.28)) {
                                            slideOffset = 0
                                        }
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                                            isTransitioning = false
                                        }
                                    }
                                }
                            } else if value.translation.height > 0 && currentIndex > 0 {
                                // Swipe down - previous song
                                print("🔄 Swipe DOWN detected - transitioning to previous song")
                                let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
                                impactFeedback.impactOccurred()
                                isTransitioning = true
                                
                                // Slide current content down and out of view
                                print("📱 Sliding current content DOWN and out of view")
                                withAnimation(.easeInOut(duration: 0.3)) {
                                    slideOffset = UIScreen.main.bounds.height
                                }
                                
                                // Change to previous song after animation
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                                    print("🔄 Changing to previous song, index: \(currentIndex) -> \(currentIndex - 1)")
                                    currentIndex -= 1
                                    
                                    // Immediately set new content to start from TOP (no animation)
                                    print("⬆️ Setting new content to start from TOP (slideOffset = \(-UIScreen.main.bounds.height))")
                                    withAnimation(nil) {
                                        slideOffset = -UIScreen.main.bounds.height
                                    }
                                    
                                    // Force layout update before animation
                                    DispatchQueue.main.async {
                                        // Slide new content up from bottom to center
                                        print("⬇️ Animating new content from top to center")
                                        withAnimation(.easeOut(duration: 0.28)) {
                                            slideOffset = 0
                                        }
                                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                                            isTransitioning = false
                                        }
                                    }
                                }
                            } else if value.translation.height > 0 && currentIndex == 0 {
                                // Swipe down from first song - dismiss
                                let impactFeedback = UIImpactFeedbackGenerator(style: .heavy)
                                impactFeedback.impactOccurred()
                                
                                withAnimation(.easeInOut(duration: 0.3)) {
                                    dismiss()
                                }
                            }
                        }
                        dragOffset = .zero
                    }
                }
        )
        .navigationBarHidden(true)
        .statusBarHidden(true)
        .onAppear {
            viewModel.loadRecommendations()
            
            // Auto-play the first song if already loaded
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                if !viewModel.recommendations.isEmpty && viewModel.currentPlayingSong == nil && !viewModel.isPlaying {
                    viewModel.togglePlayback(for: viewModel.recommendations[0])
                }
            }
        }
        .onChange(of: viewModel.recommendations) { _, newRecs in
            if let first = newRecs.first, viewModel.currentPlayingSong == nil && !viewModel.isPlaying {
                viewModel.togglePlayback(for: first)
            }
        }
        .onDisappear {
            viewModel.cleanup()
        }
    }
}
