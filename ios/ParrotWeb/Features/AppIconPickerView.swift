import SwiftUI

struct AppIconPickerView: View {
    @ObservedObject var model: BrowserModel
    @ObservedObject var settings: BrowserSettings

    @State private var statusMessage: String?

    private let columns = [
        GridItem(.adaptive(minimum: 92, maximum: 118), spacing: 14)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Toggle(isOn: $settings.syncAppIconToHomeLogo) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.t("sync_icon_home", lang: settings.effectiveLanguageCode))
                            .font(.subheadline.weight(.medium))
                        Text(L10n.t("sync_icon_home_desc", lang: settings.effectiveLanguageCode))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .liquidGlass(cornerRadius: 16, tint: settings.accentColor, tintOpacity: 0.05)

                if let statusMessage {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }

                ForEach(AppIconCategory.allCases) { category in
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(category.rawValue)
                                .font(.headline)
                            Spacer()
                            Text("\(AppIconOption.options(in: category).count)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }

                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(AppIconOption.options(in: category)) { option in
                                iconTile(option)
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .navigationTitle(L10n.t("app_icon", lang: settings.effectiveLanguageCode))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func iconTile(_ option: AppIconOption) -> some View {
        let isSelected = settings.selectedAppIconID == option.id
        return Button {
            selectIcon(option)
        } label: {
            VStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    Image(option.previewAssetName)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 68, height: 68)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(isSelected ? settings.accentColor : Color.primary.opacity(0.14), lineWidth: isSelected ? 3 : 1)
                        }
                        .shadow(color: Color.black.opacity(0.18), radius: 6, y: 3)

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(settings.accentColor)
                            .background(Circle().fill(Color(uiColor: .systemBackground)).padding(2))
                            .offset(x: 6, y: -6)
                    }
                }

                Text(option.title)
                    .font(.caption2.weight(isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? settings.accentColor : .primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(height: 28, alignment: .top)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .liquidGlass(
                cornerRadius: 16,
                tint: isSelected ? settings.accentColor : .clear,
                tintOpacity: isSelected ? 0.12 : 0.02
            )
        }
        .buttonStyle(.plain)
    }

    private func selectIcon(_ option: AppIconOption) {
        settings.selectedAppIconID = option.id
        AppIconOption.apply(option) { error in
            if let error {
                statusMessage = "Saved in ParrotWeb (\(error.localizedDescription))"
            } else {
                statusMessage = "App icon updated to \(option.title)"
                model.showToast("App icon: \(option.title)")
            }
        }
    }
}
