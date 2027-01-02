import SwiftUI

/// The script, scrolling under the camera.
///
/// Two states rather than two tabs: the script is pasted in once and read many
/// times, so reading is what the tab opens onto and editing is a step aside.
struct TeleprompterPane: View {
    @ObservedObject var prompter: TeleprompterStore
    /// Whether the panel holds the keyboard, so the editor can follow it.
    @Binding var wantsKeyboard: Bool

    @State private var editing = false
    /// First press on the bin arms it; a second one within a moment clears.
    /// A script lost to a stray click mid-recording is not something to undo
    /// with the camera running.
    @State private var clearArmed = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            heading
            if editing || prompter.script.isEmpty {
                editor
            } else {
                reader
                    .tile(18)
            }
            controls
        }
        .padding(.top, 2)
        .onChange(of: wantsKeyboard) { _, wants in
            focused = wants && editing
            // The keyboard going elsewhere means attention went with it — but
            // not on an empty script, where the editor is the only thing this
            // tab can show. Saying it is not being edited would be untrue, and
            // the first character typed would then hand the pane to the reader
            // in mid-word.
            if !wants, !prompter.script.isEmpty { editing = false }
        }
        // Arriving puts the script back at the top. A take starts at the
        // beginning, and mid-take nobody is switching tabs — so the only way
        // to arrive on a script left halfway is to have finished with it, and
        // the one thing that must not happen then is opening onto the blank
        // space past the last line with no way to tell why it is blank.
        .onAppear {
            prompter.rewind()
            // An empty script has nothing to read, so the tab opens into the
            // editor — and an editor the keyboard never reaches is a field
            // that cannot be typed or pasted into at all (#53). The one button
            // that would hand it over is the ✎, and it is on the other branch
            // of these controls; the panel does not offer it on arrival either,
            // because reading a script is not typing (`Tab.needsKeyboard`).
            //
            // So this state asks the way the ✎ asks. Hovering onto an empty
            // teleprompter does take the keyboard from the window underneath,
            // and that is the trade `PanelState.select` already names: showing
            // a field one cannot type into is worse than briefly dimming the
            // caret below. It happens once — a script that exists is read, not
            // written, and this branch is never taken again.
            //
            // The focus itself is asked for a pass later, the way the notes do:
            // this fires while the pane is still being put on screen, and a
            // focus requested from a field that is not yet in a key window is
            // dropped rather than queued. Arriving through the rail happened
            // to survive that; arriving by reopening the panel on this tab did
            // not, and the editor came back with its placeholder, its caret
            // gone, and no way to click one into it.
            guard prompter.script.isEmpty else { return }
            editing = true
            wantsKeyboard = true
            DispatchQueue.main.async { focused = true }
        }
        .onDisappear { prompter.suspend() }
    }

    // MARK: - Reading

    /// The line being read sits in the middle of the window, not at the top:
    /// what is coming is as much of the job as what is here, and a reader with
    /// nothing below the current line has nowhere to look ahead to.
    private var reader: some View {
        GeometryReader { outer in
            ScrollView(.vertical, showsIndicators: false) {
                Text(prompter.script)
                    .font(.system(size: prompter.fontSize, weight: .medium, design: .rounded))
                    .foregroundStyle(.white)
                    .lineSpacing(prompter.fontSize * 0.34)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 26)
                    // Half a window of blank above and below, so the first line
                    // starts at the reading mark and the last one can reach it.
                    .padding(.top, outer.size.height / 2)
                    .padding(.bottom, outer.size.height / 2)
                    .background(
                        GeometryReader { inner in
                            Color.clear.onAppear {
                                prompter.contentHeight = inner.size.height
                                prompter.viewportHeight = outer.size.height
                            }
                            .onChange(of: inner.size.height) { _, height in
                                prompter.contentHeight = height
                            }
                        }
                    )
                    .offset(y: -prompter.offset)
            }
            // Placed by hand or by the clock through one number, which the
            // scroll view's own position would fight.
            .scrollDisabled(true)
            .overlay(WheelCatcher { prompter.scroll(by: $0) })
            .mask(fadeMask)
            .onAppear { prompter.viewportHeight = outer.size.height }
            .onChange(of: outer.size.height) { _, height in prompter.viewportHeight = height }
        }
    }

    /// Where the eye rests, and the only thing that says so.
    ///
    /// There was a tick in the margin here as well, marking the line to read.
    /// It went: the first person to see it asked what it was, which is the
    /// whole verdict on a mark whose entire job is being understood without
    /// explanation. The fade already does that job — the band in the middle is
    /// the only fully lit text on screen, so the eye coming back from the lens
    /// lands on it without being pointed at anything.
    ///
    /// Text does not end at an edge, it dissolves into one — a hard cut reads
    /// as the script being clipped rather than continuing.
    ///
    /// A mask rather than black painted over the edges: over a coloured panel
    /// background, painted black showed as two dark bands. Masked, the text
    /// itself turns transparent and whatever is behind it shows through.
    private var fadeMask: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                .frame(height: 34)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 34)
        }
    }

    // MARK: - Editing

    /// Room between the text and the rounded rectangle it sits in. The editor
    /// has none of its own: its first line goes flush against its top-left
    /// corner, five points of line fragment padding aside, and a script
    /// pressed into the corner of a box reads as a mistake before it reads as
    /// text. Seven plus those five puts the first character at 26 from the
    /// pane's edge — the same column the reader puts it in.
    private enum EditorInset {
        static let horizontal: CGFloat = 7
        static let vertical: CGFloat = 10
    }

    private var editor: some View {
        TextEditor(text: $prompter.script)
            .font(.system(size: 14, design: .rounded))
            .scrollContentBackground(.hidden)
            .foregroundStyle(.white)
            .focused($focused)
            // Inside the surface, so the box keeps its size and the text moves
            // in from its edges.
            .padding(.horizontal, EditorInset.horizontal)
            .padding(.vertical, EditorInset.vertical)
            .tile(18)
            .overlay(alignment: .topLeading) {
                if prompter.script.isEmpty {
                    // Offsets match where the editor actually puts its first
                    // line, not where the rounded rectangle starts: 14 is the
                    // padding around the box, then the inset above, then the
                    // text container's own 5 pt of line fragment padding.
                    // Getting this wrong parks the caret above and left of the
                    // placeholder it is supposed to stand in front of.
                    Text("Paste the script here")
                        .font(.system(size: 14, design: .rounded))
                        .foregroundStyle(Theme.tertiary)
                        .padding(.leading, EditorInset.horizontal + 5)
                        .padding(.top, EditorInset.vertical)
                        .allowsHitTesting(false)
                }
            }
    }

    // MARK: - Controls

    private var controls: some View {
        HStack(spacing: 8) {
            if editing || prompter.script.isEmpty {
                if !prompter.script.isEmpty {
                    Button(localized("Clear")) { clearScript() }
                        .buttonStyle(PillButtonStyle(height: 34))
                }
                Spacer()
                Button(localized("Done")) {
                    editing = false
                    wantsKeyboard = false
                }
                .buttonStyle(PillButtonStyle(prominent: true, height: 34))
                .disabled(prompter.script.isEmpty)
            } else {
                Button { prompter.rewind() } label: { Image(systemName: "backward.end.fill") }
                    .buttonStyle(PillButtonStyle(height: 34, round: true))
                    .help(localized("To the Beginning"))
                Button { prompter.toggle() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: prompter.isRunning ? "pause.fill" : "play.fill")
                        Text(prompter.isRunning ? localized("Pause") : localized("Start"))
                    }
                }
                .buttonStyle(PillButtonStyle(prominent: true, height: 34))
                Spacer()
                Button { prompter.speed = max(0.3, prompter.speed - 0.1) } label: { Image(systemName: "minus") }
                    .buttonStyle(PillButtonStyle(height: 34, round: true))
                    .help(localized("Slower"))
                Text(verbatim: String(format: "%.1f×", prompter.speed))
                    .font(.system(size: 14, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .frame(width: 40)
                Button { prompter.speed = min(3, prompter.speed + 0.1) } label: { Image(systemName: "plus") }
                    .buttonStyle(PillButtonStyle(height: 34, round: true))
                    .help(localized("Faster"))
                Button { prompter.fontSize = max(18, prompter.fontSize - 2) } label: {
                    Image(systemName: "textformat.size.smaller")
                }
                .buttonStyle(PillButtonStyle(height: 34, round: true))
                .help(localized("Smaller Text"))
                Button { prompter.fontSize = min(64, prompter.fontSize + 2) } label: {
                    Image(systemName: "textformat.size.larger")
                }
                .buttonStyle(PillButtonStyle(height: 34, round: true))
                .help(localized("Larger Text"))
            }
        }
        .padding(.top, 10)
    }

    private var heading: some View {
        HStack(spacing: 8) {
            Text(localized("My Script"))
                .font(.system(size: 15.5, weight: .bold))
                .foregroundStyle(.white)
            Spacer()
            if !editing, !prompter.script.isEmpty {
                Button {
                    if clearArmed { clearScript() } else { armClear() }
                } label: {
                    Image(systemName: "trash").foregroundStyle(clearArmed ? Color.red : .white)
                }
                .buttonStyle(PillButtonStyle(height: 30, round: true))
                .help(clearArmed ? localized("Click again to clear") : localized("Clear Script"))
                .animation(Theme.contentAnimation, value: clearArmed)
                Button {
                    prompter.pause()
                    editing = true
                    wantsKeyboard = true
                } label: {
                    Image(systemName: "pencil")
                }
                .buttonStyle(PillButtonStyle(height: 30, round: true))
                .help(localized("Edit"))
            }
        }
        .frame(height: 32)
        .padding(.bottom, 8)
    }

    private func armClear() {
        clearArmed = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.5))
            clearArmed = false
        }
    }

    /// Empty, back at the top, and straight into the editor with the caret in
    /// it: clearing is almost always the step before pasting the next script.
    private func clearScript() {
        clearArmed = false
        prompter.rewind()
        prompter.script = ""
        editing = true
        wantsKeyboard = true
        DispatchQueue.main.async { focused = true }
    }
}

/// Hears the wheel and the trackpad over the text, momentum included.
private struct WheelCatcher: NSViewRepresentable {
    let turned: (CGFloat) -> Void

    func makeNSView(context: Context) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: Context) { view.turned = turned }

    final class Catcher: NSView {
        var turned: (CGFloat) -> Void = { _ in }

        override func scrollWheel(with event: NSEvent) {
            // A mouse wheel counts lines, a trackpad points.
            turned(-event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 16))
        }
    }
}
