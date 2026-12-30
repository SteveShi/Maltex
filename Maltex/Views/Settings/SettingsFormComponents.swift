import SwiftUI

struct SettingsSidebarIcon: View {
    let systemImage: String
    let color: Color

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(
                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                    .fill(color.gradient)
            )
    }
}

struct SettingsFieldLabel: View {
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey?

    init(_ title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil) {
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct SettingsNumberRow: View {
    static let defaultFieldWidth: CGFloat = 76
    static let trailingAccessoryWidth: CGFloat = 36
    static let accessorySpacing: CGFloat = 6
    static let totalControlWidth: CGFloat = defaultFieldWidth + accessorySpacing + trailingAccessoryWidth

    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey?
    @Binding var value: Int
    let range: ClosedRange<Int>?
    let unit: LocalizedStringKey?
    let fieldWidth: CGFloat
    let reserveTrailingSlot: Bool

    init(
        _ title: LocalizedStringKey,
        subtitle: LocalizedStringKey? = nil,
        value: Binding<Int>,
        range: ClosedRange<Int>? = nil,
        unit: LocalizedStringKey? = nil,
        fieldWidth: CGFloat = SettingsNumberRow.defaultFieldWidth,
        reserveTrailingSlot: Bool = false
    ) {
        self.title = title
        self.subtitle = subtitle
        self._value = value
        self.range = range
        self.unit = unit
        self.fieldWidth = fieldWidth
        self.reserveTrailingSlot = reserveTrailingSlot
    }

    private var showsTrailingSlot: Bool {
        range != nil || unit != nil || reserveTrailingSlot
    }

    var body: some View {
        LabeledContent {
            HStack(spacing: Self.accessorySpacing) {
                TextField("", value: $value, format: .number.grouping(.never))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.trailing)
                    .frame(width: fieldWidth)

                if showsTrailingSlot {
                    HStack(spacing: 0) {
                        if let range {
                            Stepper("", value: $value, in: range)
                                .labelsHidden()
                        } else if let unit {
                            Text(unit)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(width: Self.trailingAccessoryWidth, alignment: .leading)
                }
            }
        } label: {
            SettingsFieldLabel(title, subtitle: subtitle)
        }
    }
}

enum SettingsEngineContext {
    @MainActor
    static func isAria2NextSelected(settings: SettingsStore, taskStore: TaskStore) -> Bool {
        settings.aria2BinarySource == .bundledAria2Next
            || (settings.aria2BinarySource == .custom
                && taskStore.isConnected
                && taskStore.engineCapabilities.isAria2Next)
    }

    static func speedLimitDescription(isAria2Next: Bool) -> LocalizedStringKey {
        isAria2Next
            ? "0 为不限；纯数字按 KB/s，支持 K/M/G 与小数（如 1.5M）"
            : "0 为不限；纯数字按 KB/s，支持整数 K/M（如 512K、2M）"
    }
}
