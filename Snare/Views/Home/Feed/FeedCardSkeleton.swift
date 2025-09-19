import SwiftUI

struct FeedCardSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SkeletonView()
                    .frame(width: 40, height: 40)
                    .clipShape(Circle())
                VStack(alignment: .leading) {
                    SkeletonView()
                        .frame(width: 120, height: 16)
                        .cornerRadius(4)
                    SkeletonView()
                        .frame(width: 80, height: 12)
                        .cornerRadius(4)
                }
                Spacer()
            }
            
            SkeletonView()
                .frame(height: 200)
                .cornerRadius(8)
            
            SkeletonView()
                .frame(width: 250, height: 18)
                .cornerRadius(4)
        }
        .padding()
    }
}


