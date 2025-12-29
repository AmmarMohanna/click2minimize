# Click2Minimize

<p align="center">
  <img src="assets/logo.png" alt="Click2Minimize Logo" width="128">
</p>

<p align="center">
  Minimize apps by clicking their Dock icon. Click again to restore.<br>
  Just like Windows and Linux.
</p>

---

**Author:** Ammar Mohanna  
**License:** MIT  
**Requires:** macOS 12.0+

## Installation

```bash
git clone https://github.com/AmmarMohanna/Click2Minimize.git
cd Click2Minimize
./build-swift.sh
cp -R Click2Minimize.app /Applications/
open /Applications/Click2Minimize.app
```

## Setup

1. Launch the app
2. Grant Accessibility permissions when prompted
3. Look for the **▼** icon in your menu bar

## Usage

| Action | Result |
|--------|--------|
| Click active app's Dock icon | Minimizes all windows |
| Click again | Restores all windows |

## Troubleshooting

If windows don't minimize:
1. Check Accessibility permissions in System Settings
2. Remove and re-add Click2Minimize in Accessibility list
3. Restart the app

## License

MIT License - see [LICENSE](LICENSE)
