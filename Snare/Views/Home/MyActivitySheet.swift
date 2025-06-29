import SwiftUI

struct MyActivitySheet: View {
    @Binding var includeMyActivity: Bool
    @Environment(\.presentationMode) var presentationMode
    
    var body: some View {
        NavigationView {
            Form {
                Toggle("Include My Activity", isOn: $includeMyActivity)
            }
            .navigationTitle("Filter Activity")
            .navigationBarItems(trailing: Button("Done") {
                presentationMode.wrappedValue.dismiss()
            })
        }
    }
} 