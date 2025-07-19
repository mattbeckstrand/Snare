import SwiftUI

struct SettingsRow: View {
    let icon: String
    let title: String
    let subtitle: String?
    let titleColor: Color
    let hasDisclosure: Bool
    
    init(icon: String, title: String, subtitle: String? = nil, titleColor: Color = .primary, hasDisclosure: Bool = true) {
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.titleColor = titleColor
        self.hasDisclosure = hasDisclosure
    }
    
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .appForeground(AppColors.accent)
                .frame(width: 28, height: 28)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .appTextStyle(.body)
                    .foregroundColor(titleColor)
                
                if let subtitle = subtitle {
                    Text(subtitle)
                        .appTextStyle(.secondary)
                        .foregroundColor(.secondary)
                }
            }
            
            Spacer()
            
            if hasDisclosure {
                Image(systemName: "chevron.right")
                    .appTextStyle(.secondary)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
} 