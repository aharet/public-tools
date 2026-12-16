# Pomodoro Timer for Mac

Pick one task and start a timer. The countdown disappears while you work. When time is up, you hear a chime and see a small reminder on the screen where your pointer is.

**[Download Pomodoro Timer for Mac](https://github.com/aharet/public-tools/releases/download/pomodoro-timer-v1.4.1/Pomodoro-Timer-Mac.zip)** · Version 1.4.1 · macOS 14 or later · Intel and Apple silicon

[Release notes and file verification](https://github.com/aharet/public-tools/releases/tag/pomodoro-timer-v1.4.1) · [Source code](Source/) · [MIT License](LICENSE)

## Install

1. Click **Download Pomodoro Timer for Mac** above. The download includes the ready-to-use app.
2. Unzip it and drag Pomodoro Timer into Applications.
3. Open the app and click the timer icon in the menu bar.

**First time opening the app** · This is a personal project. Apple hasn't notarized this download, so macOS may block it because it can't verify the developer. Only continue if you trust the source and are sure the file hasn't been altered. [Apple's guide to opening Mac apps safely](https://support.apple.com/en-us/102445) explains the warning and the one-time “Open Anyway” option in System Settings under Privacy & Security. If macOS reports malware or damage, stop and discard the download.

## Use the timer

- Choose **15 min** or **25 min** and click **Start focus**. The gear lets you set a different default duration or preview chimes.
- For an interruption, reopen the timer, hover over the digits and click **Pause**. Click **Play** to resume.
- When the reminder appears, choose **10 min**, **15 min** or **30 min** to start a break. You can also dismiss it.

## Build from source

On a Mac with the Xcode Command Line Tools installed, open Terminal in the folder containing [the build script](build.sh) and run

```sh
bash build.sh ./build
```

The script builds Pomodoro Timer locally for both Intel and Apple silicon. It leaves existing builds untouched. Use a fresh output folder for another build. The default build requires no paid Apple account and sends nothing to Apple for notarization.
