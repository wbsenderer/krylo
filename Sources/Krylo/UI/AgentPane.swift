import SwiftUI

/// Claude: the chats of every browser profile that are at work or have
/// answered, and Claude Code with its questions for those who use it.
struct AgentPane: View {
    @ObservedObject var agent: AgentBridge
    @ObservedObject var chats: ClaudeChats
    @ObservedObject private var config = ConfigStore.shared
    @State private var showsSetup = false
    @State private var showsProfiles = false
    @Environment(\.krAccent) private var accent

    private enum Page { case question, setup, profiles, chats, code, offer }

    private var page: Page {
        if agent.request != nil { return .question }
        if showsSetup || (config.claudeChats && !config.claudeMet) { return .setup }
        if config.claudeChats { return showsProfiles ? .profiles : .chats }
        return agent.isInstalled ? .code : .offer
    }

    var body: some View {
        Group {
            switch page {
            case .question: if let request = agent.request { question(request) }
            case .setup: ClaudeSetup(agent: agent, chats: chats) { showsSetup = false }
            case .profiles:
                ClaudeProfiles(agent: agent, chats: chats, add: { showsSetup = true }, done: { showsProfiles = false })
            case .chats: ChatList(agent: agent, chats: chats) { showsProfiles = true }
            case .code: progress
            case .offer: offer
            }
        }
        .animation(Theme.contentAnimation, value: page)
    }

    private var offer: some View {
        VStack(spacing: 12) {
            Text(localized("All Claude Chats in One Place"))
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
            Text(localized("Krylo shows which chats are at work in the browser and says when one has answered. It sees only the titles, never what is written inside."))
                .font(.system(size: 13))
                .foregroundStyle(Look.text2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
            HStack(spacing: 8) {
                Button(localized("Connect the Browser")) { chats.connect() }
                    .buttonStyle(PillButtonStyle(prominent: true, height: 34))
                Button(localized("Claude Code in Terminal")) { agent.install() }
                    .buttonStyle(PillButtonStyle(height: 34))
                    .help(localized("Shows what Claude Code is doing and lets you answer its permission questions without going to the terminal. It adds a hook to ~/.claude/settings.json; the old file is kept beside it."))
            }
            problem
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var problem: some View {
        if let text = agent.problem {
            Text(verbatim: text)
                .font(.system(size: 12.5))
                .foregroundStyle(Look.bad)
                .multilineTextAlignment(.center)
        }
    }

    private func question(_ request: AgentBridge.Request) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            heading(request.project, waiting: true)
            steps
            HStack(spacing: 7) {
                ScrollView(.horizontal, showsIndicators: false) {
                    Text(verbatim: request.summary.replacingOccurrences(of: "\n", with: " ⏎ "))
                        .font(.system(size: 13.5, design: .monospaced))
                        .foregroundStyle(.white)
                        .textSelection(.enabled)
                        .fixedSize()
                }
                .help(request.summary)
                Button(localized("No")) { agent.deny() }
                    .buttonStyle(PillButtonStyle(height: 32))
                if request.hasSuggestions {
                    Button(localized("Always")) { agent.allow(always: true) }
                        .buttonStyle(PillButtonStyle(height: 32))
                }
                Button(localized("Allow")) { agent.allow() }
                    .buttonStyle(PillButtonStyle(prominent: true, height: 32))
            }
            .padding(.horizontal, 13)
            .frame(height: 50)
            .tile(16)
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(accent, lineWidth: 2).allowsHitTesting(false))
            Button(localized("Answer in the Terminal")) { agent.handBack() }
                .buttonStyle(.plain)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Look.text2)
                .frame(maxWidth: .infinity)
        }
    }

    /// The last few steps, the newest large, rising from the bottom.
    private var steps: some View {
        VStack(spacing: 5) {
            Spacer(minLength: 0)
            if agent.log.isEmpty {
                Text(localized("The agent waits for a task"))
                    .font(.system(size: 13.5))
                    .foregroundStyle(Look.text2)
            }
            ForEach(agent.log.suffix(4)) { entry in
                let last = entry.id == agent.log.last?.id
                Text(verbatim: entry.text)
                    .font(.system(size: last ? 16.5 : 13.5, weight: last ? .bold : .regular))
                    .foregroundStyle(last ? Color.white : Look.text2)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tile(18)
        .animation(Theme.contentAnimation, value: agent.log)
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 10) {
            heading(agent.project, waiting: false)
            steps
            HStack {
                problem
                Spacer(minLength: 0)
                Button(localized("Disconnect")) { agent.uninstall() }
                    .buttonStyle(PillButtonStyle(height: 29))
                Button(localized("Connect the Browser")) { chats.connect() }
                    .buttonStyle(PillButtonStyle(height: 29))
            }
        }
    }

    private func heading(_ project: String, waiting: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: "Claude Code")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.white)
            Text(verbatim: waiting ? localized("Waits for your answer") : stateText)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(waiting ? accent : Look.text2)
            Spacer(minLength: 6)
            if !project.isEmpty {
                Text(localized("project %@", project))
                    .font(.system(size: 13))
                    .foregroundStyle(Look.text2)
                    .lineLimit(1)
            }
        }
    }

    private var stateText: String {
        switch agent.state {
        case .idle: localized("Quiet")
        case .working: localized("Working")
        case .asking: localized("Waits for your answer")
        case .finished: localized("Done")
        }
    }
}
