import SwiftUI

enum MainPage: String, CaseIterable, Identifiable {
    case home = "Home"
    case liveNav = "Live Nav"
    case library = "Library"
    case importFace = "Import"
    case install = "Install"
    case settings = "Settings"

    var id: String { rawValue }

    var fullTitle: String {
        switch self {
        case .liveNav: return "Live Navigation"
        default: return rawValue
        }
    }

    var systemImage: String {
        switch self {
        case .home: return "applewatch.radiowaves.left.and.right"
        case .liveNav: return "location.north.line.fill"
        case .library: return "square.grid.2x2.fill"
        case .importFace: return "folder.badge.plus"
        case .install: return "arrow.down.circle.fill"
        case .settings: return "gearshape.fill"
        }
    }
}

struct MainNavigationView: View {
    @EnvironmentObject private var deviceManager: WatchDeviceManager
    @EnvironmentObject private var library: WatchFaceLibraryStore

    @State private var selectedPage: MainPage = .home
    @State private var selectedInstallFaceID: UUID?
    @State private var incomingSharedFileURL: URL?
    @State private var showDiagnosticsSheet = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedPage {
                case .home:
                    HomeView(
                        onOpenInstall: { faceID in
                            selectedInstallFaceID = faceID
                            switchPage(.install)
                        },
                        onOpenSettings: { switchPage(.settings) },
                        onOpenDiagnostics: { showDiagnosticsSheet = true }
                    )
                case .liveNav:
                    LiveNavigationView()
                case .library:
                    LibraryView(
                        onSelectForInstall: { record in
                            selectedInstallFaceID = record.id
                            switchPage(.install)
                        },
                        onOpenImport: { switchPage(.importFace) }
                    )
                case .importFace:
                    ImportView(
                        incomingFileURL: $incomingSharedFileURL,
                        onImportedAndInstall: { record in
                            selectedInstallFaceID = record.id
                            switchPage(.install)
                        },
                        onImportedToLibrary: {
                            switchPage(.library)
                        }
                    )
                case .install:
                    InstallView(
                        selectedFaceID: $selectedInstallFaceID,
                        onOpenHome: { switchPage(.home) },
                        onOpenImport: { switchPage(.importFace) },
                        onOpenDiagnostics: { showDiagnosticsSheet = true }
                    )
                case .settings:
                    SettingsView(onOpenDiagnostics: { showDiagnosticsSheet = true })
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                oledTabBar
            }
        }
        .background(TVATheme.oledBlack.ignoresSafeArea())
        .sheet(isPresented: $showDiagnosticsSheet) {
            DiagnosticsView()
        }
        .onOpenURL { url in
            incomingSharedFileURL = url
            switchPage(.importFace)
        }
        .onAppear {
            if selectedInstallFaceID == nil {
                selectedInstallFaceID = library.watchFaces.first?.id
            }
        }
    }

    private var oledTabBar: some View {
        HStack(spacing: 2) {
            ForEach(MainPage.allCases) { page in
                let isSelected = (selectedPage == page)
                Button {
                    switchPage(page)
                } label: {
                    VStack(spacing: 4) {
                        ZStack(alignment: .topTrailing) {
                            Image(systemName: page.systemImage)
                                .font(.system(size: 18, weight: isSelected ? .semibold : .regular))
                            if page == .install && deviceManager.transferState.isActive {
                                Circle()
                                    .fill(TVATheme.amber)
                                    .frame(width: 7, height: 7)
                                    .offset(x: 4, y: -2)
                            }
                        }
                        Text(page.rawValue)
                            .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(isSelected ? TVATheme.amber : TVATheme.muted)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(page.fullTitle)
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 6)
        .padding(.bottom, 4)
        .background(
            TVATheme.charcoal.opacity(0.96)
                .overlay(alignment: .top) {
                    Rectangle().fill(TVATheme.hairline).frame(height: 0.7)
                }
                .ignoresSafeArea(edges: .bottom)
        )
    }

    private func switchPage(_ page: MainPage) {
        if selectedPage != page {
            Haptics.selection()
            withAnimation(.easeInOut(duration: 0.16)) {
                selectedPage = page
            }
        }
    }
}
