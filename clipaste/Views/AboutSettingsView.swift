import AppKit
import SwiftUI

struct AboutSettingsView: View {
    var body: some View {
        Form {
            brandSection
        }
        .settingsPageChrome()
    }
}

// MARK: - Brand Header

private extension AboutSettingsView {
    var brandSection: some View {
        Section {
            VStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 84, height: 84)
                    .clipShape(.rect(cornerRadius: 22))
                    .shadow(color: .black.opacity(0.12), radius: 16, y: 8)

                Text(AppMetadata.displayName)
                    .font(.system(size: 34, weight: .bold))
                    .tracking(-0.8)

                HStack(spacing: 0) {
                    Text("Version")
                    Text(verbatim: " \(AppMetadata.displayVersion)")
                }
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(.secondary)

                Text("Quickly review, search, and re-paste recently copied content.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
        .listRowBackground(Color.clear)
    }
}

#Preview {
    AboutSettingsView()
}
