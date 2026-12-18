# Videoer

A Swift application to add a webcam image and on-screen drawing which can be recorded in a demo video.

## Install as an app

```
scripts/build-app.sh
```

Builds a release `Videoer.app` (with icon), signs it with your Apple Development certificate if you have one, and installs it to `/Applications`. Open it from there, then right-click its Dock icon → Options → Keep in Dock.

On first use macOS asks for:
- **Camera**: when you turn on the webcam overlay.
- **Accessibility**: when you turn on Drawing Mode (System Settings → Privacy & Security → Accessibility).

Signing with a certificate keeps these permissions across rebuilds; with ad-hoc signing macOS asks again after each rebuild. Set `CODESIGN_IDENTITY` to choose a specific certificate.

`scripts/build-app.sh --no-install` builds `.build/Videoer.app` only. The icon is drawn by `scripts/make-icon.swift`.

## Development

```
swift build
swift run
```

When run with `swift run`, the Accessibility permission applies to your terminal app rather than Videoer.

## Using it

- **Webcam Overlay**: shows the camera in a floating window; drag the image to move it.
- **Drawing Mode**: hold Shift and drag to draw on any screen; release Shift to clear.
