// PROF OS Plasma 5.27 desktop layout — Windows 11-style taskbar.
// Full-width bottom bar: centered Start + pinned apps, system tray and clock on the right.
var bar = new Panel;
bar.location = "bottom";
bar.height = 48;
bar.alignment = "center";
bar.hiding = "none";

// The left spacer is fixed to the width of the right-hand cluster so the centered
// group (Start + pinned apps) sits on the true screen center, like Windows 11.
var balance = bar.addWidget("org.kde.plasma.panelspacer");
balance.currentConfigGroup = ["General"];
balance.writeConfig("expanding", "false");
balance.writeConfig("length", "176");

var leftFlex = bar.addWidget("org.kde.plasma.panelspacer");
leftFlex.currentConfigGroup = ["General"];
leftFlex.writeConfig("expanding", "true");

var start = bar.addWidget("org.profos.start");
start.currentConfigGroup = ["General"];
start.writeConfig("icon", "prof-os");

var tasks = bar.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", [
  "applications:org.kde.dolphin.desktop",
  "applications:firefox.desktop",
  "applications:org.kde.konsole.desktop",
  "applications:com.microsoft.VSCode.desktop",
  "applications:org.kde.kate.desktop",
  "applications:systemsettings.desktop"
].join(","));
tasks.writeConfig("iconSpacing", "1");
tasks.writeConfig("indicateAudioStreams", "true");
tasks.writeConfig("showOnlyCurrentDesktop", "false");

var rightFlex = bar.addWidget("org.kde.plasma.panelspacer");
rightFlex.currentConfigGroup = ["General"];
rightFlex.writeConfig("expanding", "true");

var trayApplet = bar.addWidget("org.kde.plasma.systemtray");
try {
  var trayId = trayApplet.readConfig("SystrayContainmentId");
  if (trayId) {
    var tray = desktopById(trayId);
    tray.currentConfigGroup = ["General"];
    tray.writeConfig("shownItems", [
      "org.kde.plasma.networkmanagement",
      "org.kde.plasma.volume",
      "org.kde.plasma.battery"
    ].join(","));
    tray.writeConfig("hiddenItems", [
      "org.kde.plasma.keyboardlayout",
      "org.kde.plasma.clipboard",
      "org.kde.plasma.devicenotifier",
      "org.kde.plasma.manage-inputmethod",
      "org.kde.kscreen",
      "org.kde.plasma.mediacontroller",
      "org.kde.plasma.keyboardindicator",
      "org.kde.kdeconnect",
      "org.kde.plasma.printmanager",
      "org.kde.plasma.vault"
    ].join(","));
  }
} catch (error) {
  // Keep tray defaults if the containment cannot be scripted.
}

var clock = bar.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
clock.writeConfig("showDate", "true");
clock.writeConfig("dateDisplayFormat", "BelowTime");
clock.writeConfig("dateFormat", "custom");
clock.writeConfig("customDateFormat", "d/M/yyyy");
clock.writeConfig("showSeconds", "0");
clock.writeConfig("autoFontAndSize", "false");
clock.writeConfig("fontFamily", "Inter");
clock.writeConfig("fontSize", "10");
clock.writeConfig("fontWeight", "400");
clock.writeConfig("fontStyleName", "Regular");

// Windows 11-style wallpaper default (guarded so a scripting difference never breaks the bar).
try {
  var desktopList = desktopsForActivity(currentActivity());
  for (var di = 0; di < desktopList.length; di++) {
    desktopList[di].wallpaperPlugin = "org.kde.image";
    desktopList[di].currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    desktopList[di].writeConfig("Image", "file:///usr/share/backgrounds/prof-os/wallpaper-dark.png");
    desktopList[di].writeConfig("FillMode", "2");
  }
} catch (error) {
  // Keep the system wallpaper if desktop scripting is unavailable in this context.
}
