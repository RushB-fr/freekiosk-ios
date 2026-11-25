import SwiftUI

// Settings building blocks, one per Android component in `freekiosk/src/components/settings/`.

/// White card with an icon and a title (`SettingsSection.tsx`).
struct SettingsSection<Content: View>: View {
    let title: LocalizedStringKey
    let icon: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Spacing.sm) {
                Image(systemName: icon)
                    .foregroundStyle(Colors.textPrimary)
                    .frame(width: Spacing.iconSize)
                Text(title).textStyle(Typography.label)
            }
            .padding(.bottom, Spacing.md)
            content
        }
        .padding(Spacing.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Spacing.cardRadius).fill(Colors.surface))
        .overlay(RoundedRectangle(cornerRadius: Spacing.cardRadius).stroke(Colors.borderLight, lineWidth: 1))
        .shadow(color: Colors.shadow.opacity(0.06), radius: 12, y: 4)
        .padding(.bottom, Spacing.sectionMargin)
    }
}

/// Label, hint and a switch on the right (`SettingsSwitch.tsx`).
struct SettingsSwitch: View {
    let label: LocalizedStringKey
    var hint: LocalizedStringKey?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(label).textStyle(Typography.label)
                if let hint { Text(hint).textStyle(Typography.hint) }
            }
        }
        .tint(Colors.primary)
        .padding(.vertical, Spacing.sm)
    }
}

/// Tinted box with a coloured left border (`SettingsInfoBox.tsx`).
struct SettingsInfoBox: View {
    enum Kind { case info, warning, success, error }
    let kind: Kind
    let text: LocalizedStringKey

    private var colors: (background: Color, border: Color) {
        switch kind {
        case .info: (Colors.cardInfo, Colors.info)
        case .warning: (Colors.cardWarning, Colors.warning)
        case .success: (Colors.cardSuccess, Colors.success)
        case .error: (Colors.cardError, Colors.error)
        }
    }

    var body: some View {
        Text(text)
            .textStyle(Typography.body)
            .lineSpacing(4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Spacing.cardPadding)
            .background(colors.background)
            .overlay(alignment: .leading) { Rectangle().fill(colors.border).frame(width: 4) }
            .clipShape(RoundedRectangle(cornerRadius: Spacing.inputRadius))
            .padding(.top, Spacing.sm)
    }
}

/// Label, text field and hint (`SettingsInput.tsx`).
struct SettingsInput: View {
    let label: LocalizedStringKey
    let placeholder: LocalizedStringKey
    var hint: LocalizedStringKey?
    var error: LocalizedStringKey?
    var keyboard: UIKeyboardType = .default
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).textStyle(Typography.label).padding(.bottom, Spacing.sm)
            TextField(placeholder, text: $text)
                .font(.system(size: FontSizes.lg))
                .foregroundStyle(Colors.textPrimary)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, Spacing.inputPadding)
                .frame(minHeight: Spacing.inputHeight)
                .background(RoundedRectangle(cornerRadius: Spacing.inputRadius).fill(Colors.surfaceVariant))
                .overlay(
                    RoundedRectangle(cornerRadius: Spacing.inputRadius)
                        .stroke(error == nil ? Colors.border : Colors.error, lineWidth: error == nil ? 1 : 2)
                )
            if let error {
                Text(error).textStyle(TextStyle(size: FontSizes.sm, weight: .regular, color: Colors.error))
                    .padding(.top, Spacing.xs)
            } else if let hint {
                Text(hint).textStyle(Typography.hint).padding(.top, Spacing.xs)
            }
        }
        .padding(.bottom, Spacing.md)
    }
}

/// Side-by-side options, the selected one filled with the brand colour (`SettingsModeSelector.tsx`).
struct SettingsModeSelector<Value: Hashable>: View {
    let label: LocalizedStringKey
    let options: [(value: Value, title: LocalizedStringKey, icon: String)]
    var hint: LocalizedStringKey?
    @Binding var selection: Value

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(label).textStyle(Typography.label)
            HStack(spacing: Spacing.sm) {
                ForEach(options, id: \.value) { option in
                    let selected = option.value == selection
                    Button { selection = option.value } label: {
                        Label(option.title, systemImage: option.icon)
                            .font(Typography.label.font)
                            .foregroundStyle(selected ? Colors.textOnPrimary : Colors.textSecondary)
                            .padding(.vertical, Spacing.md)
                            .frame(maxWidth: .infinity)
                            .background(RoundedRectangle(cornerRadius: Spacing.inputRadius)
                                .fill(selected ? Colors.primary : Colors.surface))
                            .overlay(RoundedRectangle(cornerRadius: Spacing.inputRadius)
                                .stroke(selected ? Colors.primary : Colors.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            if let hint { Text(hint).textStyle(Typography.hint) }
        }
        .padding(.bottom, Spacing.md)
    }
}

/// Label, presets, big value and a slider (`SettingsSlider.tsx`).
struct SettingsSlider: View {
    let label: LocalizedStringKey
    var hint: LocalizedStringKey?
    let range: ClosedRange<Double>
    var step: Double = 1
    var presets: [Double] = []
    let format: (Double) -> String
    @Binding var value: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).textStyle(Typography.label).padding(.bottom, Spacing.sm)
            if let hint { Text(hint).textStyle(Typography.hint).padding(.bottom, Spacing.md) }
            if !presets.isEmpty {
                HStack(spacing: Spacing.sm) {
                    ForEach(presets, id: \.self) { preset in
                        let active = preset == value
                        Button { value = preset } label: {
                            Text(format(preset))
                                .font(.system(size: FontSizes.sm, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? Colors.textOnPrimary : Colors.textSecondary)
                                .padding(.vertical, Spacing.sm)
                                .padding(.horizontal, Spacing.lg)
                                .background(RoundedRectangle(cornerRadius: 6).fill(active ? Colors.primary : Colors.surface))
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(active ? Colors.primary : Colors.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, Spacing.md)
            }
            Text(format(value))
                .textStyle(Typography.value)
                .frame(maxWidth: .infinity)
                .padding(.bottom, Spacing.sm)
            Slider(value: $value, in: range, step: step)
                .tint(Colors.primary)
        }
        .padding(.bottom, Spacing.md)
    }
}

/// Status badge under the settings title (Android "Device Owner Active"; on iOS, Guided Access).
struct StatusBadge: View {
    let isActive: Bool
    let activeText: LocalizedStringKey
    let inactiveText: LocalizedStringKey

    var body: some View {
        Label(isActive ? activeText : inactiveText,
              systemImage: isActive ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
            .font(.system(size: FontSizes.md, weight: .semibold))
            .foregroundStyle(isActive ? Colors.successDark : Colors.warningDark)
            .padding(.vertical, Spacing.sm)
            .padding(.horizontal, Spacing.md)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: Spacing.inputRadius)
                .fill(isActive ? Colors.successLight : Colors.warningLight))
            .overlay(RoundedRectangle(cornerRadius: Spacing.inputRadius)
                .stroke(isActive ? Colors.success : Colors.warning, lineWidth: 1))
    }
}

/// Vertical list of choices with a check mark (`SettingsRadioGroup.tsx`).
struct SettingsRadioGroup<Value: Hashable>: View {
    var hint: LocalizedStringKey?
    let options: [(value: Value, title: LocalizedStringKey)]
    @Binding var selection: Value

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let hint { Text(hint).textStyle(Typography.hint).padding(.bottom, Spacing.sm) }
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Button { selection = option.value } label: {
                    HStack {
                        Text(option.title).textStyle(Typography.label)
                        Spacer()
                        Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                            .font(.system(size: 22))
                            .foregroundStyle(selected ? Colors.primary : Colors.textDisabled)
                    }
                    .padding(.vertical, Spacing.sm)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

/// Editable list of URLs or patterns (`UrlListEditor.tsx`): add field, entries with a delete button.
struct UrlListEditor: View {
    @Binding var items: [String]
    var placeholder: LocalizedStringKey = "https://example.com"
    var emptyHint: LocalizedStringKey = "No URLs added yet"
    /// Returns the entry to store, or nil when the text is not acceptable.
    var validate: (String) -> String? = { $0 }
    var maxItems = 50

    @State private var newItem = ""
    @State private var invalid = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if items.isEmpty {
                Text(emptyHint).textStyle(Typography.hint)
            }
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack {
                    Text(verbatim: item)
                        .textStyle(Typography.body)
                        .lineLimit(2)
                        .truncationMode(.middle)
                    Spacer()
                    Button { items.remove(at: index) } label: {
                        Image(systemName: "trash").foregroundStyle(Colors.error)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove")
                }
                .padding(.vertical, Spacing.xs)
                Divider()
            }
            HStack(spacing: Spacing.sm) {
                TextField(placeholder, text: $newItem)
                    .font(.system(size: FontSizes.lg))
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .padding(.horizontal, Spacing.inputPadding)
                    .frame(minHeight: Spacing.inputHeight)
                    .background(RoundedRectangle(cornerRadius: Spacing.inputRadius).fill(Colors.surfaceVariant))
                    .overlay(RoundedRectangle(cornerRadius: Spacing.inputRadius)
                        .stroke(invalid ? Colors.error : Colors.border, lineWidth: invalid ? 2 : 1))
                    .onSubmit(add)
                    .onChange(of: newItem) { _ in invalid = false }
                Button(action: add) {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(Colors.textOnPrimary)
                        .frame(width: Spacing.inputHeight, height: Spacing.inputHeight)
                        .background(RoundedRectangle(cornerRadius: Spacing.inputRadius).fill(Colors.primary))
                }
                .accessibilityLabel("Add")
                .disabled(items.count >= maxItems)
            }
        }
        .padding(.bottom, Spacing.md)
    }

    private func add() {
        let text = newItem.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let entry = validate(text), !items.contains(entry) else {
            invalid = !text.isEmpty
            return
        }
        items.append(entry)
        newItem = ""
    }
}
