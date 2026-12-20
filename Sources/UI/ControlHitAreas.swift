import SwiftUI

extension View {
    /// Call on the label, not outside Button, so the padding is interactive.
    func rowActionLabel(inList: Bool = true) -> some View {
        self
            .padding(.horizontal, inList ? 16 : 0)
            .padding(.vertical, inList ? 6 : 0)
            .frame(maxWidth: .infinity, minHeight: inList ? 52 : 44, alignment: .leading)
            .contentShape(Rectangle())
    }

    /// Keep the native editor on top: the background only fills unused space.
    func tapToFocusField(inList: Bool = false, horizontalPadding: CGFloat = 0) -> some View {
        modifier(FieldHitArea(inList: inList, horizontalPadding: horizontalPadding))
    }
}

private struct FieldHitArea: ViewModifier {
    let inList: Bool
    let horizontalPadding: CGFloat
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content
            .focused($focused)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, inList ? 16 : horizontalPadding)
            .padding(.vertical, inList || horizontalPadding > 0 ? 10 : 0)
            .frame(minHeight: inList ? 52 : 44)
            .background {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { if isEnabled { focused = true } }
                    .accessibilityHidden(true)
            }
            .listRowInsets(inList ? EdgeInsets() : nil)
    }
}

/// The text and its entire spacer form a single button. The native switch
/// keeps its own gesture; an enclosing tap gesture would toggle twice.
struct RowSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 0) {
            Button { configuration.isOn.toggle() } label: {
                configuration.label
                    .padding(.trailing, 8)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.switch)
        }
    }
}

/// A menu picker in a List otherwise only reacts on its trailing value.
struct RowChoiceMenu<Selection: Hashable, Options: View>: View {
    let title: String
    let value: String
    @Binding var selection: Selection
    var inList = true
    @ViewBuilder let options: () -> Options

    var body: some View {
        Menu {
            Picker(title, selection: $selection, content: options)
                .labelsHidden()
                .pickerStyle(.inline)
        } label: {
            LabeledContent {
                HStack(spacing: 5) {
                    Text(value)
                    Image(systemName: "chevron.up.chevron.down").font(.footnote)
                }
                .foregroundStyle(Theme.accent)
            } label: {
                Text(title).foregroundStyle(.primary)
            }
            .rowActionLabel(inList: inList)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(value))
        .listRowInsets(inList ? EdgeInsets() : nil)
    }
}
