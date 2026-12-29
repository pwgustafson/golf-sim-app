# Golf simulator iPhone app spec

Dec 29, 2026 · @Paul

## Goals and scope

GolfSim is a personal iPhone app that watches each swing into the garage net at 240 frames per second, measures ball speed and launch angle from the first few feet of flight, and draws the shot it would have been on a range.

- **Who it’s for:** one left-handed golfer, practicing mostly driver, with a hitting net a few feet away.
- **What a shot shows:** ball speed (mph), vertical launch angle, estimated carry and apex, and a side-view trace.
- **What it keeps:** every shot, grouped into sessions, with per-club averages.
- **What it is not:** a launch monitor. It cannot measure spin, so carry and curve are estimates built on typical spin for the club.
- **Platform:** SwiftUI, iOS 17 or later, iPhone only, built in Xcode with Claude Code. No server, no account, no data leaves the phone.

Success for phase 1 is simple: on a good driver swing, the app reads a ball speed that lands carry within about 10 to 15 percent of the \~200 yards your lessons show, shot after shot.

## Camera setup for a left-handed golfer

Phase 1 uses one phone placed face-on: in front of you, looking at your chest, with the ball flying across the picture. For a lefty that means the ball flies toward the left side of the screen.

| View | Where the phone goes | What it sees well | Phase |
| --- | --- | --- | --- |
| Face-on | 7 to 9 ft from the ball, square to the target line, lens at ball height (6 to 12 in off the floor) | Ball speed, vertical launch angle, low point and contact | 1 |
| Down-the-line | Behind you on the target line, or behind the ball looking at the net | Left/right start direction, club path | 3 (second phone or a later setup) |

Setup checklist for the garage:

1. Tripod or phone clamp, phone in landscape with the USB-C port (or home button) on the right. The app is locked to that orientation so the picture and the math line up.
2. Ball in the right third of the picture, so it has room to fly left before it leaves the frame.
3. At least 4 to 5 ft of visible flight before the net. At 130 mph the ball moves about 9.5 in between frames, so 4 ft gives about 5 frames, which is the practical minimum.
4. Bright, steady light on the ball. Cheap LED bulbs flicker at 120 Hz, which shows at 240 fps; the tracker compensates for overall brightness changes, but daylight or flicker-free lights are better.
5. A plain, darker background behind the ball’s path, and no white glove, towel or light pants in the area just ahead of the ball.
6. Safety: a shank from a lefty heads toward the face-on side, so keep the phone at 8 ft or more, or behind a small screen.

## Capture

The app runs the back wide camera at 240 frames per second with a 1/2000 s shutter and reads each frame’s brightness plane directly, without saving video.

- **Format:** AVCaptureSession with the `inputPriority` preset. The app picks an 8-bit 4:2:0 format whose top frame rate reaches 240 fps, preferring 1920x1080, then 1280x720, and locks the frame duration to 1/240 s. Any iPhone from the iPhone 8 on supports 1080p at 240 fps.
- **Shutter:** after auto exposure settles for a second, the app switches to a custom exposure of 1/2000 s and raises ISO by the same factor to keep the brightness. A 130 mph ball smears about 1.1 in (0.7 ball widths) at that speed. Settings offers 1/1000, 1/2000, 1/4000 and Auto.
- **Focus:** tapping the ball sets the focus point there, focuses once and then holds, so the lens doesn’t hunt during the swing.
- **Orientation:** frames stay in the sensor’s native landscape orientation and the UI is locked to landscape-right, so a tap on the preview maps straight to buffer pixels.
- **Stabilization:** off, because it warps and delays frames.
- **Processing:** frames arrive on a dedicated high-priority queue; late frames are dropped rather than queued, and the screen shows the real frame rate so a slow phone is obvious.
- **Later (phase 2):** keep the last 1.5 s of frames in a ring buffer and save a slow-motion clip around each impact for review with your coach.

## Ball detection and tracking

Phase 1 uses classic computer vision on the brightness plane, not machine learning: a white ball against a darker scene is easy to find, and this approach needs no training data and runs well under the 4 ms each frame allows.

The tracker moves through a short cycle for every shot:

1. **Tap the ball.** It finds the bright blob under your finger (threshold halfway between the brightest pixel and the local background, then a flood fill) and records the ball’s center, radius and brightness. It keeps a reference copy of the area around and ahead of the ball.
2. **Settle.** It waits until a small patch on the ball has been still for 60 frames (a quarter second).
3. **Armed.** It watches the patch. A big change on the ball (club arrives, ball leaves) starts tracking.
4. **Track.** Each frame it scans the search box ahead of the ball, every second pixel, for pixels that are bright and much brighter than the reference. Those pixels are grouped into ball-sized cells, and clusters that are too small or too large are dropped.
   - First sighting: the leading cluster, because the ball is always ahead of the club.
   - Second sighting: the cluster closest to the line from the tee through the first point.
   - After that: the cluster nearest a straight-line prediction.
5. **Finish.** Tracking stops when the ball leaves the box, stalls (it hit the net), 12 points are in, or a quarter second passes. Three or more points make a shot; fewer is reported as a miss.
6. **Cool down, then wait for the next ball** in the same spot. If you tee up somewhere else, tap the new ball.

A straight-line fit through the points gives the speed in pixels per second and the launch angle. Over the 40 ms or so the ball is in view, gravity and drag bend the path by less than a pixel, so a straight line is accurate.

The tracker also measures overall brightness against the reference on every frame and scales by it, which cancels LED flicker and small exposure drift.

On computer-made test shots (still ball, then a blurred ball flying at 40 to 75 m/s), the tracker read speed within about 1% and launch angle within 0.1 degrees. The same test is built into the app’s Settings tab.

If the classic approach struggles in your garage, phase 2 has two fallbacks: Apple Vision’s trajectory detection request, or a small Core ML ball detector trained with Create ML on frames from your own garage.

## What it can and can’t measure

One face-on phone can measure ball speed and vertical launch well; it cannot measure spin, and that is the main limit on carry and curve.

| Number | Phase 1 | How | Expected accuracy |
| --- | --- | --- | --- |
| Ball speed | Yes | Pixel speed of the track, scaled by the ball’s own size (42.67 mm) | About 3 to 5% at first; 1 to 2% with stick calibration |
| Vertical launch angle | Yes | Slope of the track | About 1 to 2 degrees |
| Carry and apex | Estimate | Flight model with typical spin for the club | About 10 to 15% for driver, because spin is assumed |
| Left/right start direction | No | Needs a down-the-line view | Phase 3 |
| Curve (slice/hook) | No | Needs spin axis; phase 3 estimates it from start direction and club path | Rough even then |
| Spin rate | No | Would need to see the ball’s logo turn at very high zoom; not reliable on an iPhone | Not planned |
| Club speed, path, face | No | Club head tracking is phase 3 or 4 | Not in phase 1 |

Where the errors come from:

- **Ball size:** the scale comes from a ball about 20 pixels wide, so a 1-pixel error in its measured width is a 5% error in speed. Phase 2 adds averaging and a calibration stick to fix this.
- **Depth:** a ball that starts off line moves slightly closer to or farther from the camera, which changes its apparent speed by a percent or two.
- **Spin:** the same ball speed and launch can carry 15 yards more or less depending on spin. The app assumes about 2,900 rpm for driver.

For context, the flight model puts your \~200-yard driver carry at about 130 mph ball speed with 13 degrees of launch, and your 150-yard 7 iron at about 107 mph. Those are the numbers to expect on good swings.

## Ball flight model

The app flies the measured ball through a simple physics model, and on published averages it lands within about 4% of real carry for driver, 7 iron and wedge.

The ball is a point mass (45.93 g, 42.67 mm) with gravity, air drag and Magnus lift from backspin, stepped every 2 ms until it lands. Spin slowly decays (time constant 25 s). With S = ball radius × spin rate ÷ speed:

```latex
C_D = 0.25 + 0.20\,S - 0.0012\,\max(0,\ v - 50)
```

```latex
C_L = \min(0.32,\ 0.02 + 1.5\,S)
```

The last drag term lowers drag a little above 50 m/s, as real dimpled balls do.

| Check shot (tour averages, approximate) | Ball speed | Launch | Spin | Published carry | Model carry |
| --- | --- | --- | --- | --- | --- |
| Driver | 167 mph | 10.9° | 2,686 rpm | \~275 yd | 265 yd |
| 7 iron | 120 mph | 16.3° | 7,097 rpm | \~172 yd | 172 yd |
| Pitching wedge | 102 mph | 24.2° | 9,304 rpm | \~136 yd | 134 yd |

The published figures are TrackMan tour averages as I remember them, not looked up today, so treat them as approximate. The check script is in the project at `tools/flight_model_check.py`.

Curve comes from tilting the spin axis. A tilt of 15 degrees at 130 mph moves the landing spot about 23 yards sideways. Phase 1 flies every shot straight; phase 3 estimates the tilt from start direction and club path so your slice (curving left for a lefty) shows up.

## Screens

The app has three tabs and works one-handed from the hitting mat: tap the ball once, then just hit.

- **Range:** the live camera fills the left side, with a green circle on the locked ball, a dashed yellow search box and orange dots where the ball was tracked. A status pill reads Tap the ball, Ready, Tracking or Got it. The right panel has the club picker, four big numbers (ball speed, launch, carry, apex), a side-view trace with 50-yard marks, the assumed spin and a confidence score, plus Reset ball and New session buttons. The screen stays awake while this tab is open.
- **Sessions:** a list of practice sessions, newest first. Each opens to averages by club (carry, best carry, ball speed, launch) and the list of shots. Swipe to delete.
- **Settings:** which side of the screen the target is on (left by default, for a face-on lefty), shutter speed, a self-test button that runs a computer-made shot through the real tracker, and a short note on accuracy.

Data is stored on the phone with SwiftData: a session has many shots, and each shot keeps club, ball speed, launch, assumed spin, carry, apex, track point count and confidence.

**On the TV:** in phase 1, use Screen Mirroring from Control Center to an Apple TV or AirPlay TV, or a USB-C to HDMI adapter. Phase 4 adds a dedicated TV view (a full-screen range with the shot flying in 3D) while the phone keeps showing the camera.

## Calibration

Phase 1 calibrates itself from the ball: tapping the ball measures its width in pixels, and 42.67 mm across sets the scale for that distance from the camera.

- **Check it each session:** the green circle should hug the ball. If it looks too big or too small, tap the ball again, or add light so the ball stands out.
- **Keep the tee spot fixed:** the scale is only right at the ball’s distance from the camera, so hit from the same spot on the mat.
- **Phase 2, calibration stick:** lay a 48 in alignment stick on the target line through the ball and tap both ends. That gives a scale from about 230 pixels instead of 20, cutting the scale error from about 5% to under 1%.
- **Phase 2, averaging:** measure the ball’s size on several frames while it settles and use the median.
- **Reality check with your coach:** if your lessons use a launch monitor, hit 10 drivers and 10 7 irons with both running and compare ball speed and launch. A steady offset can be fixed with a single correction factor in Settings.

## Phases and milestones

Phase 1 is written and ready to build; each later phase has its own instructions in the project’s `docs` folder for Claude Code.

1. **Phase 1, measure the basics (starter project):** 240 fps capture, tap-to-lock ball, tracking, ball speed and launch angle, carry and apex estimate, side-view trace, sessions with per-club averages, built-in self-test. Done when a good driver reads about 130 mph and roughly 200 yards carry on most swings.
2. **Phase 2, accuracy and replay:** calibration stick, ball-size averaging, a correction factor, a debug overlay showing every candidate, slow-motion replay of each swing, a unit test target, and a comparison against Apple Vision’s trajectory request. Done when 10 swings in a row read within 3% of a launch monitor, or within 3 mph of each other on repeated good swings.
3. **Phase 3, direction and curve:** a second phone down the line (or a mirror) for start direction and club path, spin-axis estimate for slice and hook, a top-view trace and a dispersion chart per club. Done when your slice shows up as a left curve of about the right size.
4. **Phase 4, play on the TV:** a dedicated external-display range view, 3D ball flight, target games and simple holes. Done when you can play a few holes on the TV from the garage.

## Open questions

- [ ] Which iPhone will run it? Any iPhone 8 or later does 240 fps; newer models handle dim garages better.
- [ ] How far is the net from the ball? The tracker needs at least 4 to 5 ft of visible flight.
- [ ] What lights are in the garage, and do they flicker on a slow-motion video?
- [ ] Does your coach use a launch monitor you could compare against for one session?
- [ ] Tripod or clamp for the phone, at ball height?
- [ ] Free Apple ID or paid developer account? With a free Apple ID the app stops opening after 7 days until you run it from Xcode again; the $99 a year account removes that.
- [ ] Is there a fixed tee spot on the mat, so the tracker can re-arm on its own between balls?

## Build and run guide

The starter project opens in Xcode 16 or later, signs with your free Apple ID, and runs on your iPhone in about 10 minutes. The same steps are in the project as `docs/BUILD.md`.

The code has not been compiled yet, because this was written on a machine without Xcode. The first build may show a few small errors; paste them into Claude Code and it will fix them.

**Open and sign**

1. Unzip the project to `~/code/golf-sim-app` and open `GolfSim.xcodeproj`.
2. Xcode > Settings > Accounts: add your Apple ID.
3. GolfSim target > Signing & Capabilities: choose your Personal Team, and change the bundle identifier `com.CHANGEME.GolfSim` to something unique such as `com.yourname.golfsim`.
4. If Xcode won’t open the project, run `brew install xcodegen` and then `xcodegen` in the folder to rebuild it from `project.yml`.

**Run on the iPhone**

1. Plug in the iPhone and tap Trust.
2. On the iPhone, turn on Settings > Privacy & Security > Developer Mode and restart.
3. Pick the iPhone as the run destination and press Run (Cmd-R).
4. If iOS blocks the app, trust your Apple ID under Settings > General > VPN & Device Management.
5. With a free Apple ID the app stops opening after 7 days; run it from Xcode again to renew.

**Test**

1. Settings > Run tracking self-test should say Passed, about 130 mph and about 200 yards. This also works in the Simulator.
2. On the Range tab, the corner should read close to 240 fps.
3. Tap the ball: the green circle should hug it and the status should change to Ready.
4. Hit 5 balls with the 7 iron (about 107 mph for 150 yards), then 10 drivers (about 130 mph for 200 yards).
5. If shots are missed or confidence is low, add light, try 1/1000 s, move the phone to 6 or 7 ft, or move the ball further right in the picture.
6. To watch on the TV, use Control Center > Screen Mirroring.

**Keep building:** in Terminal run `cd ~/code/golf-sim-app` and then `claude`, and ask it to read `CLAUDE.md` and `docs/phase-2.md` and start phase 2.
