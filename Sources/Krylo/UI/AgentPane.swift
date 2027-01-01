import SwiftUI

/// Claude Code: what it is doing, and its questions with the answers here.
struct AgentPane: View {
    @ObservedObject var agent: AgentBridge
    @Environment(\.krAccent) private var accent

    var body: some View {
        Group {
            if !agent.isInstalled {
                offer
            } else if let request = agent.request {
                question(request)
            } else {
                progress
            }
        }
        .animation(Theme.contentAnimation, value: agent.request)
        .animation(Theme.contentAnimation, value: agent.isInstalled)
    }

    private var offer: some View {
        VStack(spacing: 12) {
            Text(verbatim: "Claude Code")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
            Text(localized("Shows what Claude Code is doing and lets you answer its permission questions without going to the terminal. It adds a hook to ~/.claude/settings.json; the old file is kept beside it."))
                .font(.system(size: 13))
                .foregroundStyle(Look.text2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
            Button(localized("Connect")) { agent.install() }
                .buttonStyle(PillButtonStyle(prominent: true, height: 34))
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
        VStack(alignment: .leading, spacing: 11) {
            heading(request.project, waiting: true)
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: request.tool)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Look.text2)
                    Text(verbatim: request.summary)
                        .font(.system(size: 13.5, design: .monospaced))
                        .foregroundStyle(.white)
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .padding(13)
            }
            .frame(maxHeight: .infinity)
            .tile()
            HStack(spacing: 8) {
                Button(localized("Allow")) { agent.allow() }
                    .buttonStyle(PillButtonStyle(prominent: true, height: 34))
                if request.hasSuggestions {
                    Button(localized("Always Allow")) { agent.allow(always: true) }
                        .buttonStyle(PillButtonStyle(height: 34))
                }
                Button(localized("Decline")) { agent.deny() }
                    .buttonStyle(PillButtonStyle(height: 34))
                Spacer(minLength: 0)
                Button(localized("Answer in the Terminal")) { agent.handBack() }
                    .buttonStyle(PillButtonStyle(height: 34))
            }
        }
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 11) {
            heading(agent.project, waiting: false)
            VStack(alignment: .leading, spacing: 7) {
                if agent.log.isEmpty {
                    Text(localized("Connected. Give Claude Code a task and it will show up here."))
                        .font(.system(size: 13.5))
                        .foregroundStyle(Look.text2)
                }
                ForEach(agent.log) { entry in
                    let last = entry.id == agent.log.last?.id
                    Text(verbatim: entry.text)
                        .font(.system(size: 13.5, weight: last ? .semibold : .regular))
                        .foregroundStyle(last ? Color.white : Look.text2)
                        .lineLimit(1)
                }
            }
            .padding(13)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .tile()
            HStack {
                problem
                Spacer(minLength: 0)
                Button(localized("Disconnect")) { agent.uninstall() }
                    .buttonStyle(PillButtonStyle(height: 27))
            }
        }
    }

    private func heading(_ project: String, waiting: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(accent)
            Text(verbatim: "Claude Code")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
            if !project.isEmpty {
                Text(verbatim: project)
                    .font(.system(size: 13))
                    .foregroundStyle(Look.text2)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            Text(verbatim: waiting ? localized("Waits for your answer") : stateText)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(waiting ? accent : Look.text2)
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
