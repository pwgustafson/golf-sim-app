# Build, run and test GolfSim

## 1. Open the project
1. Unzip `golf-sim-app.zip` to `~/code/golf-sim-app` on your Mac.
2. Open `GolfSim.xcodeproj` in **Xcode 16 or later** (the project uses Xcode 16's synced folders, so new files you or Claude Code add under `GolfSim/` are picked up automatically).
3. If Xcode refuses to open it: `brew install xcodegen`, then run `xcodegen` in this folder to regenerate the project from `project.yml`. Last resort: create a new iOS App project named GolfSim (SwiftUI, SwiftData) and drag the `GolfSim` folder in; copy the Info settings listed in `project.yml`.

## 2. Sign it with your free Apple ID
1. Xcode > Settings > Accounts > + > Apple ID, sign in.
2. Click the GolfSim project > GolfSim target > Signing & Capabilities.
3. Team: pick your "Personal Team".
4. Bundle Identifier: change `com.CHANGEME.GolfSim` to something unique, like `com.<yourname>.golfsim`.

## 3. Run it on your iPhone
1. Plug the iPhone into the Mac and tap Trust on the phone.
2. On the iPhone: Settings > Privacy & Security > Developer Mode > On, then restart.
3. In Xcode, pick your iPhone in the run destination menu at the top and press Run (Cmd-R).
4. The first time, the iPhone may block the app: Settings > General > VPN & Device Management > your Apple ID > Trust.
5. Allow camera access when asked.
6. With a free Apple ID the app stops opening after 7 days; run it from Xcode again to renew.

The Simulator has no camera, but Settings > Run tracking self-test works there.
From Terminal (or Claude Code) you can compile-check with:
`xcodebuild -project GolfSim.xcodeproj -scheme GolfSim -destination 'generic/platform=iOS Simulator' build`
(open the project in Xcode once first so the scheme exists).

## 4. Set up the garage
1. Tripod or clamp, phone in landscape with the USB-C port (or home button) on the right.
2. Face-on: phone 7 to 9 ft from the ball, square to the target line, lens at ball height. As a lefty you face the phone and the ball flies to the left of the screen.
3. Ball in the right third of the picture; at least 4 to 5 ft of visible flight before the net.
4. Bright, steady light; darker background behind the ball's path.

## 5. Test it
1. Settings > Run tracking self-test. Expect "Passed", about 130 mph and about 200 yd.
2. Range tab: the bottom-left corner should read close to 240 fps.
3. Tap the ball. A green circle should hug it, and the status should go to "Ready. Hit away".
4. Hit 5 balls with the 7 iron. A 150-yard 7 iron is about 107 mph of ball speed.
5. Hit 10 drivers. A 200-yard carry is about 130 mph at 13 degrees.
6. If shots are missed or confidence is low: add light, try 1/1000 s, move the phone closer (6 to 7 ft), or move the ball further right in the picture.
7. Watch on the TV: Control Center > Screen Mirroring > your Apple TV or AirPlay TV.

## 6. Keep building with Claude Code
`cd ~/code/golf-sim-app && claude`, then ask for the next phase, for example: "Read CLAUDE.md and docs/phase-2.md, then build the calibration stick feature."
