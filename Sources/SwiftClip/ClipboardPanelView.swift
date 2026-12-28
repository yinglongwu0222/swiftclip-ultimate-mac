import AppKit
import SwiftClipCore
import SwiftUI

public struct ClipboardPanelView: View {
    @ObservedObject public var store: AppStore
    public var onTogglePreviewSize: () -> Void
    public var onDismiss: () -> Void

    @FocusState private var isSearchFocused: Bool
    @State private var hoveredItemID: UUID?

    public var body: some View {
        let l10n = store.l10n
        ZStack {
            VisualEffectBackground(material: .popover, blendingMode: .behindWindow, state: .active)

            VStack(spacing: 0) {
                searchHeader(l10n: l10n)
                Divider().opacity(0.45)
                categoryBar(l10n: l10n)
                Divider().opacity(0.4)

                HStack(spacing: 0) {
                    clipListPane(l10n: l10n)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if store.settings.showPreviewPane {
                        Divider().opacity(0.45)
                        PreviewInspectorPane(store: store)
                            .frame(width: 296)
                            .frame(maxHeight: .infinity)
                    }
                }

                Divider().opacity(0.45)
                shortcutFooterBar(l10n: l10n)
            }

            if let modal = store.activeModal {
                Color.black.opacity(0.24)
                    .ignoresSafeArea()
                    .onTapGesture { store.activeModal = nil }

                EditorModalOverlay(store: store, modal: modal)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.28), Color.primary.opacity(0.12)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.9
                )
        )
        .onAppear {
            DispatchQueue.main.async {
                isSearchFocused = true
            }
        }
        .onChange(of: store.focusSearchToken) { _, _ in
            DispatchQueue.main.async {
                isSearchFocused = true
            }
        }
        .animation(.easeOut(duration: 0.14), value: store.activeModal)
    }

    // MARK: - Search Header

    @ViewBuilder
    private func searchHeader(l10n: L10n) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)

            TextField(l10n.searchPlaceholder, text: $store.searchQuery)
                .textFieldStyle(.plain)
                .font(.system(size: 14.5, weight: .regular))
                .focused($isSearchFocused)

            if !store.searchQuery.isEmpty || store.selectedKindFilter != nil {
                Button {
                    store.searchQuery = ""
                    store.selectedKindFilter = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            // Paste Queue Active Badge
            if !store.pasteQueueIDs.isEmpty || store.isAutoQueueEnabled {
                Menu {
                    Button("\(l10n.pasteNextInQueue) (\(store.settings.queuePasteHotkey.displayString))") {
                        store.pasteNextInQueue()
                    }
                    .disabled(store.pasteQueueIDs.isEmpty)
                    Toggle(l10n.autoQueueMode, isOn: $store.isAutoQueueEnabled)
                    Divider()
                    Button(l10n.clearQueue, role: .destructive) {
                        store.clearQueue()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "list.number")
                            .font(.system(size: 10, weight: .bold))
                        Text(l10n.queueCountPill(store.pasteQueueIDs.count))
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color(nsColor: .systemIndigo)))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("\(l10n.queueTitle) · \(store.settings.queuePasteHotkey.displayString)")
            }

            // Compact Content-Type Filter Menu
            Menu {
                Button {
                    store.selectedKindFilter = nil
                } label: {
                    Text(store.selectedKindFilter == nil ? "✓ \(l10n.typeFilterAll)" : l10n.typeFilterAll)
                }
                Divider()
                ForEach([ClipKind.text, .image, .link, .color, .file], id: \.self) { kind in
                    Button {
                        store.selectedKindFilter = kind
                    } label: {
                        let active = store.selectedKindFilter == kind
                        Text(active ? "✓ \(l10n.kindLabel(kind))" : l10n.kindLabel(kind))
                    }
                }
                Divider()
                Toggle(l10n.autoQueueMode, isOn: $store.isAutoQueueEnabled)
            } label: {
                Image(systemName: store.selectedKindFilter == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(store.selectedKindFilter == nil ? Color.secondary : Color.accentColor)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.primary.opacity(store.selectedKindFilter == nil ? 0.05 : 0.12)))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(l10n.typeFilterAll)

            Text(l10n.itemCountLabel(store.filteredItems.count))
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.primary.opacity(0.05)))

            // iCloud Sync Indicator Button
            syncStatusButton(l10n: l10n)

            // New Reusable Snippet
            Button {
                let preselected: UUID?
                if case .category(let cid) = store.selectedFilter {
                    preselected = cid
                } else {
                    preselected = nil
                }
                store.activeModal = .newSnippet(preselectedCategoryID: preselected)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.primary.opacity(0.06)))
            }
            .buttonStyle(.plain)
            .help("\(l10n.newSnippet) (⌘N)")

            // Toggle Preview Inspector
            Button {
                store.updateSettings { $0.showPreviewPane.toggle() }
                onTogglePreviewSize()
            } label: {
                Image(systemName: "sidebar.right")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(store.settings.showPreviewPane ? Color.accentColor : Color.secondary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.primary.opacity(store.settings.showPreviewPane ? 0.1 : 0.05)))
            }
            .buttonStyle(.plain)
            .help("\(l10n.previewTitle) (⌘I)")

            // Settings
            Button {
                onDismiss()
                store.onRequestOpenSettings?()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.primary.opacity(0.05)))
            }
            .buttonStyle(.plain)
            .help("\(l10n.settings) (⌘,)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    @ViewBuilder
    private func syncStatusButton(l10n: L10n) -> some View {
        let iconAndColor: (String, Color, String) = {
            switch store.syncStatus {
            case .synced(let date):
                return ("icloud.fill", Color(nsColor: .systemBlue), "\(l10n.syncStatusIdle) · \(l10n.relativeTime(from: date))")
            case .syncing:
                return ("arrow.triangle.2.circlepath.icloud", Color(nsColor: .systemBlue), l10n.syncStatusSyncing)
            case .disabled:
                return ("icloud.slash", Color.secondary.opacity(0.65), l10n.syncStatusDisabled)
            case .unavailable:
                return ("icloud.slash", Color.secondary.opacity(0.55), l10n.syncStatusUnavailable)
            case .error(let msg):
                return ("exclamationmark.icloud", Color(nsColor: .systemOrange), msg)
            }
        }()

        Button {
            if store.settings.iCloudSyncEnabled {
                store.triggerManualSync()
            } else {
                onDismiss()
                store.onRequestOpenSettings?()
            }
        } label: {
            Image(systemName: iconAndColor.0)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(iconAndColor.1)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Color.primary.opacity(0.05)))
        }
        .buttonStyle(.plain)
        .help(iconAndColor.2)
    }

    // MARK: - Category Filter Pill Bar

    @ViewBuilder
    private func categoryBar(l10n: L10n) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    CategoryPill(
                        title: l10n.filterAll,
                        symbolName: "tray.full.fill",
                        tint: .accentColor,
                        count: store.snapshot.items.count,
                        isSelected: store.selectedFilter == .all
                    ) {
                        store.selectedFilter = .all
                    }
                    .id("filter-all")
                    .contextMenu {
                        Button(l10n.deleteAllKeepFavorites, role: .destructive) {
                            store.clearUnfavoritedHistory()
                        }
                        if store.canUndoDelete {
                            Button("\(l10n.undoDeleteLabel) (⌘Z)") {
                                store.undoLastDelete()
                            }
                        }
                    }

                    CategoryPill(
                        title: l10n.filterFavorites,
                        symbolName: "star.fill",
                        tint: Color(nsColor: .systemOrange),
                        count: store.favoriteCount,
                        isSelected: store.selectedFilter == .favorites,
                        onDropItemID: { droppedID in
                            store.markFavorite(itemID: droppedID)
                        }
                    ) {
                        store.selectedFilter = .favorites
                    }
                    .id("filter-fav")

                    ForEach(store.categories) { category in
                        CategoryPill(
                            title: category.localizedName(using: l10n),
                            symbolName: category.symbolName,
                            tint: category.color.swiftUIColor,
                            count: store.itemCount(for: category.id),
                            isSelected: store.selectedFilter == .category(category.id),
                            onDropItemID: { droppedID in
                                store.assignCategory(itemID: droppedID, categoryID: category.id)
                            }
                        ) {
                            store.selectedFilter = .category(category.id)
                        }
                        .id("filter-\(category.id.uuidString)")
                        .contextMenu {
                            Button(l10n.editCategory) {
                                store.activeModal = .editCategory(category)
                            }
                            Button(l10n.deleteCategoryKeepFavorites, role: .destructive) {
                                store.clearNonFavorited(inCategory: category.id)
                            }
                            Divider()
                            Button(l10n.deleteCategory, role: .destructive) {
                                store.deleteCategory(id: category.id)
                            }
                        }
                    }

                    // Quick + New Category Button
                    Button {
                        store.activeModal = .newCategory
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(Color.primary.opacity(0.05))
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                        )
                    }
                    .buttonStyle(.plain)
                    .help(l10n.addCategory)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
            }
            .onChange(of: store.selectedFilter) { _, newFilter in
                withAnimation(.easeOut(duration: 0.16)) {
                    switch newFilter {
                    case .all: proxy.scrollTo("filter-all", anchor: .center)
                    case .favorites: proxy.scrollTo("filter-fav", anchor: .center)
                    case .category(let id): proxy.scrollTo("filter-\(id.uuidString)", anchor: .center)
                    }
                }
            }
        }
    }

    // MARK: - Virtualized 120Hz Clip List

    @ViewBuilder
    private func clipListPane(l10n: L10n) -> some View {
        if store.filteredItems.isEmpty {
            emptyStateView(l10n: l10n)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 5) {
                        ForEach(Array(store.filteredItems.enumerated()), id: \.element.id) { index, item in
                            let isRowSelected = store.selectedItem?.id == item.id
                            let isRowHovered = hoveredItemID == item.id
                            VStack(spacing: 4) {
                                ClipRowView(
                                    item: item,
                                    index: index,
                                    queuePosition: store.queuePosition(for: item.id),
                                    isSelected: isRowSelected,
                                    isHovered: isRowHovered,
                                    isQuickTagOpen: store.quickTagItemID == item.id,
                                    primaryCategory: item.primaryCategoryID.flatMap { store.categoriesByID[$0] },
                                    showBucketBadge: store.selectedFilter == .all,
                                    storage: store.storage,
                                    l10n: l10n,
                                    onClick: { clickCount in
                                        store.handleRowClick(item: item, eventClickCount: clickCount)
                                    },
                                    onToggleFavorite: {
                                        store.toggleFavorite(itemID: item.id)
                                    },
                                    onToggleQuickTag: {
                                        store.selectedItemID = item.id
                                        store.quickTagItemID = (store.quickTagItemID == item.id) ? nil : item.id
                                    },
                                    onDelete: {
                                        store.deleteItem(id: item.id)
                                    }
                                )
                                .onHover { hovering in
                                    if hovering {
                                        hoveredItemID = item.id
                                        // Hover-follow selection without jumping scroll position
                                        if store.selectedItemID != item.id {
                                            store.selectedItemID = item.id
                                        }
                                    } else if hoveredItemID == item.id {
                                        hoveredItemID = nil
                                    }
                                }
                                .contextMenu {
                                    clipContextMenu(for: item, l10n: l10n)
                                }

                                if store.quickTagItemID == item.id {
                                    InlineQuickTagBar(
                                        item: item,
                                        categories: store.categories,
                                        l10n: l10n,
                                        onToggleFavorite: {
                                            store.toggleFavorite(itemID: item.id)
                                        },
                                        onToggleCategory: { categoryID in
                                            store.toggleCategory(itemID: item.id, categoryID: categoryID)
                                        },
                                        onAddCategory: {
                                            store.activeModal = .newCategory
                                        },
                                        onClose: {
                                            store.quickTagItemID = nil
                                        }
                                    )
                                    .transition(.opacity.combined(with: .move(edge: .top)))
                                }
                            }
                            .zIndex((isRowSelected || isRowHovered) ? 10 : 0)
                            .id(item.id)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                }
                .onChange(of: store.keyboardScrollToken) { _, _ in
                    hoveredItemID = nil
                    guard let newID = store.selectedItemID else { return }
                    withAnimation(.easeOut(duration: 0.1)) {
                        proxy.scrollTo(newID)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func clipContextMenu(for item: ClipItem, l10n: L10n) -> some View {
        Button(l10n.paste) {
            store.activateItem(item, forcePlainText: false, copyOnly: false)
        }
        Button(l10n.pastePlainText) {
            store.activateItem(item, forcePlainText: true, copyOnly: false)
        }
        if item.kind != .image && item.kind != .file, let raw = item.text, !raw.isEmpty {
            Button("\(l10n.typeDirectly) (⇧↩)") {
                store.typeItemDirectly(item)
            }
        }
        Button(l10n.copyOnly) {
            store.activateItem(item, forcePlainText: false, copyOnly: true)
        }
        Button(store.queuePosition(for: item.id) == nil ? "\(l10n.addToQueue) (⌘J)" : l10n.removeFromQueue) {
            store.toggleQueueMembership(itemID: item.id)
        }
        if item.kind == .image {
            Button("\(l10n.copyOCRText) (⌘R)") {
                store.copyOCRText(for: item, autoPaste: false)
            }
        }
        if let rawText = item.text, !rawText.isEmpty, item.kind != .image && item.kind != .file {
            Menu(l10n.transformMenuTitle) {
                let isJSON = TextTransformEngine.looksLikeJSON(rawText)
                ForEach(TextTransformAction.allCases) { action in
                    if (action != .prettyJSON && action != .minifyJSON) || isJSON {
                        Button(l10n.transformLabel(action)) {
                            store.pasteTransformed(item: item, action: action)
                        }
                    }
                }
            }
        }
        Divider()
        Button(item.isInFavoritesBucket ? l10n.unfavorite : l10n.favorite) {
            store.toggleFavorite(itemID: item.id)
        }
        Button("\(l10n.quickTagLabel)… (⌘G)") {
            store.selectedItemID = item.id
            store.quickTagItemID = item.id
        }
        // Exclusive single-bucket move directly in the menu (zero flicker)
        Section(l10n.quickTagLabel) {
            ForEach(store.categories) { category in
                let assigned = item.primaryCategoryID == category.id
                Button {
                    store.toggleCategory(itemID: item.id, categoryID: category.id)
                } label: {
                    Text(assigned ? "✓ \(category.localizedName(using: l10n))" : "    \(category.localizedName(using: l10n))")
                }
            }
            if item.primaryCategoryID != nil {
                Button(l10n.removeFromCategoryLabel) {
                    store.moveItemToUncategorized(itemID: item.id)
                }
            }
            Button("+ \(l10n.addCategory)") {
                store.activeModal = .newCategory
            }
        }
        if item.kind != .image && item.kind != .file {
            Button(l10n.editItem) {
                store.activeModal = .editItem(item)
            }
        }
        if item.kind == .link {
            Button(l10n.openURL) {
                store.selectedItemID = item.id
                store.openSelectedTarget()
            }
        } else if item.kind == .file {
            Button(l10n.revealInFinder) {
                store.selectedItemID = item.id
                store.openSelectedTarget()
            }
        }
        Divider()
        Button(l10n.delete, role: .destructive) {
            store.deleteItem(id: item.id)
        }
        if case .category(let catID) = store.selectedFilter {
            Button(l10n.deleteCategoryKeepFavorites, role: .destructive) {
                store.clearNonFavorited(inCategory: catID)
            }
        }
        Button(l10n.deleteAllKeepFavorites, role: .destructive) {
            store.clearUnfavoritedHistory()
        }
        if store.canUndoDelete {
            Button("\(l10n.undoDeleteLabel) (⌘Z)") {
                store.undoLastDelete()
            }
        }
    }

    @ViewBuilder
    private func emptyStateView(l10n: L10n) -> some View {
        let info: (String, String, String) = {
            if !store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return ("magnifyingglass", l10n.emptySearchTitle, l10n.emptySearchSubtitle)
            }
            switch store.selectedFilter {
            case .all:
                return ("doc.on.clipboard", l10n.emptyHistoryTitle, l10n.emptyHistorySubtitle)
            case .favorites:
                return ("star", l10n.emptyFavoritesTitle, l10n.emptyFavoritesSubtitle)
            case .category:
                return ("tag", l10n.emptyCategoryTitle, l10n.emptyCategorySubtitle)
            }
        }()

        VStack(spacing: 10) {
            Image(systemName: info.0)
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.tertiary)
            Text(info.1)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)
            Text(info.2)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 250)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Shortcut Hint Footer

    @ViewBuilder
    private func shortcutFooterBar(l10n: L10n) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                KeyCapBadge("↩")
                Text(l10n.hintPaste)
            }
            HStack(spacing: 4) {
                KeyCapBadge("⌥↩")
                Text(l10n.hintPlainText)
            }
            HStack(spacing: 4) {
                KeyCapBadge("⌘F")
                Text(l10n.hintFavorite)
            }
            HStack(spacing: 4) {
                KeyCapBadge("⌘G")
                Text(l10n.categories)
            }
            HStack(spacing: 4) {
                KeyCapBadge("Tab")
                Text(l10n.hintCategory)
            }
            if store.settings.showPreviewPane {
                HStack(spacing: 4) {
                    KeyCapBadge("⌘J")
                    Text(l10n.hintQueue)
                }
                HStack(spacing: 4) {
                    KeyCapBadge("⌘1–9")
                    Text(l10n.hintQuickPaste)
                }
            }

            Spacer()

            if store.settings.autoPasteEnabled && !store.hasAccessibilityPermission {
                Button {
                    store.requestAccessibilityAccess()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "hand.raised.fill")
                            .font(.system(size: 9.5))
                        Text(l10n.enableAutoPastePill)
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(Color(nsColor: .systemOrange))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color(nsColor: .systemOrange).opacity(0.14)))
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 4) {
                    KeyCapBadge("Esc")
                    Text(l10n.hintClose)
                }
            }
        }
        .font(.system(size: 11))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
    }
}

// MARK: - Category Pill

private struct CategoryPill: View {
    let title: String
    let symbolName: String
    let tint: Color
    let count: Int
    let isSelected: Bool
    var onDropItemID: ((UUID) -> Void)? = nil
    let action: () -> Void

    @State private var isDropTargeted = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: symbolName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle((isSelected || isDropTargeted) ? Color.white : tint)

                Text(title)
                    .font(.system(size: 11.5, weight: (isSelected || isDropTargeted) ? .semibold : .medium))
                    .foregroundStyle((isSelected || isDropTargeted) ? Color.white : Color.primary)
                    .lineLimit(1)

                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 10, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle((isSelected || isDropTargeted) ? Color.white.opacity(0.82) : Color.secondary)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                Capsule(style: .continuous)
                    .fill(isDropTargeted ? tint.opacity(0.92) : (isSelected ? tint : Color.primary.opacity(0.055)))
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(
                        isDropTargeted
                            ? Color.white.opacity(0.85)
                            : (isSelected ? Color.white.opacity(0.22) : Color.primary.opacity(0.07)),
                        lineWidth: isDropTargeted ? 1.5 : 0.5
                    )
            )
            .scaleEffect(isDropTargeted ? 1.06 : 1.0)
            .animation(.easeOut(duration: 0.12), value: isDropTargeted)
        }
        .buttonStyle(.plain)
        .dropDestination(for: String.self) { items, _ in
            guard let onDropItemID, let raw = items.first, let uuid = UUID(uuidString: raw) else {
                return false
            }
            onDropItemID(uuid)
            return true
        } isTargeted: { targeted in
            if onDropItemID != nil {
                isDropTargeted = targeted
            }
        }
    }
}

// MARK: - Inline Zero-Flicker Quick-Tag Bar

private struct InlineQuickTagBar: View {
    let item: ClipItem
    let categories: [ClipCategory]
    let l10n: L10n
    let onToggleFavorite: () -> Void
    let onToggleCategory: (UUID) -> Void
    let onAddCategory: () -> Void
    let onClose: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.right.circle.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)

                Button(action: onToggleFavorite) {
                    let favActive = item.isInFavoritesBucket
                    HStack(spacing: 4) {
                        Image(systemName: favActive ? "checkmark" : "star.fill")
                            .font(.system(size: 9.5, weight: .bold))
                        Text(l10n.filterFavorites)
                            .font(.system(size: 11, weight: favActive ? .semibold : .medium))
                    }
                    .foregroundStyle(favActive ? Color.white : Color.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        Capsule(style: .continuous)
                            .fill(favActive ? Color(nsColor: .systemOrange) : Color.primary.opacity(0.08))
                    )
                }
                .buttonStyle(.plain)

                ForEach(Array(categories.enumerated()), id: \.element.id) { idx, category in
                    let active = item.primaryCategoryID == category.id
                    Button {
                        onToggleCategory(category.id)
                    } label: {
                        HStack(spacing: 4) {
                            if idx < 9 {
                                Text("\(idx + 1)")
                                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(active ? Color.white.opacity(0.85) : Color.secondary)
                            }
                            Image(systemName: active ? "checkmark" : category.symbolName)
                                .font(.system(size: 9.5, weight: .bold))
                            Text(category.localizedName(using: l10n))
                                .font(.system(size: 11, weight: active ? .semibold : .medium))
                        }
                        .foregroundStyle(active ? Color.white : Color.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule(style: .continuous)
                                .fill(active ? category.color.swiftUIColor : Color.primary.opacity(0.08))
                        )
                    }
                    .buttonStyle(.plain)
                }

                Button(action: onAddCategory) {
                    Image(systemName: "plus")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.primary.opacity(0.07)))
                }
                .buttonStyle(.plain)
                .help(l10n.addCategory)

                Button(action: onClose) {
                    Text(l10n.done)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.6)
        )
        .padding(.horizontal, 4)
    }
}

// MARK: - Clip Row

private struct ClipRowView: View {
    let item: ClipItem
    let index: Int
    let queuePosition: Int?
    let isSelected: Bool
    let isHovered: Bool
    let isQuickTagOpen: Bool
    let primaryCategory: ClipCategory?
    let showBucketBadge: Bool
    let storage: ClipStorage
    let l10n: L10n
    let onClick: (Int) -> Void
    let onToggleFavorite: () -> Void
    let onToggleQuickTag: () -> Void
    let onDelete: () -> Void

    @State private var thumbnail: NSImage?

    private var isActive: Bool {
        isSelected || isHovered
    }

    private var expandedDisplayText: String {
        if let title = item.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
            if isActive, let body = item.text?.trimmingCharacters(in: .whitespacesAndNewlines), !body.isEmpty {
                return "\(title) — \(ContentClassifier.condensedPreview(body, maxLength: 220))"
            }
            return title
        }
        if isActive, let text = item.text, item.kind == .text || item.kind == .richText || item.kind == .link {
            return ContentClassifier.condensedPreview(text, maxLength: 260)
        }
        return item.displayTitle
    }

    var body: some View {
        HStack(alignment: isActive ? .center : .center, spacing: isActive ? 11 : 10) {
            leadingVisual
                .draggable(item.id.uuidString)

            VStack(alignment: .leading, spacing: isActive ? 3.5 : 2) {
                Text(expandedDisplayText)
                    .font(.system(size: isActive ? 14.5 : 12.5, weight: (isActive || item.title != nil) ? .semibold : .regular))
                    .foregroundStyle(isActive ? Color.white : Color.primary)
                    .lineLimit(isActive ? 3 : 1)
                    .truncationMode(.tail)
                    .fixedSize(horizontal: false, vertical: isActive)

                HStack(spacing: 5) {
                    if let sub = item.secondarySnippet, !sub.isEmpty {
                        Text(sub)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    } else if let app = item.sourceAppName {
                        Text(app)
                            .lineLimit(1)
                    } else {
                        Text(l10n.kindLabel(item.kind))
                    }

                    Text("·")
                    Text(l10n.relativeTime(from: item.lastUsedAt))

                    if showBucketBadge {
                        if let cat = primaryCategory {
                            HStack(spacing: 3) {
                                Image(systemName: cat.symbolName)
                                    .font(.system(size: 8.5, weight: .bold))
                                Text(cat.localizedName(using: l10n))
                                    .font(.system(size: 9.5, weight: .semibold))
                            }
                            .foregroundStyle(isActive ? Color.white : cat.color.swiftUIColor)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule().fill(isActive ? Color.white.opacity(0.20) : cat.color.swiftUIColor.opacity(0.13))
                            )
                        } else if item.isInFavoritesBucket {
                            HStack(spacing: 2.5) {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 8.5, weight: .bold))
                                Text(l10n.filterFavorites)
                                    .font(.system(size: 9.5, weight: .semibold))
                            }
                            .foregroundStyle(isActive ? Color.white : Color(nsColor: .systemOrange))
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule().fill(isActive ? Color.white.opacity(0.20) : Color(nsColor: .systemOrange).opacity(0.14))
                            )
                        }
                    }
                }
                .font(.system(size: isActive ? 11 : 10.5))
                .foregroundStyle(isActive ? Color.white.opacity(0.84) : Color.secondary)
            }

            Spacer(minLength: 4)

            if isHovered || isQuickTagOpen {
                HStack(spacing: 4) {
                    Button(action: onToggleQuickTag) {
                        Image(systemName: (isQuickTagOpen || primaryCategory != nil) ? "tag.fill" : "tag")
                            .font(.system(size: 11.5))
                            .foregroundStyle(
                                isQuickTagOpen
                                    ? (isActive ? Color.white : Color.accentColor)
                                    : (isActive ? Color.white.opacity(0.92) : Color.secondary)
                            )
                            .frame(width: 24, height: 24)
                            .background(
                                Circle()
                                    .fill(isQuickTagOpen ? Color.white.opacity(isActive ? 0.24 : 0.12) : Color.white.opacity(isActive ? 0.12 : 0))
                            )
                    }
                    .buttonStyle(.plain)
                    .help("\(l10n.quickTagLabel) (⌘G)")

                    Button(action: onToggleFavorite) {
                        Image(systemName: item.isInFavoritesBucket ? "star.fill" : "star")
                            .font(.system(size: 12))
                            .foregroundStyle(
                                item.isInFavoritesBucket
                                    ? (isActive ? Color.white : Color(nsColor: .systemOrange))
                                    : (isActive ? Color.white.opacity(0.88) : Color.secondary)
                            )
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)

                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.system(size: 11.5))
                            .foregroundStyle(isActive ? Color.white.opacity(0.88) : Color.secondary)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                HStack(spacing: 5) {
                    if let qPos = queuePosition {
                        Text("#\(qPos)")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(Color(nsColor: .systemIndigo)))
                    }
                    if item.isInFavoritesBucket && !showBucketBadge {
                        Image(systemName: "star.fill")
                            .font(.system(size: 10.5))
                            .foregroundStyle(isActive ? Color.white : Color(nsColor: .systemOrange))
                    }
                    if index < 9 {
                        KeyCapBadge("⌘\(index + 1)", highlighted: isActive)
                    }
                }
            }
        }
        .padding(.horizontal, isActive ? 12 : 10)
        .padding(.vertical, isActive ? 10 : 7)
        .background(
            RoundedRectangle(cornerRadius: isActive ? 11 : 9, style: .continuous)
                .fill(isActive ? Color.accentColor : Color.clear)
                .shadow(color: isActive ? Color.accentColor.opacity(0.32) : .clear, radius: isActive ? 9 : 0, y: isActive ? 3 : 0)
        )
        .overlay(
            RoundedRectangle(cornerRadius: isActive ? 11 : 9, style: .continuous)
                .strokeBorder(isActive ? Color.white.opacity(0.28) : Color.clear, lineWidth: 0.8)
        )
        .scaleEffect(isActive ? 1.024 : 1.0, anchor: .center)
        .animation(.spring(response: 0.16, dampingFraction: 0.84), value: isActive)
        .contentShape(Rectangle())
        .onTapGesture {
            let clickCount = NSApp.currentEvent?.clickCount ?? 1
            onClick(clickCount)
        }
        .onAppear {
            loadThumbnailIfNeeded()
        }
    }

    @ViewBuilder
    private var leadingVisual: some View {
        switch item.kind {
        case .image:
            let side: CGFloat = isActive ? 46 : 28
            Group {
                if let img = thumbnail {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: "photo")
                        .font(.system(size: isActive ? 16 : 13))
                        .foregroundStyle(isActive ? Color.white : Color.secondary)
                }
            }
            .frame(width: side, height: side)
            .background(Color.primary.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: isActive ? 8 : 6, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: isActive ? 8 : 6, style: .continuous)
                    .strokeBorder(Color.white.opacity(isActive ? 0.35 : 0.12), lineWidth: isActive ? 1 : 0.5)
            )

        case .color:
            let parsed = item.colorHex.flatMap { ContentClassifier.parseColor($0) }
            Circle()
                .fill(
                    parsed.map { Color(red: $0.red, green: $0.green, blue: $0.blue, opacity: $0.alpha) }
                        ?? Color.accentColor
                )
                .frame(width: isActive ? 30 : 24, height: isActive ? 30 : 24)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.75), lineWidth: 1.5))
                .frame(width: isActive ? 34 : 28, height: isActive ? 34 : 28)

        case .file:
            let side: CGFloat = isActive ? 32 : 26
            if let first = item.filePaths.first {
                Image(nsImage: NSWorkspace.shared.icon(forFile: first))
                    .resizable()
                    .frame(width: side, height: side)
                    .frame(width: isActive ? 34 : 28, height: isActive ? 34 : 28)
            } else {
                iconBadge("doc.on.doc", color: .secondary)
            }

        case .link:
            iconBadge("link", color: Color(nsColor: .systemBlue))

        case .richText:
            iconBadge("doc.richtext", color: Color(nsColor: .systemIndigo))

        case .text:
            iconBadge("doc.plaintext", color: .secondary)
        }
    }

    private func iconBadge(_ symbol: String, color: Color) -> some View {
        let side: CGFloat = isActive ? 34 : 28
        return Image(systemName: symbol)
            .font(.system(size: isActive ? 15 : 12.5, weight: .medium))
            .foregroundStyle(isActive ? Color.white : color)
            .frame(width: side, height: side)
            .background(
                RoundedRectangle(cornerRadius: isActive ? 8.5 : 7, style: .continuous)
                    .fill(isActive ? Color.white.opacity(0.22) : Color.primary.opacity(0.06))
            )
    }

    private func loadThumbnailIfNeeded() {
        guard item.kind == .image, let hash = item.imageBlobHash else { return }
        if let cached = ImageThumbnailCache.shared.cachedThumbnail(hash: hash) {
            thumbnail = cached
            return
        }
        ImageThumbnailCache.shared.loadThumbnail(hash: hash, storage: storage) { img in
            thumbnail = img
        }
    }
}

// MARK: - Right Preview Inspector Pane

private struct PreviewInspectorPane: View {
    @ObservedObject var store: AppStore
    @State private var previewImage: NSImage?
    @State private var loadedImageHash: String?

    var body: some View {
        let l10n = store.l10n
        if let item = store.selectedItem {
            VStack(alignment: .leading, spacing: 0) {
                // Content Preview Body
                previewBody(for: item, l10n: l10n)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                Divider().opacity(0.4)

                // Instant One-Click Curation (Favorite + Categories + Actions)
                VStack(alignment: .leading, spacing: 8) {
                    // Category Chips (1-click toggle membership!)
                    FlowTagChips(
                        categories: store.categories,
                        assignedIDs: Set(item.categoryIDs),
                        l10n: l10n,
                        onToggle: { categoryID in
                            store.toggleCategory(itemID: item.id, categoryID: categoryID)
                        },
                        onAddNew: {
                            store.activeModal = .newCategory
                        }
                    )

                    // Metadata & Quick Actions
                    HStack(spacing: 6) {
                        Button {
                            store.toggleFavorite(itemID: item.id)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: item.isInFavoritesBucket ? "star.fill" : "star")
                                    .font(.system(size: 11, weight: .semibold))
                                Text(item.isInFavoritesBucket ? l10n.unfavorite : l10n.favorite)
                                    .font(.system(size: 11, weight: .medium))
                            }
                            .foregroundStyle(item.isInFavoritesBucket ? Color(nsColor: .systemOrange) : Color.primary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(item.isInFavoritesBucket ? Color(nsColor: .systemOrange).opacity(0.14) : Color.primary.opacity(0.06))
                            )
                        }
                        .buttonStyle(.plain)

                        if item.kind != .image && item.kind != .file {
                            if let rawText = item.text, !rawText.isEmpty {
                                Menu {
                                    let isJSON = TextTransformEngine.looksLikeJSON(rawText)
                                    ForEach(TextTransformAction.allCases) { action in
                                        if (action != .prettyJSON && action != .minifyJSON) || isJSON {
                                            Button(l10n.transformLabel(action)) {
                                                store.pasteTransformed(item: item, action: action)
                                            }
                                        }
                                    }
                                } label: {
                                    Image(systemName: "wand.and.stars")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 24, height: 24)
                                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
                                }
                                .menuStyle(.borderlessButton)
                                .fixedSize()
                                .help(l10n.transformMenuTitle)
                            }

                            Button {
                                store.activeModal = .editItem(item)
                            } label: {
                                Image(systemName: "pencil")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 24, height: 24)
                                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                            .help(l10n.editItem)
                        }

                        if item.kind == .image {
                            Button {
                                store.copyOCRText(for: item, autoPaste: false)
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "text.viewfinder")
                                        .font(.system(size: 10.5, weight: .medium))
                                    Text("OCR")
                                        .font(.system(size: 10.5, weight: .semibold))
                                }
                                .foregroundStyle(item.ocrText != nil ? Color.accentColor : Color.secondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                            .help("\(l10n.copyOCRText) (⌘R)")
                        }

                        Button {
                            store.toggleQueueMembership(itemID: item.id)
                        } label: {
                            Image(systemName: store.queuePosition(for: item.id) != nil ? "list.number.rtl" : "text.badge.plus")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(store.queuePosition(for: item.id) != nil ? Color(nsColor: .systemIndigo) : Color.secondary)
                                .frame(width: 24, height: 24)
                                .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
                        }
                        .buttonStyle(.plain)
                        .help("\(l10n.addToQueue) (⌘J)")

                        if item.kind == .link || item.kind == .file {
                            Button {
                                store.openSelectedTarget()
                            } label: {
                                Image(systemName: item.kind == .link ? "safari" : "folder")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 24, height: 24)
                                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                            .help(item.kind == .link ? l10n.openURL : l10n.revealInFinder)
                        }

                        Spacer()

                        Button {
                            store.activateItem(item, forcePlainText: false, copyOnly: false)
                        } label: {
                            Text(l10n.paste)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 4.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                        .fill(Color.accentColor)
                                )
                        }
                        .buttonStyle(.plain)
                    }

                    // Footer metadata stats
                    HStack {
                        Text(item.sourceAppName ?? l10n.unknownSource)
                            .lineLimit(1)
                        Spacer()
                        metadataRightLabel(for: item, l10n: l10n)
                    }
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                }
                .padding(11)
            }
            .onChange(of: item.id) { _, _ in
                loadPreviewIfNeeded(for: item)
            }
            .onAppear {
                loadPreviewIfNeeded(for: item)
            }
        } else {
            VStack(spacing: 8) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(.quaternary)
                Text(l10n.previewTitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func previewBody(for item: ClipItem, l10n: L10n) -> some View {
        switch item.kind {
        case .image:
            VStack(spacing: 8) {
                if let img = previewImage, loadedImageHash == item.imageBlobHash {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
                } else {
                    ProgressView()
                        .controlSize(.small)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                if let ocr = item.ocrText?.trimmingCharacters(in: .whitespacesAndNewlines), !ocr.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Image(systemName: "text.viewfinder")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(l10n.ocrTextHeader)
                                .font(.system(size: 10, weight: .semibold))
                            Spacer()
                            Button(l10n.copyOnly) {
                                store.copyOCRText(for: item, autoPaste: false)
                            }
                            .font(.system(size: 10, weight: .medium))
                            .buttonStyle(.plain)
                            .foregroundStyle(Color.accentColor)
                        }
                        .foregroundStyle(.secondary)

                        ScrollView {
                            Text(ocr)
                                .font(.system(size: 11))
                                .foregroundStyle(.primary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 68)
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                } else if store.ocrInFlightIDs.contains(item.id) {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text(l10n.ocrRecognizing)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(12)
            .onAppear {
                store.scheduleOCRIfNeeded(for: item)
            }

        case .color:
            let parsed = item.colorHex.flatMap { ContentClassifier.parseColor($0) }
            VStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        parsed.map { Color(red: $0.red, green: $0.green, blue: $0.blue, opacity: $0.alpha) }
                            ?? Color.accentColor
                    )
                    .frame(height: 112)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                    )

                VStack(alignment: .leading, spacing: 5) {
                    Text(item.colorHex ?? item.text ?? "")
                        .font(.system(size: 15, weight: .semibold, design: .monospaced))
                    if let p = parsed {
                        Text("RGB(\(Int((p.red * 255).rounded())), \(Int((p.green * 255).rounded())), \(Int((p.blue * 255).rounded())))")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Spacer()
            }
            .padding(14)

        case .file:
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(item.filePaths, id: \.self) { path in
                        HStack(spacing: 8) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                                .resizable()
                                .frame(width: 24, height: 24)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(URL(fileURLWithPath: path).lastPathComponent)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .lineLimit(1)
                                Text(path)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                    .truncationMode(.middle)
                            }
                        }
                        .padding(7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.045)))
                    }
                }
                .padding(12)
            }

        case .link, .text, .richText:
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if let title = item.title, !title.isEmpty {
                        Text(title)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.primary)
                    }

                    let bodyText = item.text ?? ""
                    if store.settings.expandSnippetTemplates && SnippetTemplateEngine.containsTemplateTokens(bodyText) {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 10, weight: .semibold))
                            Text(l10n.templateBadge)
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(Color(nsColor: .systemIndigo))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(Color(nsColor: .systemIndigo).opacity(0.12)))
                    }
                    let looksLikeCode = bodyText.contains("{") || bodyText.contains("func ") || bodyText.contains("import ") || bodyText.contains("SELECT ") || bodyText.hasPrefix("http")
                    Text(bodyText)
                        .font(looksLikeCode ? .system(size: 12, design: .monospaced) : .system(size: 12.5))
                        .foregroundStyle(item.kind == .link ? Color(nsColor: .systemBlue) : Color.primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(13)
            }
        }
    }

    @ViewBuilder
    private func metadataRightLabel(for item: ClipItem, l10n: L10n) -> some View {
        switch item.kind {
        case .image:
            let dims = (item.imageWidth != nil && item.imageHeight != nil)
                ? "\(item.imageWidth!)×\(item.imageHeight!) · "
                : ""
            Text("\(dims)\(ByteCountFormatter.string(fromByteCount: Int64(item.byteSize), countStyle: .file))")
        case .file:
            Text("\(item.filePaths.count) \(l10n.kindLabel(.file))")
        default:
            let stats = ContentClassifier.textStatistics(item.text ?? "")
            Text("\(stats.characters) \(l10n.charactersUnit) · \(stats.lines) \(l10n.linesUnit)")
        }
    }

    private func loadPreviewIfNeeded(for item: ClipItem) {
        guard item.kind == .image, let hash = item.imageBlobHash else {
            previewImage = nil
            loadedImageHash = nil
            return
        }
        if loadedImageHash == hash, previewImage != nil { return }
        if let cached = ImageThumbnailCache.shared.cachedPreview(hash: hash) {
            previewImage = cached
            loadedImageHash = hash
            return
        }
        loadedImageHash = hash
        previewImage = nil
        ImageThumbnailCache.shared.loadPreview(hash: hash, storage: store.storage) { img in
            if loadedImageHash == hash {
                previewImage = img
            }
        }
    }
}

// MARK: - Wrapping Category Chips in Preview Inspector

private struct FlowTagChips: View {
    let categories: [ClipCategory]
    let assignedIDs: Set<UUID>
    let l10n: L10n
    let onToggle: (UUID) -> Void
    let onAddNew: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ForEach(categories) { category in
                    let active = assignedIDs.contains(category.id)
                    Button {
                        onToggle(category.id)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: active ? "checkmark" : category.symbolName)
                                .font(.system(size: 9.5, weight: .bold))
                            Text(category.localizedName(using: l10n))
                                .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                        }
                        .foregroundStyle(active ? Color.white : Color.secondary)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(active ? category.color.swiftUIColor : Color.primary.opacity(0.055))
                        )
                    }
                    .buttonStyle(.plain)
                }

                Button(action: onAddNew) {
                    Image(systemName: "plus")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.primary.opacity(0.05)))
                }
                .buttonStyle(.plain)
                .help(l10n.addCategory)
            }
        }
    }
}
