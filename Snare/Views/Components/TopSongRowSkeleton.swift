import SwiftUI

struct TopSongRowSkeleton: View {
    var body: some View {
        HStack(spacing: 8) {
            // Rank indicator skeleton
            RoundedRectangle(cornerRadius: 4)
                .fill(Color.gray.opacity(0.3))
                .frame(width: 12, height: 16)
                .shimmer()
            
            // Album artwork skeleton
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.gray.opacity(0.3))
                .frame(width: 44, height: 44)
                .shimmer()
            
            // Song details skeleton
            VStack(alignment: .leading, spacing: 4) {
                // Song title skeleton
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.3))
                    .frame(height: 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .shimmer()
                
                // Artist name skeleton
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.2))
                    .frame(height: 12)
                    .frame(maxWidth: 120, alignment: .leading)
                    .shimmer()
            }
            
            Spacer()
            
            // Listen count skeleton
            HStack(spacing: 3) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: 12, height: 12)
                    .shimmer()
                
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.gray.opacity(0.2))
                    .frame(width: 30, height: 12)
                    .shimmer()
            }
        }
        .padding(.vertical, 4)
    }
}

struct TopSongRowSkeleton_Previews: PreviewProvider {
    static var previews: some View {
        VStack(spacing: 8) {
            ForEach(0..<5, id: \.self) { _ in
                TopSongRowSkeleton()
            }
        }
        .padding()
    }
}