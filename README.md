# SyncStore

A one-tap IPA installer for jailbroken iOS 8–9 devices, powered by [AppSync Unified](https://github.com/akemin-dayo/AppSync).
Built and tested on an iPod touch 5th gen (armv7) running iOS 9.3.5.

- **Apps tab:** your installed apps with icons. Tap **+** to install an IPA from a file or a URL, tap an app to open or uninstall it.
- **File picker:** browse Downloads, Documents (Filza), Media or the whole filesystem; only folders and `.ipa` files are shown.
- **Open in SyncStore:** share an IPA from Safari, Mail or Filza and it asks to install.
- **Checks before installing:** shows the app's name, bundle ID and version, and warns if it needs a newer iOS.
- **Settings tab:** shows whether AppSync Unified and `unzip` are installed, refreshes the icon cache, clears temporary files.

## Requirements (on the device)

- A jailbreak with Cydia Substrate
- [AppSync Unified](https://cydia.akemi.ai/) (lets iOS accept unsigned/fakesigned apps)
- `unzip` (from Cydia)

## Building

You need [Theos](https://theos.dev) and the iOS 9.3 SDK from [theos/sdks](https://github.com/theos/sdks) in `~/theos/sdks/`.

Current Xcode can still build 32-bit apps with that SDK, with two fixes:

1. Remove the simulator architectures from the SDK's library stubs, or the linker treats them as simulator libraries:
   ```bash
   find ~/theos/sdks/iPhoneOS9.3.sdk -type f -name '*.tbd' -print0 | xargs -0 sed -i '' -E \
     's/archs:( +)\[ armv7, armv7s, arm64, i386, x86_64 \]/archs:\1[ armv7, armv7s, arm64 ]/'
   ```
2. Compile in ARM mode (`-marm`, already in the `Makefile`). The current linker drops the Thumb bit from armv7 entry points and method pointers, so Thumb code crashes at launch on iOS 9.

Then build and repackage for the device's old dpkg (1.14 needs `./`-prefixed paths and gzip):

```bash
make package FINALPACKAGE=1
./repack-legacy.sh
```

Install the resulting `packages/*-legacy.deb` with Filza, or over SSH with `dpkg -i`.

## How it works

SyncStore reads the IPA's `Info.plist` with `unzip`, stages the IPA in `/var/mobile/Media/PublicStaging`, then installs it through the private `LSApplicationWorkspace` API. AppSync Unified makes `installd` accept the unsigned app. The app lives in `/Applications` and is signed with the MobileInstallation entitlements in `entitlements.plist`.

Please don't use it for piracy.

## License

MIT. See [LICENSE](LICENSE).
