# Sony RX100 II Wi-Fi webcam
Use a Sony DSC-RX100M2 as a webcam over its Wi-Fi remote connection.

## Mac · macOS 14 or later

**[Download Sony Webcam for Mac](https://github.com/Sanokei/sony-RX100M2-webcam/releases/download/mac-v0.1.0-beta.1/SonyWebcam-Mac.dmg)** · [Prerelease notes](https://github.com/Sanokei/sony-RX100M2-webcam/releases/tag/mac-v0.1.0-beta.1)

The Mac app runs on Apple silicon (including MacBook Neo) and Intel. No Terminal, Python or Homebrew required.

### Set up once while online

1. Open the disk image and drag **Sony Webcam** to **Applications**. Eject the disk image.
2. Install [OBS Studio](https://obsproject.com/download) (30 or newer). Choose **Apple Silicon** on the Neo. Open OBS from Applications, allow its camera extension in System Settings and restart OBS if prompted. In OBS, click **Start Virtual Camera**, then **Stop Virtual Camera** and quit OBS. [OBS extension help](https://obsproject.com/kb/virtual-camera-troubleshooting)
3. Open **Sony Webcam** from Applications. This prerelease is ad-hoc signed and has no Apple notarization. If macOS cannot verify the developer and you trust the download, use **System Settings → Privacy & Security → Open Anyway** for Sony Webcam after attempting to open it. [Apple's guide](https://support.apple.com/en-us/102445)

### Use it

1. Start **Ctrl with Smartphone** on the RX100 II. Join the Wi-Fi network displayed on the camera, using the password it shows.
2. Open **Sony Webcam** and allow **Local Network** access. It connects automatically. When the preview says **Live**, select **OBS Virtual Camera** in Zoom, FaceTime, your browser or another video app. Choose your microphone separately.
3. Keep Sony Webcam open or minimized. Click **Stop** or quit to finish.

**For online calls**, use a second internet connection such as USB tethering or Ethernet. The camera takes the Mac's Wi-Fi connection. Check that your call still has internet after joining the camera network.

If the app keeps waiting, check **System Settings → Privacy & Security → Local Network**, confirm you are on the Sony Wi-Fi and disconnect any other camera remote app. The bridge expects the camera at `10.0.0.1`. If the preview works but the webcam is unavailable, click **Set Up** and check the OBS extension. Leave OBS closed while this app uses its virtual camera. Restart the video app if its camera list is stale.

The Mac app center-crops and scales the live view to 1280 × 720. It repeats frames up to 30 fps when needed. Detail and motion depend on the camera's Wi-Fi feed. This prerelease still needs testing with a physical RX100 II and the OBS extension.

### Build on a Mac (optional)

With Xcode command line tools installed, run `bash macOS/build.sh` to build `dist/SonyWebcam-Mac.dmg`. The [Mac workflow](.github/workflows/macos.yml) runs the synthetic video tests and checks the universal binary, bundle signature and disk image.

## Windows

### Use the Windows release zip
1. Unzip `SonyWebcam.zip` anywhere.
2. Double-click `Install_Driver.bat` once and accept the administrator prompt. This registers the "Unity Video Capture" virtual camera.
3. On the camera, start its Wi-Fi remote control, then join the camera's network from your PC.
4. Double-click `Start_Sony_Webcam.bat`, then pick **Unity Video Capture** as the camera in Zoom, Discord, OBS, your browser, etc.

`Uninstall_Driver.bat` removes the driver.

No Python or other software is needed. If OBS is already installed, the app falls back to its virtual camera when the driver isn't registered.

### Build the Windows release zip
```
pip install pyinstaller numpy opencv-python pyvirtualcam
Build_Release.bat
```
This produces `release\SonyWebcam.zip`.

### Run from source on Windows
```
python sony_webcam.py
```

See [THIRD_PARTY.md](THIRD_PARTY.md) for bundled components.
