import SwiftUI
import UIKit

// Helper view for review text with Instagram-style truncation and modal
struct ReviewTextWithShowMore: View {
    let text: String
    @Binding var isTruncated: Bool
    @Binding var showFullReview: Bool
    var availableHeight: CGFloat
    let enableShowMore: Bool
    
    @State private var needsTruncation: Bool = false
    @State private var truncatedText: String = ""
    @State private var maxLines: Int = 3 // will be set dynamically
    
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            if needsTruncation {
                // Truncated text with off-white ... more
                (
                    Text(truncatedText)
                        .font(.system(size: 15, weight: .regular))
                        .foregroundColor(.white)
                    +
                    Text("... more")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Color(white: 0.8))
                )
                .multilineTextAlignment(.leading)
                .lineLimit(maxLines)
                .shadow(color: .black.opacity(0.5), radius: 2)
            } else {
                Text(text.isEmpty ? "No review text yet." : text)
                    .font(.system(size: 15, weight: .regular))
                    .foregroundColor(text.isEmpty ? .gray : .white)
                    .italic(text.isEmpty)
                    .multilineTextAlignment(.leading)
                    .lineLimit(nil)
                    .shadow(color: .black.opacity(0.5), radius: 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            updateTruncation()
        }
        .padding(.top, 0)
        .contentShape(Rectangle())
        .onTapGesture {
            if isTruncated {
                showFullReview = true
            }
        }
    }
    
    private func updateTruncation() {
        let font = UIFont.systemFont(ofSize: 16)
        let lineHeight = font.lineHeight
        let lines = max(1, Int(availableHeight / lineHeight))
        maxLines = lines
        let label = UILabel()
        label.numberOfLines = maxLines
        label.font = font
        label.text = text
        let width = UIScreen.main.bounds.width - 32 - 60
        let size = label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        let fullSize = UILabel()
        fullSize.numberOfLines = 0
        fullSize.font = font
        fullSize.text = text
        let fullTextSize = fullSize.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        needsTruncation = size.height < fullTextSize.height
        isTruncated = needsTruncation
        if needsTruncation {
            truncatedText = truncateTextToLines(text: text, maxLines: maxLines, font: font, width: width)
        } else {
            truncatedText = text
        }
    }
    
    private func truncateTextToLines(text: String, maxLines: Int, font: UIFont, width: CGFloat) -> String {
        // Binary search to find the cutoff point, always leave room for ... more
        let moreLength = 8 // length of "... more"
        var low = 0
        var high = max(0, text.count - moreLength)
        var mid = 0
        var result = text
        while low < high {
            mid = (low + high) / 2
            let candidate = String(text.prefix(mid))
            let label = UILabel()
            label.numberOfLines = maxLines
            label.font = font
            label.text = candidate + "... more"
            let size = label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            if size.height > font.lineHeight * CGFloat(maxLines) * 1.1 {
                high = mid
            } else {
                result = candidate
                low = mid + 1
            }
        }
        return result
    }
} 