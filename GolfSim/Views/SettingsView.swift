import SwiftUI

struct SettingsView: View {
    @AppStorage(SettingsKey.targetSide) private var targetSide: TargetSide = .left
    @AppStorage(SettingsKey.shutter) private var shutter: ShutterSetting = .s2000
    @State private var selfTestResult: String?
    @State private var selfTestRunning = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Target is on the", selection: $targetSide) {
                        Text("Left of the screen").tag(TargetSide.left)
                        Text("Right of the screen").tag(TargetSide.right)
                    }
                } header: {
                    Text("Camera setup")
                } footer: {
                    Text("Left-handed, with the phone in front of you looking at your chest (face-on): the ball flies to the left of the screen. Put the ball in the right third of the picture.")
                }

                Section {
                    Picker("Shutter", selection: $shutter) {
                        ForEach(ShutterSetting.allCases) { setting in
                            Text(setting.label).tag(setting)
                        }
                    }
                } header: {
                    Text("Exposure")
                } footer: {
                    Text("A faster shutter means a sharper ball but needs more light. Start at 1/2000 s. If the picture flickers or looks very grainy, add light before going slower.")
                }

                Section {
                    Button(selfTestRunning ? "Running..." : "Run tracking self-test") { runSelfTest() }
                        .disabled(selfTestRunning)
                    if let selfTestResult {
                        Text(selfTestResult).font(.callout)
                    }
                } header: {
                    Text("Self-test")
                } footer: {
                    Text("Sends a computer-made 130 mph drive through the real tracker and flight model. Works in the Simulator too.")
                }

                Section("About the numbers") {
                    Text("Ball speed and launch angle come from the camera. Spin is assumed for each club, so carry and curve are estimates. Left and right direction arrives in a later phase.")
                        .font(.callout)
                }
            }
            .navigationTitle("Settings")
        }
    }

    private func runSelfTest() {
        selfTestRunning = true
        DispatchQueue.global(qos: .userInitiated).async {
            let text = SyntheticShot.runSelfTest()
            DispatchQueue.main.async {
                selfTestResult = text
                selfTestRunning = false
            }
        }
    }
}
