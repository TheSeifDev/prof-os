// PROF OS Plasma 5.27 desktop layout.
// A compact floating command rail and a two-line time capsule keep the desktop spacious.
var dock = new Panel;
dock.location = "bottom";
dock.height = 60;
dock.alignment = "center";
var dockGeometry = screenGeometry(dock.screen);
var dockWidth = Math.min(780, Math.max(560, Math.round(dockGeometry.width * 0.58)));
dock.minimumLength = dockWidth;
dock.maximumLength = dockWidth;

// Left action cluster: the supplied PROF OS mark becomes the command-center key.
var kickoff = dock.addWidget("org.kde.plasma.kickoff");
kickoff.currentConfigGroup = ["General"];
kickoff.writeConfig("icon", "prof-os");
var leftSpacer = dock.addWidget("org.kde.plasma.panelspacer");
leftSpacer.currentConfigGroup = ["General"];
leftSpacer.writeConfig("expanding", "false");
dock.addWidget("org.kde.plasma.pager");

// Center task rail: keep active windows visually dominant and uncluttered.
var taskRail = dock.addWidget("org.kde.plasma.icontasks");
taskRail.currentConfigGroup = ["General"];
taskRail.writeConfig("launchers", "");
var rightSpacer = dock.addWidget("org.kde.plasma.panelspacer");
rightSpacer.currentConfigGroup = ["General"];
rightSpacer.writeConfig("expanding", "false");

// Right system cluster: status stays present without competing with the task rail.
dock.addWidget("org.kde.plasma.marginsseparator");
dock.addWidget("org.kde.plasma.systemtray");
dock.addWidget("org.kde.plasma.showdesktop");

var header = new Panel;
header.location = "top";
header.height = 54;
header.alignment = "center";
var headerGeometry = screenGeometry(header.screen);
var headerWidth = Math.min(360, Math.max(260, Math.round(headerGeometry.width * 0.25)));
header.minimumLength = headerWidth;
header.maximumLength = headerWidth;

var headerClock = header.addWidget("org.kde.plasma.digitalclock");
headerClock.currentConfigGroup = ["Appearance"];
headerClock.writeConfig("showDate", "true");
headerClock.writeConfig("dateDisplayFormat", "BelowTime");
headerClock.writeConfig("dateFormat", "custom");
headerClock.writeConfig("customDateFormat", "ddd  ·  d MMM");
headerClock.writeConfig("showSeconds", "false");
headerClock.writeConfig("autoFontAndSize", "true");

// Branded wallpaper default (guarded so a scripting-API difference can never break the panels).
try {
  var desktopList = desktopsForActivity(currentActivity());
  for (var di = 0; di < desktopList.length; di++) {
    desktopList[di].wallpaperPlugin = "org.kde.image";
    desktopList[di].currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    desktopList[di].writeConfig("Image", "file:///usr/share/backgrounds/prof-os/wallpaper-dark.png");
  }
} catch (error) {
  // Keep the system wallpaper if desktop scripting is unavailable in this context.
}
