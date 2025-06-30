import SwiftUI

struct SongCard: View {
    let song: Song
    let width: CGFloat
    let height: CGFloat
    @State private var isPressed = false
    
    init(song: Song, width: CGFloat = 150, height: CGFloat = 150) {
        self.song = song
        self.width = width
        self.height = height
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Album artwork with improved styling
            ZStack {
                AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color.gray.opacity(0.15))
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: width * 0.25))
                                .foregroundColor(.gray.opacity(0.5))
                        )
                }
                .frame(width: width, height: height)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.black.opacity(0.08), lineWidth: 1)
                )
                .shadow(
                    color: Color.black.opacity(0.1),
                    radius: 8,
                    x: 0,
                    y: 4
                )
                
                // Subtle play button overlay on hover/press
                if isPressed {
                    Circle()
                        .fill(Color.black.opacity(0.7))
                        .frame(width: 40, height: 40)
                        .overlay(
                            Image(systemName: "play.fill")
                                .font(.system(size: 16))
                                .foregroundColor(.white)
                        )
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .scaleEffect(isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isPressed)
            
            // Song information with better typography
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                    .lineLimit(1)
                    .truncationMode(.tail)
                
                Text(song.artist)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundColor(.gray)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .frame(width: width)
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.1)) {
                isPressed = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                withAnimation(.easeInOut(duration: 0.1)) {
                    isPressed = false
                }
            }
        }
    }
}

// Enhanced Album Card for larger displays
struct AlbumCard: View {
    let album: Album
    let width: CGFloat
    let height: CGFloat
    @State private var isPressed = false
    
    init(album: Album, width: CGFloat = 180, height: CGFloat = 180) {
        self.album = album
        self.width = width
        self.height = height
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                AsyncImage(url: URL(string: album.artworkUrl)) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color.gray.opacity(0.15))
                        .overlay(
                            Image(systemName: "opticaldisc")
                                .font(.system(size: width * 0.25))
                                .foregroundColor(.gray.opacity(0.5))
                        )
                }
                .frame(width: width, height: height)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.black.opacity(0.08), lineWidth: 1)
                )
                .shadow(
                    color: Color.black.opacity(0.1),
                    radius: 8,
                    x: 0,
                    y: 4
                )
            }
            .scaleEffect(isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isPressed)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(album.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                    .lineLimit(1)
                    .truncationMode(.tail)
                
                Text(album.artist)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundColor(.gray)
                    .lineLimit(1)
                    .truncationMode(.tail)
                
                if let releaseDate = album.releaseDate {
                    Text(releaseDate.formatted(.dateTime.year()))
                        .font(.system(size: 12, weight: .regular, design: .rounded))
                        .foregroundColor(.gray.opacity(0.8))
                }
            }
        }
        .frame(width: width)
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.1)) {
                isPressed = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                withAnimation(.easeInOut(duration: 0.1)) {
                    isPressed = false
                }
            }
        }
    }
}


// Enhanced Text Field Style
struct ModernTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.gray.opacity(0.08))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                    )
            )
            .font(.system(size: 16, weight: .medium, design: .rounded))
    }
}

// Enhanced Button Style
struct PrimaryButtonStyle: ButtonStyle {
    var isDisabled: Bool = false
    
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold, design: .rounded))
            .foregroundColor(.white)
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isDisabled ? Color.gray.opacity(0.4) : Color.black)
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
            .shadow(
                color: Color.black.opacity(isDisabled ? 0 : 0.15),
                radius: configuration.isPressed ? 4 : 8,
                x: 0,
                y: configuration.isPressed ? 2 : 4
            )
    }
}

// Enhanced Secondary Button Style
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold, design: .rounded))
            .foregroundColor(.black)
            .padding(.horizontal, 24)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.white)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.black.opacity(0.2), lineWidth: 1.5)
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
            .shadow(
                color: Color.black.opacity(0.08),
                radius: configuration.isPressed ? 2 : 6,
                x: 0,
                y: configuration.isPressed ? 1 : 3
            )
    }
}

// Enhanced Album Card with Review Display
struct AlbumCardWithReview: View {
    let album: Album
    let review: String?
    let width: CGFloat
    let height: CGFloat
    @State private var isPressed = false
    @State private var showFullReview = false
    
    init(album: Album, review: String? = nil, width: CGFloat = 180, height: CGFloat = 180) {
        self.album = album
        self.review = review
        self.width = width
        self.height = height
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                AsyncImage(url: URL(string: album.artworkUrl)) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color.gray.opacity(0.15))
                        .overlay(
                            Image(systemName: "opticaldisc")
                                .font(.system(size: width * 0.25))
                                .foregroundColor(.gray.opacity(0.5))
                        )
                }
                .frame(width: width, height: height)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.black.opacity(0.08), lineWidth: 1)
                )
                .shadow(
                    color: Color.black.opacity(0.1),
                    radius: 8,
                    x: 0,
                    y: 4
                )
                
                // Review indicator badge
                if let review = review, !review.isEmpty {
                    VStack {
                        HStack {
                            Spacer()
                            
                            HStack(spacing: 4) {
                                Image(systemName: "text.bubble.fill")
                                    .font(.system(size: 10))
                                    .foregroundColor(.white)
                                
                                Text("REVIEW")
                                    .font(.system(size: 8, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(Color.blue)
                            )
                        }
                        
                        Spacer()
                    }
                    .padding(8)
                }
            }
            .scaleEffect(isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isPressed)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(album.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                    .lineLimit(1)
                    .truncationMode(.tail)
                
                Text(album.artist)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundColor(.gray)
                    .lineLimit(1)
                    .truncationMode(.tail)
                
                // Review preview
                if let review = review, !review.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "quote.opening")
                            .font(.system(size: 10))
                            .foregroundColor(.gray.opacity(0.7))
                            .padding(.top, 2)
                        
                        VStack(alignment: .leading, spacing: 4) {
                            Text(review)
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundColor(.black.opacity(0.8))
                                .lineLimit(showFullReview ? nil : 2)
                                .truncationMode(.tail)
                            
                            if review.count > 60 {
                                Button(action: {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        showFullReview.toggle()
                                    }
                                }) {
                                    Text(showFullReview ? "Show less" : "Show more")
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .foregroundColor(.blue)
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                        }
                    }
                    .padding(.top, 4)
                } else {
                    Text("No review yet")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundColor(.gray.opacity(0.6))
                        .italic()
                        .padding(.top, 2)
                }
                
                if let releaseDate = album.releaseDate {
                    Text(releaseDate.formatted(.dateTime.year()))
                        .font(.system(size: 11, weight: .regular, design: .rounded))
                        .foregroundColor(.gray.opacity(0.6))
                        .padding(.top, 2)
                }
            }
        }
        .frame(width: width)
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.1)) {
                isPressed = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                withAnimation(.easeInOut(duration: 0.1)) {
                    isPressed = false
                }
            }
        }
    }
}

// Enhanced Song Card with Review Display
struct SongCardWithReview: View {
    let song: Song
    let review: String?
    let width: CGFloat
    let height: CGFloat
    @State private var isPressed = false
    @State private var showFullReview = false
    
    init(song: Song, review: String? = nil, width: CGFloat = 150, height: CGFloat = 150) {
        self.song = song
        self.review = review
        self.width = width
        self.height = height
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                AsyncImage(url: URL(string: song.albumArtUrl)) { image in
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } placeholder: {
                    Rectangle()
                        .fill(Color.gray.opacity(0.15))
                        .overlay(
                            Image(systemName: "music.note")
                                .font(.system(size: width * 0.25))
                                .foregroundColor(.gray.opacity(0.5))
                        )
                }
                .frame(width: width, height: height)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.black.opacity(0.08), lineWidth: 1)
                )
                .shadow(
                    color: Color.black.opacity(0.1),
                    radius: 8,
                    x: 0,
                    y: 4
                )
                
                // Review indicator badge
                if let review = review, !review.isEmpty {
                    VStack {
                        HStack {
                            Spacer()
                            
                            HStack(spacing: 4) {
                                Image(systemName: "text.bubble.fill")
                                    .font(.system(size: 10))
                                    .foregroundColor(.white)
                                
                                Text("REVIEW")
                                    .font(.system(size: 8, weight: .bold, design: .rounded))
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                Capsule()
                                    .fill(Color.green)
                            )
                        }
                        
                        Spacer()
                    }
                    .padding(8)
                }
                
                // Subtle play button overlay on press
                if isPressed {
                    Circle()
                        .fill(Color.black.opacity(0.7))
                        .frame(width: 40, height: 40)
                        .overlay(
                            Image(systemName: "play.fill")
                                .font(.system(size: 16))
                                .foregroundColor(.white)
                        )
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .scaleEffect(isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isPressed)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(song.title)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundColor(.black)
                    .lineLimit(1)
                    .truncationMode(.tail)
                
                Text(song.artist)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundColor(.gray)
                    .lineLimit(1)
                    .truncationMode(.tail)
                
                // Review preview
                if let review = review, !review.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "quote.opening")
                            .font(.system(size: 10))
                            .foregroundColor(.gray.opacity(0.7))
                            .padding(.top, 2)
                        
                        VStack(alignment: .leading, spacing: 4) {
                            Text(review)
                                .font(.system(size: 12, weight: .medium, design: .rounded))
                                .foregroundColor(.black.opacity(0.8))
                                .lineLimit(showFullReview ? nil : 2)
                                .truncationMode(.tail)
                            
                            if review.count > 60 {
                                Button(action: {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        showFullReview.toggle()
                                    }
                                }) {
                                    Text(showFullReview ? "Show less" : "Show more")
                                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                                        .foregroundColor(.green)
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                        }
                    }
                    .padding(.top, 4)
                } else {
                    Text("No review yet")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundColor(.gray.opacity(0.6))
                        .italic()
                        .padding(.top, 2)
                }
            }
        }
        .frame(width: width)
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.1)) {
                isPressed = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                withAnimation(.easeInOut(duration: 0.1)) {
                    isPressed = false
                }
            }
        }
    }
}

struct StarRatingView: View {
    @Binding var rating: Int
    let maxRating: Int = 5
    let onRatingChanged: ((Int) -> Void)?
    let isEditable: Bool
    let size: CGFloat
    
    init(rating: Binding<Int>, onRatingChanged: ((Int) -> Void)? = nil, isEditable: Bool = true, size: CGFloat = 16) {
        self._rating = rating
        self.onRatingChanged = onRatingChanged
        self.isEditable = isEditable
        self.size = size
    }
    
    var body: some View {
        HStack(spacing: 4) {
            ForEach(1...maxRating, id: \.self) { index in
                Button(action: {
                    if isEditable {
                        rating = index
                        onRatingChanged?(index)
                    }
                }) {
                    Image(systemName: index <= rating ? "star.fill" : "star")
                        .foregroundColor(index <= rating ? .yellow : .gray)
                        .font(.system(size: size))
                }
                .disabled(!isEditable)
                .buttonStyle(PlainButtonStyle())
            }
        }
    }
} 
