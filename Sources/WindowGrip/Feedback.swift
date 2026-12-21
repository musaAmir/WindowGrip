import AppKit
import SwiftUI

struct FeedbackChannels: Decodable {
    let email: String
    let githubRepository: String
    let publicIssues: Bool

    static let current: Self? = {
        guard let file = Bundle.main.url(forResource: "Feedback", withExtension: "json"),
              let data = try? Data(contentsOf: file),
              let channels = try? JSONDecoder().decode(Self.self, from: data),
              channels.address != nil || channels.issues != nil else { return nil }
        return channels
    }()

    var address: String? {
        email.wholeMatch(of: #/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/#) == nil ? nil : email
    }

    var issues: URL? {
        guard publicIssues, githubRepository.wholeMatch(of: #/[A-Za-z0-9-]+\/[A-Za-z0-9_.-]+/#) != nil else { return nil }
        return URL(string: "https://github.com/\(githubRepository)/issues/new/choose")
    }

    enum Topic: String, CaseIterable {
        case bug = "Bug report"
        case idea = "Feature request"
        case other = "General feedback"

        var prompt: String {
            switch self {
            case .bug: "What happened?\n\nWhat did you expect?\n\nSteps to reproduce:\n"
            case .idea: "What would you like to do?\n\nHow could WindowGrip help?\n"
            case .other: ""
            }
        }
    }

    func draft(_ topic: Topic, details: String?) -> URL? {
        guard let address else { return nil }
        var url = URLComponents()
        url.scheme = "mailto"
        url.path = address
        let body = [topic.prompt, details].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n\n")
        url.queryItems = [URLQueryItem(name: "subject", value: "WindowGrip — \(topic.rawValue)"),
                          URLQueryItem(name: "body", value: body.replacingOccurrences(of: "\n", with: "\r\n"))]
        return url.url
    }
}

struct FeedbackView: View {
    let channels: FeedbackChannels
    @Environment(\.dismiss) private var dismiss
    @State private var topic = FeedbackChannels.Topic.bug
    @State private var includeVersions = false
    @State private var mailFailed = false

    private var versions: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "WindowGrip \(SettingsView.version) · macOS \(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Send Feedback").font(.title2.bold())
            if let address = channels.address {
                Text("Write privately to the developer. You can edit your draft and attach screenshots in your email app.")
                    .foregroundStyle(.secondary)
                Picker("Topic", selection: $topic) {
                    ForEach(FeedbackChannels.Topic.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                Toggle("Include \(versions)", isOn: $includeVersions)
                HStack {
                    Text(address).textSelection(.enabled)
                    Spacer()
                    Button("Copy Address") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(address, forType: .string)
                    }
                }
                if mailFailed {
                    Text("Couldn’t open an email app. Copy the address and use your usual email service.")
                        .foregroundStyle(.secondary)
                }
            }
            if let issues = channels.issues {
                Divider()
                HStack {
                    Text("GitHub issues are public. Keep personal details out of your report.")
                        .foregroundStyle(.secondary)
                    Link("Open GitHub Issues", destination: issues).buttonStyle(.bordered)
                }
            }
            HStack {
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                if channels.address != nil {
                    Button("Open Email Draft") {
                        guard let url = channels.draft(topic, details: includeVersions ? versions : nil),
                              NSWorkspace.shared.open(url) else { mailFailed = true; return }
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(24)
        .frame(width: 470)
    }
}
