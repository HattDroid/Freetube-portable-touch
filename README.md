# FreeTube with portable mode and touch zoom

Unofficial builds of the latest FreeTube nightly with three added features:

- **Portable mode** (`patches/portable-mode.patch`): keeps all data in a `data` folder next to the app when there is a `portable.txt` file
- **Touch zoom** (`patches/touch-zoom.patch`): pinch to zoom in full screen
- **Updater** (`patches/updater-button.patch`): a button in the top bar that updates a portable folder to the latest build and keeps your data. A red dot shows when there is a new build. It uses `update-freetube.bat` on Windows and `update-freetube.sh` on Linux, which also work without the button

Downloads: https://hattdroid.github.io/Freetube-portable-touch/

A new version is built every day, if FreeTube or the patches changed.

Not affiliated with the [FreeTube](https://github.com/FreeTubeApp/FreeTube) team. Licensed under AGPL-3.0, like FreeTube.
