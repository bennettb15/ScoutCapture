import SwiftUI
import UIKit
import QuartzCore

// MARK: - Fullscreen Library (grid + contextual top bar)

// MARK: - Fullscreen viewer with swipe + filmstrip

struct ReportPhotoViewer: View {

    let title: String
    let assets: [ReportAsset]
    let startIndex: Int
    let detailIdOverride: String?
    let metadataPropertyID: UUID?
    let metadataSessionID: UUID?
    @ObservedObject var cache: AssetImageCache
    let viewerToken: Int
    let onLifecycleChange: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState
    private var lifecycleStore: any ShotLifecycleStoring { appState.makeShotLifecycleStore() }
    private var shotMetadataMutationSyncer: any ShotMetadataMutationSyncing { appState }

    // Physical device orientation (UI is portrait locked, we rotate the content ourselves)
    @State private var lastValidOrientation: UIDeviceOrientation = .portrait

    private var isLandscape: Bool {
        lastValidOrientation == .landscapeLeft || lastValidOrientation == .landscapeRight
    }

    private var rotationDegrees: Double {
        switch lastValidOrientation {
        case .landscapeLeft:
            return 90
        case .landscapeRight:
            return -90
        default:
            return 0
        }
    }

    private func refreshOrientation() {
        let o = UIDevice.current.orientation

        // IMPORTANT:
        // In a portrait-locked app, iOS can report `.portrait` while the phone is physically upside down.
        // If we accept upside-down as portrait, the viewer will snap back to portrait while you are inverted.
        // Photos-like behavior: stay in the last landscape until you return to a true upright portrait.
        if o == .portraitUpsideDown {
            return
        }

        let newValue: UIDeviceOrientation? = {
            switch o {
            case .portrait:
                return .portrait
            case .landscapeLeft, .landscapeRight:
                return o
            default:
                return nil
            }
        }()

        guard let newValue else { return }
        guard newValue != lastValidOrientation else { return }

        // Only force a rebuild when switching between portrait and landscape.
        // Rotating between landscapeLeft and landscapeRight should not reset zoom.
        let wasLandscape = (lastValidOrientation == .landscapeLeft || lastValidOrientation == .landscapeRight)
        let willBeLandscape = (newValue == .landscapeLeft || newValue == .landscapeRight)

        lastValidOrientation = newValue

        if wasLandscape != willBeLandscape {
            orientationResetToken &+= 1
        }
    }

    @State private var index: Int
    @State private var barVisible: Bool = true
    @State private var barsManuallyHidden: Bool = false


    private func setBarsVisible(_ visible: Bool, animated: Bool) {
        if animated {
            withAnimation(.easeOut(duration: 0.18)) {
                barVisible = visible
            }
        } else {
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) {
                barVisible = visible
            }
        }
    }

    // True while the user is actively swiping the main photo (TabView paging).
    // Used to prevent the filmstrip scrub logic from fighting the page swipe.
    @State private var isPagingDrag: Bool = false

    // Forces the zoom container to re-fit on device rotation
    @State private var orientationResetToken: Int = 0
    @State private var shotMetadataByKey: [String: ShotMetadata] = [:]
    @State private var shotMetadataByShotID: [UUID: ShotMetadata] = [:]
    @State private var previousMetadataReady: Bool = false
    @State private var retireSheetShot: ShotMetadata? = nil
    @State private var restoreConfirmShot: ShotMetadata? = nil
    @State private var lifecycleErrorMessage: String? = nil
    @State private var showLifecycleError: Bool = false

    // Per-page zoom reset tokens.
    // When you swipe away from a page, we increment that page's token so returning to it is back at fit.
    @State private var pageResetTokens: [Int: Int] = [:]

    init(
        title: String,
        assets: [ReportAsset],
        startIndex: Int,
        detailIdOverride: String? = nil,
        metadataPropertyID: UUID? = nil,
        metadataSessionID: UUID? = nil,
        cache: AssetImageCache,
        viewerToken: Int,
        onLifecycleChange: (() -> Void)? = nil
    ) {
        self.title = title
        self.assets = assets
        self.startIndex = startIndex
        self.detailIdOverride = detailIdOverride
        self.metadataPropertyID = metadataPropertyID
        self.metadataSessionID = metadataSessionID
        self.cache = cache
        self.viewerToken = viewerToken
        self.onLifecycleChange = onLifecycleChange
        _index = State(initialValue: min(max(0, startIndex), max(0, assets.count - 1)))
    }
       
   
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            // When we rotate content inside a portrait locked app, swap the content frame.
            let contentW = isLandscape ? h : w
            let contentH = isLandscape ? w : h

            ZStack {
                Color.black.ignoresSafeArea()

                ZStack {
                    ZStack {
                        TabView(selection: $index) {
                            ForEach(Array(assets.enumerated()), id: \.element.localIdentifier) { idx, asset in
                                FullImage(
                                    asset: asset,
                                    assetId: asset.localIdentifier,
                                    cache: cache,
                                    resetToken: (orientationResetToken * 10_000) + (pageResetTokens[idx, default: 0]),
                                    onHideBars: {
                                        // Only auto-hide if user did NOT manually hide bars.
                                        if barVisible && !barsManuallyHidden {
                                            setBarsVisible(false, animated: false)
                                        }
                                    },
                                    onShowBars: {
                                        // Only auto-show if bars were hidden by zoom behavior, not manual tap.
                                        if !barVisible && !barsManuallyHidden {
                                            setBarsVisible(true, animated: false)
                                        }
                                    }
                                )
                                    .tag(idx)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        withAnimation(.easeOut(duration: 0.18)) {
                                            barVisible.toggle()
                                        }

                                        // Manual override flag
                                        if barVisible {
                                            barsManuallyHidden = false
                                        } else {
                                            barsManuallyHidden = true
                                        }
                                    }
                            }
                        }
                        .id("\(viewerToken)-\(orientationResetToken)")
                        .tabViewStyle(.page(indexDisplayMode: .never))
                        .ignoresSafeArea()
                        .animation(nil, value: barVisible)
                        
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 8)
                                .onChanged { _ in
                                    // While swiping pages, suspend filmstrip-driven selection updates.
                                    if !isPagingDrag { isPagingDrag = true }
                                }
                                .onEnded { _ in
                                    // Let the page settle before re-enabling filmstrip scrub updates.
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                                        isPagingDrag = false
                                    }
                                }
                        )

                        .overlay(alignment: .bottom) {
                            if barVisible, assets.count > 1 {
                                filmStrip()
                                    .padding(.bottom, 18)
                                    .transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                        }
                    }

                    // Header overlay should NOT be a full-screen hit-testing layer.
                    // Keep it pinned to the top with its intrinsic height so swipes on the photo still page.
                    .overlay(alignment: .top) {
                        if barVisible {
                            headerOverlay()
                        }
                    }
                }
                .frame(width: contentW, height: contentH, alignment: .center)
                .rotationEffect(.degrees(rotationDegrees))
                .position(x: w * 0.5, y: h * 0.5)
            }
            .statusBarHidden(isLandscape)
            .onAppear {
                UIDevice.current.beginGeneratingDeviceOrientationNotifications()
                refreshOrientation()

                let v = min(max(0, startIndex), max(0, assets.count - 1))
                index = v
                loadShotMetadataCache()
            }
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
                refreshOrientation()
            }
            
            .onDisappear {
                UIDevice.current.endGeneratingDeviceOrientationNotifications()
            }
        }
        .onChange(of: index) { oldValue, newValue in
            // When leaving a page, reset its zoom so returning to it is back at fit.
            if oldValue != newValue {
                pageResetTokens[oldValue, default: 0] &+= 1
            }
        }
        .onChange(of: startIndex) { _, newValue in
            let v = min(max(0, newValue), max(0, assets.count - 1))
            index = v
        }
        .onChange(of: viewerToken) { _, _ in
            loadShotMetadataCache()
        }
        .sheet(item: $retireSheetShot) { shot in
            RetireShotSheet(
                shot: shot,
                requiresEvidenceAcknowledgement: retiringOnlyActiveLinkedEvidence(shot),
                onCancel: {
                    retireSheetShot = nil
                },
                onConfirm: { reason in
                    retireSheetShot = nil
                    retireShot(shot, reason: reason)
                }
            )
        }
        .confirmationDialog(
            "Restore Shot?",
            isPresented: Binding(
                get: { restoreConfirmShot != nil },
                set: { if !$0 { restoreConfirmShot = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Restore Shot") {
                if let shot = restoreConfirmShot {
                    restoreConfirmShot = nil
                    restoreShot(shot)
                }
            }
            Button("Cancel", role: .cancel) {
                restoreConfirmShot = nil
            }
        } message: {
            Text("This returns the shot to active lifecycle state. It does not move or recreate media files.")
        }
        .alert("Shot Lifecycle Failed", isPresented: $showLifecycleError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(lifecycleErrorMessage ?? "Unable to update shot lifecycle.")
        }
    }

    private func filmStrip() -> some View {
        FilmStrip(
            assets: assets,
            selectedIndex: $index,
            isPagingDrag: $isPagingDrag,
            cache: cache
        )
        .padding(.horizontal, 14)
    }

    private struct HeaderMeta {
        let propertyName: String
        let shotLabel: String
        let flaggedNote: String
        let photoCount: String
        let isRetired: Bool
        let retiredReason: String?
    }

    private var isPreviousMetadataMode: Bool {
        guard let metadataSessionID else { return false }
        guard let currentSessionID = appState.currentSession?.id else { return false }
        return metadataSessionID != currentSessionID
    }

    private func headerMeta(for asset: ReportAsset, index: Int) -> HeaderMeta {
        let propertyName = (appState.selectedProperty?.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? (appState.selectedProperty?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
            : title

        if isPreviousMetadataMode && !previousMetadataReady {
            let photoCount = "Photo \(index + 1) of \(max(assets.count, 1))"
            return HeaderMeta(
                propertyName: propertyName,
                shotLabel: "Loading...",
                flaggedNote: "",
                photoCount: photoCount,
                isRetired: false,
                retiredReason: nil
            )
        }

        let metadata = metadataForAsset(asset)
        let shotLabel: String = {
            if isPreviousMetadataMode, let metadata {
                let building = metadata.building.trimmingCharacters(in: .whitespacesAndNewlines)
                let elevation = CanonicalElevation.normalize(metadata.elevation)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? metadata.elevation
                let detailType = metadata.detailType.trimmingCharacters(in: .whitespacesAndNewlines)
                let angle = max(1, metadata.angleIndex)
                var parts: [String] = []
                if !building.isEmpty { parts.append(building) }
                if !elevation.isEmpty { parts.append(elevation) }
                if !detailType.isEmpty { parts.append(detailType) }
                parts.append("Angle \(angle)")
                return parts.joined(separator: " | ")
            }
            var parts: [String] = []
            let building = metadata?.building.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let elevation = CanonicalElevation.normalize(metadata?.elevation)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let detailType = metadata?.detailType.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !building.isEmpty { parts.append(building) }
            if !elevation.isEmpty { parts.append(elevation) }
            if !detailType.isEmpty { parts.append(detailType) }
            if !parts.isEmpty { return parts.joined(separator: "-") }
            let fallback = detailIdOverride?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return fallback.isEmpty ? "Shot" : fallback
        }()

        let flaggedNote: String = {
            guard let metadata, metadata.isFlagged else { return "" }
            let note = metadata.noteText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return note
        }()

        let photoCount = "Photo \(index + 1) of \(max(assets.count, 1))"

        return HeaderMeta(
            propertyName: propertyName,
            shotLabel: shotLabel,
            flaggedNote: flaggedNote,
            photoCount: photoCount,
            isRetired: metadata?.isRetired == true,
            retiredReason: metadata?.retiredReason
        )
    }

    @ViewBuilder
    private func headerOverlay() -> some View {
        let safeIndex = min(max(0, index), max(0, assets.count - 1))
        let meta = assets.isEmpty ? HeaderMeta(propertyName: title, shotLabel: "Shot", flaggedNote: "", photoCount: "Photo 0 of 0", isRetired: false, retiredReason: nil)
                                : headerMeta(for: assets[safeIndex], index: safeIndex)
        let currentMetadata = assets.isEmpty ? nil : metadataForAsset(assets[safeIndex])

        ZStack(alignment: .top) {
            // Background gradient should never intercept gestures.
            LinearGradient(
                colors: [
                    Color.black.opacity(0.92),
                    Color.black.opacity(0.70),
                    Color.black.opacity(0.35),
                    Color.black.opacity(0.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)

            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(meta.propertyName)
                        .font(.system(size: 19, weight: .medium))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    Text(meta.shotLabel)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.white.opacity(0.92))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    Text(meta.flaggedNote)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundColor(.red)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(height: 18, alignment: .leading)

                    Text(meta.photoCount)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundColor(.white.opacity(0.78))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)

                    if meta.isRetired {
                        Text(retiredStatusText(reason: meta.retiredReason))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.orange.opacity(0.78))
                            .clipShape(Capsule())
                    }
                }

                Spacer(minLength: 0)

                if let currentMetadata, canShowLifecycleAction(for: currentMetadata) {
                    Button {
                        if currentMetadata.isRetired {
                            restoreConfirmShot = currentMetadata
                        } else {
                            retireSheetShot = currentMetadata
                        }
                    } label: {
                        Text(currentMetadata.isRetired ? "Restore" : "Retire")
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(.white)
                            .frame(minHeight: 42)
                            .padding(.horizontal, 14)
                            .background((currentMetadata.isRetired ? Color.green : Color.orange).opacity(0.72))
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(Color.white.opacity(0.28), lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    dismiss()
                } label: {
                    Text("Done")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(.white)
                        .frame(minHeight: 42)
                        .padding(.horizontal, 14)
                        .background(Color.black.opacity(0.55))
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .stroke(Color.white.opacity(0.28), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 10)
        }
        // Critical: do NOT make this a full-screen view.
        // Keeping it to its intrinsic height prevents it from competing with TabView paging.
        .frame(height: meta.isRetired ? 126 : 96, alignment: .top)
    }

    private func loadShotMetadataCache() {
        previousMetadataReady = false
        guard let propertyID = metadataPropertyID ?? appState.selectedPropertyID,
              let sessionID = metadataSessionID ?? appState.currentSession?.id else {
            shotMetadataByKey = [:]
            shotMetadataByShotID = [:]
            previousMetadataReady = true
            return
        }

        let entries = appState.photoViewerShotMetadata(propertyID: propertyID, sessionID: sessionID)
        var map: [String: ShotMetadata] = [:]
        var idMap: [UUID: ShotMetadata] = [:]
        for entry in entries {
            idMap[entry.shotID] = entry
            let raw = entry.originalFilename.trimmingCharacters(in: .whitespacesAndNewlines)
            if raw.isEmpty { continue }
            map[raw.lowercased()] = entry

            let url = URL(fileURLWithPath: raw)
            let filename = url.lastPathComponent.lowercased()
            if !filename.isEmpty { map[filename] = entry }

            let stem = url.deletingPathExtension().lastPathComponent.lowercased()
            if !stem.isEmpty { map[stem] = entry }

            let originalRelative = entry.originalRelativePath.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !originalRelative.isEmpty { map[originalRelative] = entry }
            let stampedRelative = entry.stampedRelativePath?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
            if !stampedRelative.isEmpty { map[stampedRelative] = entry }
        }
        shotMetadataByKey = map
        shotMetadataByShotID = idMap
        previousMetadataReady = true
    }

    private func shotIDFromAsset(_ asset: ReportAsset) -> UUID? {
        let pathStem = URL(fileURLWithPath: asset.localIdentifier).deletingPathExtension().lastPathComponent
        if let id = UUID(uuidString: pathStem) { return id }
        let filenameStem = URL(fileURLWithPath: asset.originalFilename).deletingPathExtension().lastPathComponent
        if let id = UUID(uuidString: filenameStem) { return id }
        return nil
    }

    private func metadataForAsset(_ asset: ReportAsset) -> ShotMetadata? {
        if isPreviousMetadataMode && !previousMetadataReady {
            return nil
        }
        let itemKey = URL(fileURLWithPath: asset.localIdentifier).lastPathComponent
        if let shotID = shotIDFromAsset(asset), let entry = shotMetadataByShotID[shotID] {
            return entry
        }

        let rawID = asset.localIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawFilename = asset.originalFilename.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidates = [
            rawID.lowercased(),
            URL(fileURLWithPath: rawID).lastPathComponent.lowercased(),
            URL(fileURLWithPath: rawID).deletingPathExtension().lastPathComponent.lowercased(),
            rawFilename.lowercased(),
            URL(fileURLWithPath: rawFilename).lastPathComponent.lowercased(),
            URL(fileURLWithPath: rawFilename).deletingPathExtension().lastPathComponent.lowercased(),
            "originals/\(URL(fileURLWithPath: rawFilename).lastPathComponent.lowercased())"
        ].filter { !$0.isEmpty }

        for key in candidates {
            if let entry = shotMetadataByKey[key] {
                return entry
            }
        }
        return nil
    }

    private func canShowLifecycleAction(for shot: ShotMetadata) -> Bool {
        guard !isPreviousMetadataMode else { return false }
        guard let currentSession = appState.currentSession else { return false }
        let displayedSessionID = metadataSessionID ?? currentSession.id
        guard displayedSessionID == currentSession.id else { return false }
        guard shot.sessionID == currentSession.id else { return false }
        guard shot.isGuided else { return false }
        guard !shot.isFlagged else { return false }
        guard shot.lifecycleState == .active else { return false }
        return currentSession.status == .draft && !currentSession.isSealed
    }

    private func retiredStatusText(reason: String?) -> String {
        let trimmed = reason?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "Retired" : "Retired: \(trimmed)"
    }

    private func retiringOnlyActiveLinkedEvidence(_ shot: ShotMetadata) -> Bool {
        guard let propertyID = metadataPropertyID ?? appState.selectedPropertyID else { return false }
        guard shot.isActiveForDefaultWorkflows else { return false }
        let observations = appState.localObservations(propertyID: propertyID)
        let activeMetadataByID = shotMetadataByShotID.filter { _, metadata in
            metadata.isActiveForDefaultWorkflows
        }

        return observations.contains { observation in
            guard observation.status == .active else { return false }
            guard observation.linkedShotID == shot.shotID else { return false }
            let otherActiveEvidence = observation.shots.contains { linkedShot in
                guard linkedShot.id != shot.shotID else { return false }
                return activeMetadataByID[linkedShot.id] != nil
            }
            return !otherActiveEvidence
        }
    }

    private func retireShot(_ shot: ShotMetadata, reason: String) {
        guard canShowLifecycleAction(for: shot) else {
            presentLifecycleError(LocalStoreError.shotLifecycleBlockedForSealedSession(shot.sessionID))
            return
        }
        do {
            _ = try lifecycleStore.retireShot(
                propertyID: shot.propertyID,
                sessionID: shot.sessionID,
                shotID: shot.shotID,
                reason: reason,
                retiredByUserID: appState.authenticatedSupabaseUser?.id
            )
            retireMatchingGuidedItemIfNeeded(for: shot, reason: reason)
            shotMetadataMutationSyncer.scheduleShotMetadataMutationSync(
                propertyID: shot.propertyID,
                sessionID: shot.sessionID,
                shotID: shot.shotID,
                reason: "guided_lifecycle_retire"
            )
            loadShotMetadataCache()
            onLifecycleChange?()
        } catch {
            presentLifecycleError(error)
        }
    }

    private func restoreShot(_ shot: ShotMetadata) {
        guard canShowLifecycleAction(for: shot) else {
            presentLifecycleError(LocalStoreError.shotLifecycleBlockedForSealedSession(shot.sessionID))
            return
        }
        do {
            _ = try lifecycleStore.restoreRetiredShot(
                propertyID: shot.propertyID,
                sessionID: shot.sessionID,
                shotID: shot.shotID
            )
            restoreMatchingGuidedItemIfNeeded(for: shot)
            shotMetadataMutationSyncer.scheduleShotMetadataMutationSync(
                propertyID: shot.propertyID,
                sessionID: shot.sessionID,
                shotID: shot.shotID,
                reason: "guided_lifecycle_restore"
            )
            loadShotMetadataCache()
            onLifecycleChange?()
        } catch {
            presentLifecycleError(error)
        }
    }

    private func retireMatchingGuidedItemIfNeeded(for shot: ShotMetadata, reason: String) {
        guard shot.isGuided else { return }
        do {
            let guided = try lifecycleStore.fetchGuidedShots(propertyID: shot.propertyID)
            guard let matching = guided.first(where: { guidedShot in
                guidedShot.shot?.id == shot.shotID ||
                guidedShot.id == shot.shotID ||
                guidedKey(guidedShot) == shot.shotKey
            }) else { return }
            _ = try lifecycleStore.retireGuidedShot(
                propertyID: shot.propertyID,
                sessionID: shot.sessionID,
                guidedShotID: matching.id,
                reason: reason,
                retiredByUserID: appState.authenticatedSupabaseUser?.id
            )
        } catch {
            presentLifecycleError(error)
        }
    }

    private func restoreMatchingGuidedItemIfNeeded(for shot: ShotMetadata) {
        guard shot.isGuided else { return }
        do {
            let guided = try lifecycleStore.fetchGuidedShots(propertyID: shot.propertyID)
            guard let matching = guided.first(where: { guidedShot in
                guidedShot.shot?.id == shot.shotID ||
                guidedShot.id == shot.shotID ||
                guidedKey(guidedShot) == shot.shotKey
            }) else { return }
            _ = try lifecycleStore.restoreRetiredGuidedShot(
                propertyID: shot.propertyID,
                sessionID: shot.sessionID,
                guidedShotID: matching.id
            )
        } catch {
            presentLifecycleError(error)
        }
    }

    private func guidedKey(_ guidedShot: GuidedShot) -> String {
        ShotMetadata.makeShotKey(
            building: guidedShot.building ?? "",
            elevation: guidedShot.targetElevation ?? "",
            detailType: guidedShot.detailType ?? "",
            angleIndex: max(1, guidedShot.angleIndex ?? 1)
        )
    }

    private func presentLifecycleError(_ error: Error) {
        lifecycleErrorMessage = lifecycleErrorText(error)
        showLifecycleError = true
    }

    private func lifecycleErrorText(_ error: Error) -> String {
        guard let storeError = error as? LocalStoreError else {
            return error.localizedDescription
        }
        switch storeError {
        case .shotLifecycleBlockedForSealedSession:
            return "Shot retirement is only available in draft, unsealed sessions."
        case .shotNotFound:
            return "That shot no longer exists in this session."
        case .guidedShotNotFound:
            return "That guided checkpoint no longer exists."
        case .guidedShotLifecycleInvalidState:
            return "That guided checkpoint cannot be changed from its current lifecycle state."
        case .shotLifecycleBlankReason:
            return "Choose a retirement reason before retiring the shot."
        case .shotLifecycleInvalidState(_, let expected, let actual):
            switch (expected, actual) {
            case (.active, .retired):
                return "This shot is already retired."
            case (.retired, .active):
                return "This shot is already active."
            default:
                return "This shot cannot be changed from \(actual.rawValue) to \(expected.rawValue)."
            }
        case .sessionNotFound:
            return "The current session could not be found."
        default:
            return "Unable to update shot lifecycle."
        }
    }

    private enum RetireReasonPreset: String, CaseIterable, Identifiable {
        case accidentalCapture = "accidental capture"
        case duplicate = "duplicate"
        case obstructedUnusable = "obstructed/unusable"
        case privacySensitive = "privacy/sensitive"
        case notRelevant = "not relevant"
        case other = "other"

        var id: String { rawValue }
        var title: String { rawValue }
    }

    private struct RetireShotSheet: View {
        let shot: ShotMetadata
        let requiresEvidenceAcknowledgement: Bool
        let onCancel: () -> Void
        let onConfirm: (String) -> Void

        @State private var selectedReason: RetireReasonPreset = .accidentalCapture
        @State private var otherNote: String = ""
        @State private var acknowledgedEvidenceWarning: Bool = false

        private var normalizedOtherNote: String? {
            let trimmed = otherNote.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }

        private var retirementReason: String? {
            if selectedReason == .other {
                guard let normalizedOtherNote else { return nil }
                return "other: \(normalizedOtherNote)"
            }
            return selectedReason.rawValue
        }

        private var canRetire: Bool {
            retirementReason != nil && (!requiresEvidenceAcknowledgement || acknowledgedEvidenceWarning)
        }

        var body: some View {
            NavigationStack {
                Form {
                    Section {
                        Picker("Reason", selection: $selectedReason) {
                            ForEach(RetireReasonPreset.allCases) { reason in
                                Text(reason.title).tag(reason)
                            }
                        }
                        .pickerStyle(.inline)

                        if selectedReason == .other {
                            TextField("Required note", text: $otherNote, axis: .vertical)
                                .lineLimit(2...4)
                        }
                    } header: {
                        Text("Retirement Reason")
                    }

                    if requiresEvidenceAcknowledgement {
                        Section {
                            Toggle(isOn: $acknowledgedEvidenceWarning) {
                                Text("I understand this is the only active linked evidence for its flagged issue.")
                            }
                        } header: {
                            Text("Flagged Issue Warning")
                        } footer: {
                            Text("Retiring is allowed, but the issue may be left without active linked evidence until another photo is captured or restored.")
                        }
                    }

                    Section {
                        Text("The shot metadata and original media file will be preserved. This does not delete files. Retired shots are hidden from the normal gallery.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .navigationTitle("Retire Shot")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", action: onCancel)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Retire", role: .destructive) {
                            if let retirementReason {
                                onConfirm(retirementReason)
                            }
                        }
                        .disabled(!canRetire)
                    }
                }
            }
        }
    }

    private struct FilmStrip: View {

        let assets: [ReportAsset]
        @Binding var selectedIndex: Int
        @Binding var isPagingDrag: Bool
        @ObservedObject var cache: AssetImageCache

        private let thumbSide: CGFloat = 36
        private let spacing: CGFloat = 2

        // Selected styling
        // Slightly larger when settled to match Photos feel.
        private let selectedScale: CGFloat = 1.28
        private let selectedExtraSidePadding: CGFloat = 10

        // While the user is dragging the strip, do NOT fight them with scrollTo.
        @State private var isUserDragging: Bool = false

        // Viewport width for proper end padding so the first/last thumb can reach center.
        @State private var viewportWidth: CGFloat = 0

        // Momentum haptics window (keeps ticking during deceleration)
        @State private var momentumHapticsUntil: Date = .distantPast
        @State private var lastHapticIndex: Int = -1
        // Avoid “random” haptics caused by layout/appearance updates (eg. bars reappearing on zoom-out).
        // We only tick haptics after the user has actually interacted with the filmstrip.
        @State private var hasUserInteractedWithStrip: Bool = false

        // Debounced "settle" so we do NOT kill momentum.
        // We only snap-to-center after scrolling activity has stopped.
        @State private var settleWorkItem: DispatchWorkItem? = nil

        // Haptic on each index change while the user is interacting with the strip.
        private let haptic = UIImpactFeedbackGenerator(style: .light)

        private struct ItemMidXKey: PreferenceKey {
            static var defaultValue: [Int: CGFloat] = [:]
            static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
                value.merge(nextValue(), uniquingKeysWith: { $1 })
            }
        }

        var body: some View {
            ScrollViewReader { proxy in
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.black.opacity(0.45))

                    GeometryReader { outerGeo in
                        let w = outerGeo.size.width
                        let maxThumbWidth = (thumbSide * selectedScale) + (selectedExtraSidePadding * 2)
                        let sidePad = max(0, (w - maxThumbWidth) * 0.5)

                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: spacing) {
                                ForEach(Array(assets.enumerated()), id: \.element.localIdentifier) { idx, asset in
                                    let selected = (idx == selectedIndex)

                                    FilmThumb(
                                        asset: asset,
                                        isSelected: selected,
                                        cache: cache,
                                        side: thumbSide
                                    )
                                    .scaleEffect(selected ? selectedScale : 1.0)
                                    .padding(.horizontal, selected ? selectedExtraSidePadding : 0)
                                    .animation(.easeOut(duration: 0.10), value: selectedIndex)
                                    .id(idx)
                                    .contentShape(Rectangle())
                                    .onTapGesture {
                                        // Tap should jump immediately and center.
                                        isUserDragging = false
                                        momentumHapticsUntil = .distantPast
                                        selectedIndex = idx

                                        haptic.impactOccurred()
                                        haptic.prepare()
                                        lastHapticIndex = idx

                                        withAnimation(.easeOut(duration: 0.12)) {
                                            proxy.scrollTo(idx, anchor: .center)
                                        }
                                    }
                                    // Measure each thumb’s midX in the *visible viewport* coordinate space.
                                    .background(
                                        GeometryReader { itemGeo in
                                            Color.clear
                                                .preference(
                                                    key: ItemMidXKey.self,
                                                    value: [idx: itemGeo.frame(in: .named("filmstripViewport")).midX]
                                                )
                                        }
                                    )
                                }
                            }
                            // Critical: real padding so end items can reach the center.
                            .padding(.horizontal, sidePad)
                            .padding(.vertical, 6)
                        }
                        .scrollIndicators(.hidden)
                        .coordinateSpace(name: "filmstripViewport")
                        .onAppear {
                            viewportWidth = w

                            // Prime haptics and state. Doing a second prepare on the next run loop
                            // prevents the “first open has no haptics” behavior.
                            lastHapticIndex = selectedIndex
                            hasUserInteractedWithStrip = false
                            isUserDragging = false
                            momentumHapticsUntil = .distantPast

                            haptic.prepare()
                            DispatchQueue.main.async {
                                haptic.prepare()
                                proxy.scrollTo(selectedIndex, anchor: .center)
                            }
                        }
                        .onChange(of: w) { _, newW in
                            viewportWidth = newW
                        }
                        // Track user drag so programmatic centering does not fight their finger.
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { _ in
                                    // If the user is paging the main photo, do not let the filmstrip logic fight it.
                                    if isPagingDrag { return }

                                    if !isUserDragging {
                                        isUserDragging = true
                                        hasUserInteractedWithStrip = true

                                        // Re-prime haptics at the exact moment the user begins interacting.
                                        haptic.prepare()
                                    }

                                    // While finger is down, keep the momentum window alive.
                                    momentumHapticsUntil = Date().addingTimeInterval(0.90)

                                    // Cancel any pending settle snap while user is actively moving.
                                    settleWorkItem?.cancel()
                                    settleWorkItem = nil
                                }
                                .onEnded { _ in
                                    if isPagingDrag { return }

                                    // Finger lifted. Do NOT snap here. Let the scroll view decelerate naturally.
                                    isUserDragging = false
                                    momentumHapticsUntil = Date().addingTimeInterval(0.90)
                                },
                            including: .all
                        )
                        // This is the core behavior:
                        // As the strip scrolls (drag or momentum), pick the thumb closest to center.
                        .onPreferenceChange(ItemMidXKey.self) { midXs in
                            if isPagingDrag { return }
                            guard viewportWidth > 1 else { return }
                            guard !midXs.isEmpty else { return }

                            // Critical fix for the neighbor-page "blip":
                            // Only allow midX-driven selection changes when the user has actually interacted
                            // with the strip (dragging) or we're in momentum deceleration from that interaction.
                            // Layout / overlay transitions can fire preference updates; those must NOT change pages.
                            let allowSelectionUpdates = hasUserInteractedWithStrip && (isUserDragging || (Date() < momentumHapticsUntil))
                            if !allowSelectionUpdates {
                                return
                            }

                            let centerX = viewportWidth * 0.5

                            var bestIdx: Int = selectedIndex
                            var bestDist: CGFloat = .greatestFiniteMagnitude

                            for (idx, midX) in midXs {
                                let d = abs(midX - centerX)
                                if d < bestDist {
                                    bestDist = d
                                    bestIdx = idx
                                }
                            }

                            if bestIdx != selectedIndex {
                                selectedIndex = bestIdx

                                // Haptic per photo change while dragging AND during momentum deceleration.
                                if bestIdx != lastHapticIndex {
                                    haptic.impactOccurred()
                                    haptic.prepare()
                                    lastHapticIndex = bestIdx
                                }
                            }

                            // Debounced settle: do not fight momentum.
                            // When scrolling activity stops (no more midX updates), snap once to center.
                            settleWorkItem?.cancel()
                            let work = DispatchWorkItem {
                                // Only settle when finger is up.
                                guard !isUserDragging else { return }
                                withAnimation(.easeOut(duration: 0.14)) {
                                    proxy.scrollTo(selectedIndex, anchor: .center)
                                }
                            }
                            settleWorkItem = work
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
                        }
                    }
                    .frame(height: thumbSide + 12)
                }
                .frame(height: thumbSide + 12)
                // If selection changes from outside (page swipe or tap), keep strip centered.
                // Do not fight active dragging or deceleration.
                .onChange(of: selectedIndex) { _, newValue in
                    // If selection changes from outside (page swipe or tap), keep strip centered.
                    // Do not fight active dragging, momentum, or page swipes.
                    if isPagingDrag { return }
                    if isUserDragging { return }
                    if Date() < momentumHapticsUntil { return }

                    withAnimation(.easeOut(duration: 0.12)) {
                        proxy.scrollTo(newValue, anchor: .center)
                    }
                }
            }
        }

        private struct FilmThumb: View {

            let asset: ReportAsset
            let isSelected: Bool
            @ObservedObject var cache: AssetImageCache
            let side: CGFloat

            @State private var img: UIImage? = nil

            var body: some View {
                ZStack {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.white.opacity(0.10))
                        .frame(width: side, height: side)

                    if let img {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(width: side, height: side)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 2)
                        .stroke(isSelected ? Color.white.opacity(0.95) : Color.white.opacity(0.10), lineWidth: isSelected ? 2 : 1)
                )
                .onAppear {
                    if img != nil { return }
                    let scale = UIScreen.currentScale
                    // Keep filmstrip in thumbnail mode; full-res is loaded only in the focused image viewer.
                    let px: CGFloat = max(180, side * 2) * scale
                    cache.requestThumbnail(for: asset, pixelSize: px) { im in
                        DispatchQueue.main.async { self.img = im }
                    }
                }
            }
        }
    }
private struct FullImage: View {

    let asset: ReportAsset
    let assetId: String
    @ObservedObject var cache: AssetImageCache
    let resetToken: Int
    let onHideBars: () -> Void
    let onShowBars: () -> Void

    @State private var full: UIImage? = nil
    @State private var thumb: UIImage? = nil

    // A stable key that changes whenever we need a hard reset, even if UIImage instances are reused.
    private var zoomKey: String { "\(assetId)-\(resetToken)" }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let full {
                ZoomableScrollImage(
                    image: full,
                    imageKey: zoomKey,
                    onHideBars: onHideBars,
                    onShowBars: onShowBars
                )
                .id(zoomKey)
                .ignoresSafeArea()
            } else if let thumb {
                Image(uiImage: thumb)
                    .resizable()
                    .scaledToFit()
                    .ignoresSafeArea()
            } else {
                // No spinner: avoid the “scroll wheel” flash during first fast scrub.
                Color.black.ignoresSafeArea()
            }
        }
        .onAppear {
            loadImagesIfNeeded()
        }
        .onChange(of: assetId) { _, _ in
            // Ensure we reset state if SwiftUI reuses the view.
            full = nil
            thumb = nil
            loadImagesIfNeeded()
        }
    }

    private func loadImagesIfNeeded() {
        // Kick a quick thumbnail first so scrubbing feels instant.
        if thumb == nil {
            let scale = UIScreen.currentScale
            let px: CGFloat = 420 * scale
            cache.requestThumbnail(for: asset, pixelSize: px) { im in
                DispatchQueue.main.async { self.thumb = im }
            }
        }

        if full != nil { return }
        cache.requestFull(for: asset) { im in
            DispatchQueue.main.async { self.full = im }
        }
    }
}

        private struct ZoomableScrollImage: UIViewRepresentable {

        let image: UIImage
        let imageKey: String
        let onHideBars: () -> Void
        let onShowBars: () -> Void

        func makeUIView(context: Context) -> PhotoZoomContainerView {
            let v = PhotoZoomContainerView()
            v.onHideBars = onHideBars
            v.onShowBars = onShowBars
            v.setImage(image, key: imageKey)
            return v
        }

        func updateUIView(_ uiView: PhotoZoomContainerView, context: Context) {
            uiView.onHideBars = onHideBars
            uiView.onShowBars = onShowBars
            uiView.setImage(image, key: imageKey)
        }

        final class PhotoZoomScrollView: UIScrollView, UIGestureRecognizerDelegate {

            /// Return true to allow the scroll view pan gesture to begin.
            /// We use this to let the parent TabView own horizontal paging when the image is at-fit.
            var shouldAllowPan: (() -> Bool)? = nil

            override init(frame: CGRect) {
                super.init(frame: frame)
                // Apple requirement: UIScrollViewPanGestureRecognizer delegate must be the scroll view.
                panGestureRecognizer.delegate = self
            }

            required init?(coder: NSCoder) {
                super.init(coder: coder)
                // Apple requirement: UIScrollViewPanGestureRecognizer delegate must be the scroll view.
                panGestureRecognizer.delegate = self
            }

            override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
                if gestureRecognizer === panGestureRecognizer {
                    return shouldAllowPan?() ?? true
                }
                return true
            }
        }

        final class PhotoZoomContainerView: UIView, UIScrollViewDelegate {

            var onHideBars: (() -> Void)? = nil
            var onShowBars: (() -> Void)? = nil
            

            private let scrollView = PhotoZoomScrollView()
            private let imageView = UIImageView()
            private var currentImageKey: String? = nil
            private var needsInitialFit: Bool = true
            private var lastBoundsSize: CGSize = .zero

            private var barsAreHidden: Bool = false
            // True while the user is actively pinching (UIScrollView zoom gesture).
            private var isUserZooming: Bool = false
            // True while we are performing a programmatic zoom animation (double tap).
            // While this is true, we must NOT flip the paging/gesture handshake mid-animation,
            // or certain images (commonly those whose fitScale == 1.0) will “snap” at the end.
            private var isProgrammaticZooming: Bool = false

            // While zooming out to fit, suppress recent TabView/page swipes from affecting layout.
            // This prevents the adjacent page from flashing during the zoom-out animation.
            private var isZoomingOutToFit: Bool = false
            private var zoomOutBeganAt: CFTimeInterval = 0
            private let zoomOutBlockSeconds: CFTimeInterval = 0.22

            // Stable haptic gating: avoid any incidental feedback during zoom-out settle.
            private var pendingShowBarsAfterZoomOut: Bool = false

            // When we restore bars (header + filmstrip), SwiftUI can trigger a layout transaction
            // that briefly lets the TabView show an adjacent page snapshot. Suppress handshake churn
            // during that restore window.
            private var isRestoringBars: Bool = false
            private var restoreBarsBeganAt: CFTimeInterval = 0
            private let restoreBarsBlockSeconds: CFTimeInterval = 0.18

           

            override init(frame: CGRect) {
                super.init(frame: frame)
                commonInit()
            }

            required init?(coder: NSCoder) {
                super.init(coder: coder)
                commonInit()
            }

            private func commonInit() {
                backgroundColor = .black

                scrollView.backgroundColor = .black
                scrollView.showsHorizontalScrollIndicator = false
                scrollView.showsVerticalScrollIndicator = false
                scrollView.bouncesZoom = true
                scrollView.decelerationRate = .fast
                scrollView.delegate = self
                scrollView.alwaysBounceVertical = false
                scrollView.alwaysBounceHorizontal = false

                imageView.contentMode = .scaleAspectFit
                imageView.backgroundColor = .clear
                imageView.isUserInteractionEnabled = true

                addSubview(scrollView)
                scrollView.addSubview(imageView)

                let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
                doubleTap.numberOfTapsRequired = 2
                scrollView.addGestureRecognizer(doubleTap)
            }
            private func updatePagingHandshake() {
                let now = CACurrentMediaTime()

                // During programmatic zoom-out and immediately after bar restoration, do NOT let TabView
                // see a 1-finger horizontal gesture. We temporarily let the scroll view "own" the pan
                // (even at-fit) so TabView cannot peek the neighbor page for a frame.
                var blockPaging = false

                if isZoomingOutToFit {
                    let elapsed = now - zoomOutBeganAt
                    if elapsed < zoomOutBlockSeconds {
                        blockPaging = true
                    } else {
                        isZoomingOutToFit = false
                    }
                }

                if isRestoringBars {
                    let elapsed = now - restoreBarsBeganAt
                    if elapsed < restoreBarsBlockSeconds {
                        blockPaging = true
                    } else {
                        isRestoringBars = false
                    }
                }

                let tol: CGFloat = 0.03
                let atFit = abs(scrollView.zoomScale - scrollView.minimumZoomScale) <= tol

                // Always keep the scroll view enabled for pinch + double tap.
                scrollView.panGestureRecognizer.isEnabled = true
                scrollView.isScrollEnabled = true

                // Gesture ownership:
                // - Normal state at-fit: require 2 fingers so a 1-finger swipe pages the TabView.
                // - While blockPaging at-fit: require only 1 finger so the scroll view captures the gesture
                //   and TabView cannot page/peek during zoom-out or bar restore transactions.
                if atFit {
                    scrollView.panGestureRecognizer.minimumNumberOfTouches = blockPaging ? 1 : 2
                } else {
                    scrollView.panGestureRecognizer.minimumNumberOfTouches = 1
                }

                // Bars behavior:
                if atFit {
                    if barsAreHidden {
                        if blockPaging || isProgrammaticZooming || isUserZooming {
                            pendingShowBarsAfterZoomOut = true
                        } else {
                            barsAreHidden = false
                            onShowBars?()
                        }
                    }
                } else {
                    if !barsAreHidden {
                        barsAreHidden = true
                        onHideBars?()
                    }
                }

                // Delegate gate:
                // - Normal at-fit: do not allow 1-finger panning inside the scroll view.
                // - While blockPaging: DO allow it so the scroll view can "eat" the gesture and prevent
                //   TabView from showing the adjacent page.
                let allowAtFitPanDuringBlock = blockPaging
                scrollView.shouldAllowPan = { [weak self] in
                    guard let self else { return true }
                    let tol: CGFloat = 0.03
                    let atFit = abs(self.scrollView.zoomScale - self.scrollView.minimumZoomScale) <= tol
                    if atFit {
                        return allowAtFitPanDuringBlock
                    }
                    return true
                }
            }

            func setImage(_ image: UIImage, key: String) {
                if currentImageKey != key {
                    currentImageKey = key

                    // Hard reset state for a new asset.
                    // IMPORTANT: do NOT set zoomScale to minimumZoomScale here because minimumZoomScale
                    // is not valid until we have bounds and compute fitScale in layoutSubviews.
                    needsInitialFit = true
                    barsAreHidden = false
                    isProgrammaticZooming = false
                    lastBoundsSize = .zero

                    imageView.image = image

                    // Reset to a neutral zoom immediately; layoutSubviews will apply the true fitScale.
                    scrollView.setZoomScale(1.0, animated: false)
                    scrollView.contentOffset = .zero

                    setNeedsLayout()
                } else {
                    // Same key: allow opportunistic -> HQ image swap without resetting zoom.
                    imageView.image = image
                }
            }

            override func layoutSubviews() {
                super.layoutSubviews()

                scrollView.frame = bounds

                let boundsSize = scrollView.bounds.size
                guard boundsSize.width > 1, boundsSize.height > 1 else { return }

                if boundsSize != lastBoundsSize {
                    lastBoundsSize = boundsSize
                    needsInitialFit = true
                }

                guard let img = imageView.image else { return }

                let imageSize = img.size

                // Base (unzoomed) image view size.
                // Do NOT force scrollView.contentSize here.
                // UIScrollView manages contentSize for zooming based on the zoomed view.
                imageView.frame = CGRect(origin: .zero, size: imageSize)

                let scaleW = boundsSize.width / max(imageSize.width, 1)
                let scaleH = boundsSize.height / max(imageSize.height, 1)
                let fitScaleUncapped = min(scaleW, scaleH)
                let fitScale = min(fitScaleUncapped, 1.0)

                scrollView.minimumZoomScale = fitScale
                scrollView.maximumZoomScale = max(fitScale * 6.0, 3.0)

                if needsInitialFit {
                    needsInitialFit = false

                    // Apply true fit now that minimumZoomScale is valid.
                    scrollView.setZoomScale(fitScale, animated: false)
                    scrollView.contentOffset = .zero

                    updatePagingHandshake()
                } else {
                    // Clamp into the new range if needed (eg after rotation).
                    if scrollView.zoomScale < scrollView.minimumZoomScale {
                        scrollView.setZoomScale(scrollView.minimumZoomScale, animated: false)
                    }
                    if scrollView.zoomScale > scrollView.maximumZoomScale {
                        scrollView.setZoomScale(scrollView.maximumZoomScale, animated: false)
                    }
                }

                centerImage()
            }

            func viewForZooming(in scrollView: UIScrollView) -> UIView? {
                imageView
            }
            
            func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
                isUserZooming = true
            }
            
            func scrollViewDidZoom(_ scrollView: UIScrollView) {
                centerImage()

                let tol: CGFloat = 0.03
                let atFit = abs(scrollView.zoomScale - scrollView.minimumZoomScale) <= tol

                // Hide bars as soon as we leave fit (pinch or programmatic).
                if !atFit {
                    if !barsAreHidden {
                        barsAreHidden = true
                        onHideBars?()
                    }
                    return
                }

                // We are at fit. Do NOT show bars during the zoom gesture or animation.
                // Defer bar restore until zoom ends to prevent TabView neighbor-page peeks.
                if barsAreHidden {
                    if isProgrammaticZooming || isUserZooming {
                        pendingShowBarsAfterZoomOut = true
                    } else {
                        barsAreHidden = false
                        onShowBars?()
                    }
                }
            }

            func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
                // Pinch session ended.
                isUserZooming = false

                // Programmatic zoom animation has finished; it is now safe to update the paging handshake.
                if isProgrammaticZooming {
                    isProgrammaticZooming = false

                    // If we were zooming out to fit, keep suppression briefly to avoid neighbor-page peek.
                    if isZoomingOutToFit {
                        zoomOutBeganAt = CACurrentMediaTime()
                    }
                }

                // If we deferred bar restoration (double tap or pinch back to fit), restore now.
                if pendingShowBarsAfterZoomOut {
                    pendingShowBarsAfterZoomOut = false
                    barsAreHidden = false

                    // Mark a short restore window to prevent TabView neighbor-page peeks
                    // during the SwiftUI overlay transition.
                    isRestoringBars = true
                    restoreBarsBeganAt = CACurrentMediaTime()

                    // Restore bars on the next run loop tick to avoid participating in the zoom transaction.
                    DispatchQueue.main.async { [weak self] in
                        guard let self else { return }
                        self.onShowBars?()
                    }
                }

                // Only update the paging handshake after the zoom transaction and any bar restore tick.
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.updatePagingHandshake()
                }
            }


            private func centerImage() {
                let boundsSize = scrollView.bounds.size
                let contentSize = imageView.frame.size

                let offsetX = max(0, (boundsSize.width - contentSize.width) * 0.5)
                let offsetY = max(0, (boundsSize.height - contentSize.height) * 0.5)

                imageView.center = CGPoint(
                    x: contentSize.width * 0.5 + offsetX,
                    y: contentSize.height * 0.5 + offsetY
                )
            }

            @objc private func handleDoubleTap(_ gr: UITapGestureRecognizer) {
                let minScale = scrollView.minimumZoomScale
                let maxScale = scrollView.maximumZoomScale

                let isAtMin = abs(scrollView.zoomScale - minScale) < 0.01

                if isAtMin {
                    // Zoom in around the tapped point.
                    let targetScale = min(minScale * 2.5, maxScale)

                    if !barsAreHidden {
                        barsAreHidden = true
                        onHideBars?()
                    }

                    let point = gr.location(in: imageView)

                    let w = scrollView.bounds.size.width / targetScale
                    let h = scrollView.bounds.size.height / targetScale
                    let x = point.x - (w * 0.5)
                    let y = point.y - (h * 0.5)

                    // Mark that we are starting a programmatic zoom animation.
                    isProgrammaticZooming = true
                    scrollView.zoom(to: CGRect(x: x, y: y, width: w, height: h), animated: true)
                } else {
                    // Mark that we are starting a programmatic zoom animation.
                    isProgrammaticZooming = true

                    // We are zooming out to fit. Suppress gesture-handshake churn briefly so TabView
                    // never peeks the adjacent page (the "second-to-last flashes" symptom).
                    isZoomingOutToFit = true
                    zoomOutBeganAt = CACurrentMediaTime()
                    pendingShowBarsAfterZoomOut = true

                    // Zooming out: use setZoomScale so it animates smoothly even when minScale == 1.0
                    scrollView.setZoomScale(minScale, animated: true)
                }
            }
        }
    }
}

