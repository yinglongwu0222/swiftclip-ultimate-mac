import SwiftClipCore
import SwiftUI

public struct EditorModalOverlay: View {
    @ObservedObject public var store: AppStore
    public let modal: EditorModal

    public var body: some View {
        switch modal {
        case .newSnippet(let preselectedCategoryID):
            SnippetEditorCard(
                store: store,
                existingItem: nil,
                preselectedCategoryID: preselectedCategoryID
            )
        case .editItem(let item):
            SnippetEditorCard(
                store: store,
                existingItem: item,
                preselectedCategoryID: nil
            )
        case .newCategory:
            CategoryEditorCard(store: store, existingCategory: nil)
        case .editCategory(let category):
            CategoryEditorCard(store: store, existingCategory: category)
        }
    }
}

private struct SnippetEditorCard: View {
    @ObservedObject var store: AppStore
    let existingItem: ClipItem?
    let preselectedCategoryID: UUID?

    @State private var title: String
    @State private var content: String
    @State private var isFavorite: Bool
    @State private var selectedCategoryID: UUID?

    init(store: AppStore, existingItem: ClipItem?, preselectedCategoryID: UUID?) {
        self.store = store
        self.existingItem = existingItem
        self.preselectedCategoryID = preselectedCategoryID
        _title = State(initialValue: existingItem?.title ?? "")
        _content = State(initialValue: existingItem?.text ?? "")
        if let existing = existingItem {
            _selectedCategoryID = State(initialValue: existing.primaryCategoryID)
            _isFavorite = State(initialValue: existing.isInFavoritesBucket)
        } else if let pre = preselectedCategoryID {
            _selectedCategoryID = State(initialValue: pre)
            _isFavorite = State(initialValue: false)
        } else {
            _selectedCategoryID = State(initialValue: nil)
            _isFavorite = State(initialValue: true)
        }
    }

    var body: some View {
        let l10n = store.l10n
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(existingItem == nil ? l10n.newSnippet : l10n.editItem)
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                Button {
                    store.activeModal = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            TextField(l10n.snippetTitlePlaceholder, text: $title)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12.5))

            TextEditor(text: $content)
                .font(.system(size: 12.5))
                .frame(height: 124)
                .padding(4)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(nsColor: .textBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.8)
                )

            Text(l10n.templateHint)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)

            // Exclusive Single-Bucket Destination Picker
            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.categories)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        // Favorites bucket
                        let favSelected = isFavorite && selectedCategoryID == nil
                        Button {
                            selectedCategoryID = nil
                            isFavorite = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: favSelected ? "checkmark" : "star.fill")
                                    .font(.system(size: 10, weight: .bold))
                                Text(l10n.filterFavorites)
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .foregroundStyle(favSelected ? Color.white : Color.primary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                Capsule().fill(favSelected ? Color(nsColor: .systemOrange) : Color.primary.opacity(0.07))
                            )
                        }
                        .buttonStyle(.plain)

                        // Exclusive Category folders
                        ForEach(store.categories) { cat in
                            let active = selectedCategoryID == cat.id
                            Button {
                                selectedCategoryID = cat.id
                                isFavorite = false
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: active ? "checkmark" : cat.symbolName)
                                        .font(.system(size: 10, weight: .bold))
                                    Text(cat.localizedName(using: l10n))
                                        .font(.system(size: 11, weight: .medium))
                                }
                                .foregroundStyle(active ? Color.white : Color.primary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule().fill(active ? cat.color.swiftUIColor : Color.primary.opacity(0.07))
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        // Uncategorized (All only)
                        let uncatSelected = !isFavorite && selectedCategoryID == nil
                        Button {
                            selectedCategoryID = nil
                            isFavorite = false
                        } label: {
                            Text(l10n.uncategorizedLabel)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(uncatSelected ? Color.white : Color.secondary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule().fill(uncatSelected ? Color.accentColor : Color.primary.opacity(0.07))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack {
                Spacer()
                Button(l10n.cancel) {
                    store.activeModal = nil
                }
                .keyboardShortcut(.cancelAction)

                Button(l10n.save) {
                    let catArray = selectedCategoryID.map { [$0] } ?? []
                    if let existing = existingItem {
                        store.updateItem(
                            id: existing.id,
                            title: title,
                            content: content,
                            isFavorite: selectedCategoryID == nil ? isFavorite : false,
                            categoryIDs: catArray
                        )
                    } else {
                        store.createManualSnippet(
                            title: title,
                            content: content,
                            isFavorite: selectedCategoryID == nil ? isFavorite : false,
                            categoryIDs: catArray
                        )
                    }
                    store.activeModal = nil
                }
                .buttonStyle(.borderedProminent)
                .disabled(content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
        .frame(width: 390)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor))
                .shadow(color: .black.opacity(0.28), radius: 18, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8)
        )
    }
}

private struct CategoryEditorCard: View {
    @ObservedObject var store: AppStore
    let existingCategory: ClipCategory?

    @State private var name: String
    @State private var symbolName: String
    @State private var color: ClipCategoryColor

    init(store: AppStore, existingCategory: ClipCategory?) {
        self.store = store
        self.existingCategory = existingCategory
        _name = State(initialValue: existingCategory?.localizedName(using: store.l10n) ?? "")
        _symbolName = State(initialValue: existingCategory?.symbolName ?? "tag.fill")
        _color = State(initialValue: existingCategory?.color ?? .blue)
    }

    var body: some View {
        let l10n = store.l10n
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Text(existingCategory == nil ? l10n.addCategory : l10n.editCategory)
                    .font(.system(size: 14, weight: .semibold))
                Spacer()
                // Live Pill Preview
                HStack(spacing: 5) {
                    Image(systemName: symbolName)
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? l10n.categories : name)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(color.swiftUIColor))
            }

            TextField(l10n.categoryNamePlaceholder, text: $name)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12.5))

            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.colorLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    ForEach(ClipCategoryColor.allCases, id: \.self) { option in
                        Button {
                            color = option
                        } label: {
                            Circle()
                                .fill(option.swiftUIColor)
                                .frame(width: 22, height: 22)
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.white, lineWidth: color == option ? 2.5 : 0)
                                )
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.primary.opacity(color == option ? 0.35 : 0.08), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(l10n.iconLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 6) {
                    ForEach(ClipCategory.curatedSymbols, id: \.self) { sym in
                        let selected = symbolName == sym
                        Button {
                            symbolName = sym
                        } label: {
                            Image(systemName: sym)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(selected ? Color.white : Color.primary)
                                .frame(width: 32, height: 28)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(selected ? color.swiftUIColor : Color.primary.opacity(0.06))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack {
                Spacer()
                Button(l10n.cancel) {
                    store.activeModal = nil
                }
                Button(l10n.save) {
                    if let existing = existingCategory {
                        store.updateCategory(id: existing.id, name: name, symbolName: symbolName, color: color)
                    } else {
                        store.createCategory(name: name, symbolName: symbolName, color: color)
                    }
                    store.activeModal = nil
                }
                .buttonStyle(.borderedProminent)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
        .frame(width: 360)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .windowBackgroundColor))
                .shadow(color: .black.opacity(0.28), radius: 18, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8)
        )
    }
}
