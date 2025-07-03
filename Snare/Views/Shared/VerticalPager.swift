import SwiftUI

/// A lightweight vertical pager that guarantees each page exactly matches the viewport height.
/// Internally it uses a rotated TabView so we get native paging behaviour without cumulative offset.
struct VerticalPager<Page: View>: View {
    @Binding var selection: Int
    let pages: [Page]

    var body: some View {
        GeometryReader { proxy in
            TabView(selection: $selection) {
                ForEach(pages.indices, id: \.self) { idx in
                    pages[idx]
                        .rotationEffect(.degrees(-90)) // compensate rotation
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .tag(idx)
                }
            }
            .frame(width: proxy.size.height, height: proxy.size.width)
            .rotationEffect(.degrees(90), anchor: .topLeading)
            .offset(x: proxy.size.width)
            .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
        }
    }
}