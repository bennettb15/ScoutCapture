import SwiftUI

/// Shared Reclassify management sheets independent of the older camera screen.
struct CameraManageDetailTypesView: View {

    let mode: CaptureLocationMode
    let profile: CaptureProfile
    @ObservedObject var model: DetailTypesModel
    @Environment(\.colorScheme) private var colorScheme
    private var theme: CameraPanelTheme { .forScheme(colorScheme) }

    @Environment(\.dismiss) private var dismiss
    @State private var editModeState: EditMode = .inactive
    @FocusState private var focusedRow: UUID?

    private var titleText: String {
        let prefix = profile == .residential ? "Residential" : "Commercial"
        let suffix = mode == .interior ? "Interior Detail Types" : "Exterior Detail Types"
        return "\(prefix) \(suffix)"
    }

    private var isEditing: Bool { editModeState == .active }

    var body: some View {
        NavigationStack {
            List {
                let items = model.types(for: mode, profile: profile)

                ForEach(items) { item in
                    rowView(item: item)
                }
                .onDelete { offsets in
                    withAnimation(.none) { model.delete(at: offsets, for: mode, profile: profile) }
                }
                .onMove { source, destination in
                    withAnimation(.none) { model.move(from: source, to: destination, for: mode, profile: profile) } // fixed label for iOS 26
                }
            }
            .environment(\.editMode, $editModeState)
            .listStyle(.insetGrouped)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(spacing: 10) {
                    Button {
                        dismiss()
                    } label: {
                        toolbarCapsuleLabel {
                            Text("Done")
                                .font(.system(size: 17, weight: .medium))
                        }
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 0)

                    Text(titleText)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(theme.label)
                        .minimumScaleFactor(0.72)
                        .lineLimit(1)

                    Spacer(minLength: 0)

                    HStack(spacing: 0) {
                        Button {
                            if editModeState != .active { editModeState = .active }
                            let newId = model.insertBlankItem(for: mode, profile: profile)
                            DispatchQueue.main.async { focusedRow = newId }
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(theme.label)
                                .frame(width: 44, height: 42)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            if editModeState == .active {
                                editModeState = .inactive
                                focusedRow = nil
                            } else {
                                editModeState = .active
                            }
                        } label: {
                            Group {
                                if editModeState == .active {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 17, weight: .medium))
                                } else {
                                    Text("Edit")
                                        .font(.system(size: 17, weight: .medium))
                                }
                            }
                            .foregroundColor(theme.label)
                            .frame(width: 72, height: 42)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(theme.fill)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(theme.stroke, lineWidth: 1)
                    )
                }
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .padding(.bottom, 4)
                .background(Color.clear)
            }
        }
    }

    @ViewBuilder
    private func toolbarCapsuleLabel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .foregroundColor(theme.label)
            .frame(minHeight: 42)
            .padding(.horizontal, 14)
            .padding(.vertical, 0)
            .background(theme.fill)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(theme.stroke, lineWidth: 1)
            )
    }

    @ViewBuilder
    private func rowView(item: DetailTypesModel.DetailTypeItem) -> some View {
        if isEditing {
            TextField("Name", text: bindingForRow(id: item.id))
                .focused($focusedRow, equals: item.id)
                .submitLabel(.done)
                .onSubmit { focusedRow = nil }
        } else {
            HStack(spacing: 10) {
                Text(item.name.isEmpty ? " " : item.name)
                    .font(.system(size: 16, weight: .regular))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Spacer(minLength: 0)
            }
        }
    }

    private func bindingForRow(id: UUID) -> Binding<String> {
        Binding(
            get: {
                let items = model.types(for: mode, profile: profile)
                return items.first(where: { $0.id == id })?.name ?? ""
            },
            set: { newValue in
                withAnimation(.none) {
                    model.updateItem(newValue, id: id, for: mode, profile: profile)
                }
            }
        )
    }
}

struct CameraManageBuildingsSheet: View {
    @Environment(\.colorScheme) private var colorScheme
    private var theme: CameraPanelTheme { .forScheme(colorScheme) }
    @Environment(\.editMode) private var editMode

    @Binding var options: [String]
    @Binding var selectedBuilding: String
    let buildingCodeForOption: (String) -> String
    let buildingFullLabelForOption: (String) -> String
    let onClose: () -> Void
    @State private var editModeState: EditMode = .inactive
    @FocusState private var focusedIndex: Int?

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(options.indices), id: \.self) { index in
                    if editModeState == .active {
                        TextField("Building", text: Binding(
                            get: {
                                guard options.indices.contains(index) else { return "" }
                                return options[index]
                            },
                            set: { newValue in
                                guard options.indices.contains(index) else { return }
                                options[index] = newValue
                            }
                        ))
                        .focused($focusedIndex, equals: index)
                        .submitLabel(.done)
                    } else {
                        let option = options[index]
                        HStack(spacing: 10) {
                            Text(buildingFullLabelForOption(option))
                                .font(.system(size: 16, weight: .medium))
                                .foregroundColor(.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)

                            Spacer(minLength: 0)
                        }
                    }
                }
                .onDelete { offsets in
                    options.remove(atOffsets: offsets)
                }
                .onMove { source, destination in
                    options.move(fromOffsets: source, toOffset: destination)
                }
            }
            .listStyle(.insetGrouped)
            .environment(\.editMode, $editModeState)
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(spacing: 10) {
                    Button(action: onClose) {
                        Text("Done")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(theme.label)
                            .frame(minHeight: 42)
                            .padding(.horizontal, 14)
                            .background(theme.fill)
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(theme.stroke, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 0)

                    Text("Buildings")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(theme.label)
                        .lineLimit(1)

                    Spacer(minLength: 0)

                    HStack(spacing: 0) {
                        Button {
                            if editModeState != .active { editModeState = .active }
                            options.append("New Building")
                            focusedIndex = max(0, options.count - 1)
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(theme.label)
                                .frame(width: 44, height: 42)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            if editModeState == .active {
                                editModeState = .inactive
                                focusedIndex = nil
                            } else {
                                editModeState = .active
                            }
                        } label: {
                            Group {
                                if editModeState == .active {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 17, weight: .medium))
                                } else {
                                    Text("Edit")
                                        .font(.system(size: 17, weight: .medium))
                                }
                            }
                            .foregroundColor(theme.label)
                            .frame(width: 72, height: 42)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(theme.fill)
                    .clipShape(Capsule())
                    .overlay(
                        Capsule()
                            .stroke(theme.stroke, lineWidth: 1)
                    )
                }
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .padding(.bottom, 4)
            }
            .onDisappear {
                let cleaned = options
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                options = cleaned.isEmpty ? ["B1", "B2", "B3", "B4", "B5", "Add"] : cleaned
                let selectedCode = buildingCodeForOption(selectedBuilding)
                if options.contains(where: { buildingCodeForOption($0) == selectedCode }) == false {
                    selectedBuilding = buildingCodeForOption(options[0])
                } else {
                    selectedBuilding = selectedCode
                }
            }
        }
    }
}
