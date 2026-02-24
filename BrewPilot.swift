import SwiftUI

// MARK: - Data Model

struct BrewService: Identifiable, Equatable {
    let id: String  // service name
    let name: String
    var status: ServiceStatus
    let user: String?
    let file: String?

    enum ServiceStatus: String {
        case started
        case stopped
        case error
        case none
        case unknown

        var color: Color {
            switch self {
            case .started: return .green
            case .stopped: return Color(.systemGray)
            case .error: return .red
            case .none: return Color(.systemGray)
            case .unknown: return .orange
            }
        }

        var label: String {
            switch self {
            case .started: return "Running"
            case .stopped: return "Stopped"
            case .error: return "Error"
            case .none: return "Not registered"
            case .unknown: return "Unknown"
            }
        }

        var symbolName: String {
            switch self {
            case .started: return "circle.fill"
            case .stopped: return "circle"
            case .error: return "exclamationmark.circle.fill"
            case .none: return "circle.dotted"
            case .unknown: return "questionmark.circle"
            }
        }
    }
}

// MARK: - Brew Service Manager

@MainActor
class BrewServiceManager: ObservableObject {
    @Published var services: [BrewService] = []
    @Published var isLoading = false
    @Published var lastError: String?
    @Published var lastRefresh: Date?

    private var brewPath: String?

    init() {
        brewPath = findBrewPath()
        Task { await refresh() }
    }

    var runningCount: Int {
        services.filter { $0.status == .started }.count
    }

    var totalCount: Int {
        services.count
    }

    var statusText: String {
        if services.isEmpty { return "No services" }
        return "\(runningCount)/\(totalCount)"
    }

    private func findBrewPath() -> String? {
        let candidates = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"]
        for path in candidates {
            if FileManager.default.fileExists(atPath: path) {
                return path
            }
        }
        return nil
    }

    func refresh() async {
        guard let brewPath = brewPath else {
            lastError = "Homebrew not found. Install from https://brew.sh"
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            let output = try await runCommand(brewPath, arguments: ["services", "list", "--json"])
            let parsed = try parseJSON(output)
            services = parsed
            lastError = nil
            lastRefresh = Date()
        } catch {
            lastError = error.localizedDescription
        }
    }

    func start(_ service: BrewService) async {
        await runBrewServiceCommand("start", serviceName: service.name)
    }

    func stop(_ service: BrewService) async {
        await runBrewServiceCommand("stop", serviceName: service.name)
    }

    func restart(_ service: BrewService) async {
        await runBrewServiceCommand("restart", serviceName: service.name)
    }

    private func runBrewServiceCommand(_ action: String, serviceName: String) async {
        guard let brewPath = brewPath else { return }

        do {
            _ = try await runCommand(brewPath, arguments: ["services", action, serviceName])
            // Brief pause to let launchctl update
            try? await Task.sleep(nanoseconds: 500_000_000)
            await refresh()
        } catch {
            lastError = "Failed to \(action) \(serviceName): \(error.localizedDescription)"
            await refresh()
        }
    }

    private func runCommand(_ path: String, arguments: [String]) async throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments

        let pipe = Pipe()
        let errorPipe = Pipe()
        process.standardOutput = pipe
        process.standardError = errorPipe

        try process.run()
        process.waitUntilExit()

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8) ?? ""

        if process.terminationStatus != 0 {
            let errData = errorPipe.fileHandleForReading.readDataToEndOfFile()
            let errOutput = String(data: errData, encoding: .utf8) ?? "Unknown error"
            throw NSError(domain: "BrewPilot", code: Int(process.terminationStatus),
                         userInfo: [NSLocalizedDescriptionKey: errOutput.trimmingCharacters(in: .whitespacesAndNewlines)])
        }

        return output
    }

    private func parseJSON(_ json: String) throws -> [BrewService] {
        guard let data = json.data(using: .utf8) else { return [] }

        // Handle empty output (no services)
        let trimmed = json.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "[]" { return [] }

        guard let array = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }

        return array.compactMap { dict -> BrewService? in
            guard let name = dict["name"] as? String else { return nil }
            let statusStr = dict["status"] as? String ?? "unknown"
            let status = BrewService.ServiceStatus(rawValue: statusStr) ?? .unknown
            let user = dict["user"] as? String
            let file = dict["file"] as? String

            return BrewService(id: name, name: name, status: status, user: user, file: file)
        }
    }
}

// MARK: - Service Row View

struct ServiceRowView: View {
    let service: BrewService
    let onStart: () -> Void
    let onStop: () -> Void
    let onRestart: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 8) {
            // Status indicator
            Image(systemName: service.status.symbolName)
                .foregroundStyle(service.status.color)
                .font(.system(size: 10))
                .frame(width: 14)

            // Service name
            VStack(alignment: .leading, spacing: 1) {
                Text(service.name)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                Text(service.status.label)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            // Action buttons
            if isHovering {
                HStack(spacing: 4) {
                    if service.status == .started {
                        ActionButton(symbol: "stop.fill", color: .red, tooltip: "Stop") {
                            onStop()
                        }
                        ActionButton(symbol: "arrow.clockwise", color: .orange, tooltip: "Restart") {
                            onRestart()
                        }
                    } else {
                        ActionButton(symbol: "play.fill", color: .green, tooltip: "Start") {
                            onStart()
                        }
                    }
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(isHovering ? Color(.unemphasizedSelectedContentBackgroundColor) : .clear)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
    }
}

struct ActionButton: View {
    let symbol: String
    let color: Color
    let tooltip: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10))
                .foregroundStyle(color)
                .frame(width: 22, height: 22)
                .background(color.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .help(tooltip)
    }
}

// MARK: - Main Content View

struct ContentView: View {
    @ObservedObject var manager: BrewServiceManager

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Image(systemName: "mug.fill")
                    .foregroundStyle(.secondary)
                Text("BrewPilot")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if manager.isLoading {
                    ProgressView()
                        .scaleEffect(0.5)
                        .frame(width: 16, height: 16)
                } else {
                    Button(action: { Task { await manager.refresh() } }) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("Refresh services")
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 6)

            Divider()
                .padding(.horizontal, 8)

            // Service list
            if let error = manager.lastError {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 24))
                        .foregroundStyle(.orange)
                    Text(error)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(20)
            } else if manager.services.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "mug")
                        .font(.system(size: 24))
                        .foregroundStyle(.secondary)
                    Text("No Homebrew services found")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Text("Install services like redis, postgresql,\nor nginx via Homebrew to manage them here.")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                }
                .padding(20)
            } else {
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(manager.services) { service in
                            ServiceRowView(
                                service: service,
                                onStart: { Task { await manager.start(service) } },
                                onStop: { Task { await manager.stop(service) } },
                                onRestart: { Task { await manager.restart(service) } }
                            )
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, 4)
                }
                .frame(maxHeight: 300)
            }

            Divider()
                .padding(.horizontal, 8)

            // Footer
            HStack {
                if let lastRefresh = manager.lastRefresh {
                    Text("Updated \(lastRefresh, style: .relative) ago")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .font(.system(size: 11))
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .frame(width: 280)
        .onReceive(Timer.publish(every: 5, on: .main, in: .common).autoconnect()) { _ in
            Task { await manager.refresh() }
        }
    }
}

// MARK: - App Entry Point

@main
struct BrewPilotApp: App {
    @StateObject private var manager = BrewServiceManager()

    var body: some Scene {
        MenuBarExtra {
            ContentView(manager: manager)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "mug.fill")
                if !manager.services.isEmpty {
                    Text(manager.statusText)
                        .font(.system(size: 11))
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}
