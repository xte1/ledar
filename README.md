# Vision Spatial iOS

A visionOS-inspired spatial interface for iPhone (iOS 17+), using only Apple frameworks.

## Build with GitHub Actions

1. Create an empty repository on GitHub.
2. From this folder (it must be the repository root):

       git init -b main
       git add .
       git commit -m "Initial spatial app"
       git remote add origin https://github.com/YOUR_NAME/YOUR_REPO.git
       git push -u origin main

3. Open the **Actions** tab and wait for **Build IPA** to finish.
4. Open the run and download **VisionSpatialiOS-unsigned** under **Artifacts**.
5. Unzip it to get the `.ipa`. Sign it before installing (for example with
   Sideloadly or AltStore), or add the signing secrets listed at the top of
   `.github/workflows/build-ipa.yml`.

## Build locally (Mac)

    brew install xcodegen
    xcodegen generate
    open VisionSpatialiOS.xcodeproj

## Hand control

Hold the phone in one hand and show your other hand to the back camera.

- A ring follows your fingers.
- Touch thumb to index finger and release to tap.
- Pinch and move to drag a window (by its title bar), a slider or the 3D object, or to scroll.
- Or rest on a button for about a second to press it.
- Tune Pointer reach and Pinch sensitivity in Control Center.
- Text fields open the in-app keyboard (Arabic, English, symbols), usable by hand.

## Apps

Native: Calculator, Photos, Maps, Draw, Clock, Calendar, XO, Notes, 3D Stage, Media (visual only).

## Web apps

Browser and YouTube are web views of the websites, not the Safari or YouTube apps.

## Notes

- Motion parallax and the camera need a real device. The Simulator shows fallbacks.
- Media playback is simulated: no audio files are included.
- Settings reset on relaunch. Notes are saved.


## Window system update (2.2)

- Resize any app window using the grip in its lower-right corner.
- Use the maximize control in the title bar to expand or restore a window.
- Drag a window by its title bar. Window positions and sizes are saved on-device and restored after rotation or relaunch.
- Open multiple apps from the dock or launcher. Open windows remain visible together; tap a window to bring it to the front.
- Minimize hides only the selected window; the dock can restore it.
- Web playback is configured for inline video and disables WebKit Picture-in-Picture playback where supported.

Note: YouTube controls and fullscreen behavior are still governed partly by YouTube's website and WebKit. This update disables the native PiP playback path and requests inline playback, but cannot guarantee identical fullscreen behavior for every YouTube video or account.
