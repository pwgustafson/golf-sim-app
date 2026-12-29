# Phase 3: direction and curve

## Features
1. **Down-the-line view:** a second iPhone (or old iPhone) behind the golfer on the target line running the app in "DTL" mode, sending its read to the main phone over MultipeerConnectivity. It measures horizontal start angle from the ball's left/right motion and, later, club path from the club head track just before impact.
2. **Spin axis estimate:** D-plane approximation: spin axis tilt roughly proportional to face-to-path; start with tilt = k x (start direction - club path) and tune k against real shots.
3. **Top-view trace and dispersion:** per-club scatter of landing spots on a range diagram.
4. **Shot shape label:** straight, fade, draw, slice, hook (for a lefty, slice curves left).

## Done when
Your slice shows up as a left curve of about the right size, and start direction agrees with what you see in the net.
