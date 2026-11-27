#!/usr/bin/env bash
# Puts every desktop (one per screen) on the slideshow wallpaper and makes
# sure its folder list contains the wallpapers directory. Each screen keeps
# its own wallpaper settings, so a screen Plasma has not seen before starts
# on the default image. Needs a running plasmashell. Idempotent.
set -euo pipefail

WALLPAPER_DIR="${WALLPAPER_DIR:-$HOME/wallpapers}/"
QDBUS="$(command -v qdbus6 || command -v qdbus-qt6 || command -v qdbus)"

"$QDBUS" org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "
var dir = '$WALLPAPER_DIR';
var report = [];
desktops().forEach(function (d) {
    if (d.wallpaperPlugin !== 'org.kde.slideshow') {
        d.wallpaperPlugin = 'org.kde.slideshow';
    }
    d.currentConfigGroup = ['Wallpaper', 'org.kde.slideshow', 'General'];
    var paths = String(d.readConfig('SlidePaths')).split(',').filter(function (p) {
        return p.length > 0;
    });
    if (paths.indexOf(dir) === -1) {
        paths.push(dir);
        d.writeConfig('SlidePaths', paths);
    }
    report.push('screen ' + d.screen + ': ' + paths.join(','));
});
print(report.join('\n'));
"
