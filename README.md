# Mandarin Browser

Mandarin Browser is a small browser for macOS, built with Swift, AppKit, and WebKit. It has tabs, a start page, session history with recently closed tabs, and an integrated file picker.

## Run

Requires macOS 14 or later and the Xcode Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/itbert/mandarin-private-browser.git
cd mandarin-private-browser
./run.sh
```

Use `./run.sh https://example.com` to open a specific page at launch. Use `./run.sh --no-hotkeys` to run without the global shortcut listener.

## Controls

| Shortcut | Action |
| --- | --- |
| ⌃⇧⌘M | Open the browser or bring it to the front |
| ⌃⇧⌘X | Close the browser and keep the shortcut listener running |
| Control+C in the launch terminal | Stop both the browser and the listener |
| ⌘L | Focus the address field |
| ⌘T / ⌘W | Open or close a tab |
| ⌘⇧T | Reopen the most recently closed tab |
| ⌘A / ⌘C / ⌘V | Select all, copy, or paste in the focused field or page |

The stacked rectangles show the window on all macOS desktops (Spaces). The pin keeps it above ordinary windows.

WebKit stores persistent cookies and site data in a local browser profile shared by all tabs. The history shown in the browser is cleared on exit. Window capture behavior depends on macOS and the recording application. Do not rely on it to keep sensitive information out of a recording.

## License

The [Mandarin Limited Use License](LICENSE) permits only noncommercial personal, educational, and research use. The author opposes malicious use, including fraud, unauthorized access, and evasion of monitoring where it is required or agreed to.
