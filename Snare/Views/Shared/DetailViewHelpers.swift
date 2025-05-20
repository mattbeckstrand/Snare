import SwiftUI

struct Comment: Identifiable {
    let id: UUID
    let user: UserStub
    let text: String
}

struct UserStub {
    let name: String
    let avatarUrl: String?
}

struct ExpandingTextEditor: View {
    @Binding var text: String
    var placeholder: String
    @State private var dynamicHeight: CGFloat = 40
    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder).foregroundColor(.gray).padding(.horizontal, 4).padding(.vertical, 8)
            }
            TextEditor(text: $text)
                .frame(minHeight: dynamicHeight, maxHeight: 160)
                .background(GeometryReader { geo in
                    Color.clear.onAppear { dynamicHeight = geo.size.height }
                })
        }
    }
} 