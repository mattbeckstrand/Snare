import SwiftUI

struct SongPreviewModal: View {
    let song: Song
    let isOwner: Bool
    @Binding var isPresented: Bool
    
    // Callback actions
    let onAddReview: () -> Void
    let onViewDetails: () -> Void
    let onShare: () -> Void
    let onAddToFavorites: () -> Void
    
    @State private var dragOffset: CGFloat = 0
    @State private var showReviewModal = false
    
    var body: some View {
        ZStack {
            // Background overlay
            Color.black.opacity(0.3)
                .ignoresSafeArea()
                .onTapGesture {
                    dismissModal()
                }
            
            // Bottom sheet
            VStack(spacing: 0) {
                Spacer()
                
                VStack(spacing: 0) {
                    // Drag handle
                    dragHandle
                    
                    // Song content
                    songContent
                    
                    // Action buttons
                    actionButtons
                }
                .background(Color(.systemBackground))
                .cornerRadius(20, corners: [.topLeft, .topRight])
                .offset(y: dragOffset)
                .gesture(
                    DragGesture()
                        .onChanged { gesture in
                            if gesture.translation.height > 0 {
                                dragOffset = gesture.translation.height
                            }
                        }
                        .onEnded { gesture in
                            if gesture.translation.height > 100 {
                                dismissModal()
                            } else {
                                withAnimation(.spring()) {
                                    dragOffset = 0
                                }
                            }
                        }
                )
            }
        }
        .sheet(isPresented: $showReviewModal) {
            QuickReviewModal(song: song, isPresented: $showReviewModal) {
                // After review is submitted, close both modals
                showReviewModal = false
                dismissModal()
            }
        }
    }
    
    private var dragHandle: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(Color.secondary.opacity(0.3))
            .frame(width: 40, height: 6)
            .padding(.top, 12)
            .padding(.bottom, 8)
    }
    
    private var songContent: some View {
        VStack(spacing: 20) {
            // Album artwork
            CachedAsyncImage(urlString: song.albumArtUrl) { image in
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } placeholder: {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(.systemGray5))
                    .overlay(
                        Image(systemName: "music.note")
                            .font(.system(size: 40))
                            .foregroundColor(.gray)
                    )
            }
            .frame(width: 120, height: 120)
            .cornerRadius(16)
            .shadow(color: .black.opacity(0.1), radius: 10, x: 0, y: 5)
            
            // Song info
            VStack(spacing: 8) {
                Text(song.title)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(.primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                
                Text(song.artist)
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                
                Text(song.album)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
            }
            .padding(.horizontal, 24)
        }
        .padding(.top, 12)
    }
    
    private var actionButtons: some View {
        VStack(spacing: 16) {
            // Primary action: Add Review
            Button(action: {
                showReviewModal = true
            }) {
                HStack(spacing: 12) {
                    Image(systemName: "star.bubble.fill")
                        .font(.system(size: 18, weight: .medium))
                    Text("Add Review")
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(Color.accentColor)
                .cornerRadius(12)
            }
            .buttonStyle(PlainButtonStyle())
            
            // Secondary actions
            HStack(spacing: 12) {
                // View Details
                Button(action: onViewDetails) {
                    VStack(spacing: 8) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 18))
                        Text("Details")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color(.systemGray6))
                    .cornerRadius(10)
                }
                
                // Add to Favorites
                Button(action: onAddToFavorites) {
                    VStack(spacing: 8) {
                        Image(systemName: "heart")
                            .font(.system(size: 18))
                        Text("Favorite")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color(.systemGray6))
                    .cornerRadius(10)
                }
                
                // Share
                Button(action: onShare) {
                    VStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 18))
                        Text("Share")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundColor(.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Color(.systemGray6))
                    .cornerRadius(10)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 34) // Safe area bottom padding
    }
    
    private func dismissModal() {
        withAnimation(.easeInOut(duration: 0.3)) {
            isPresented = false
        }
    }
} 
