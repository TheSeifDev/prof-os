#!/usr/bin/env python3
"""Patch Plasma 5.27's panel view so PROF OS panels float off screen edges."""
from pathlib import Path
import sys

root = Path(sys.argv[1])
panel_qml = root / "usr/share/plasma/shells/org.kde.plasma.desktop/contents/views/Panel.qml"
marker = "// PROF OS panel insets"
anchor = "    property Item containment\n"
next_property = "    property bool floatingPrefix"
containment_hook = "        containment.parent = containmentParent;\n"
if not panel_qml.is_file():
    raise SystemExit(f"Plasma panel view not found: {panel_qml}")
source = panel_qml.read_text(encoding="utf-8")
if marker not in source and source.count(anchor) != 1:
    raise SystemExit("Plasma Panel.qml root changed; refusing to apply an unsafe inset patch")
if next_property not in source or source.count(containment_hook) != 1:
    raise SystemExit("Plasma Panel.qml containment handler changed; refusing an unsafe inset patch")

block = '''    // PROF OS panel insets: move the native PanelView itself, not just its painted frame.
    function applyProfPanelInsets() {
        if (!containment) {
            return;
        }
        if (containment.location === PlasmaCore.Types.BottomEdge) {
            panel.distance = 0;
        } else if (containment.location === PlasmaCore.Types.TopEdge) {
            panel.distance = 0;
        }
    }
    Component.onCompleted: applyProfPanelInsets()

'''
if marker in source:
    start = source.rfind("\n", 0, source.index(marker)) + 1
    next_index = source.index(next_property, start)
    end = source.rfind("\n", 0, next_index) + 1
    source = source[:start] + block + source[end:]
else:
    next_index = source.index(next_property)
    end = source.rfind("\n", 0, next_index) + 1
    source = source[:end] + block + source[end:]
source = source.replace("        applyProfPanelInsets();\n", "")
source = source.replace(containment_hook, "        applyProfPanelInsets();\n" + containment_hook, 1)
panel_qml.write_text(source, encoding="utf-8")
print("Applied PROF OS panel insets: flush Windows 11-style taskbar")
