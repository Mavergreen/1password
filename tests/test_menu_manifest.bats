#!/usr/bin/env bats
# platform: host-agnostic
# 1Password's menu manifest declares, through Porthole's generic seams, what modern 1Password for Mac
# does: its global hotkeys, its menu-bar menu, its locked state and ⌘Q leaving it in the menu bar.

m() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(json.dumps(eval(sys.argv[2], {"d": d}), sort_keys=True, ensure_ascii=False))' \
        "${BATS_TEST_DIRNAME}/../1password.menu.json" "$1"; }

@test "the menu manifest declares Quick Access and Lock as global hotkeys" {
  [ "$(m 'd["keyboard"]["globalHotkeys"]["cmd+shift+space"]')" = '{"popup": true, "send": "ctrl+shift+space"}' ]
  [ "$(m 'd["keyboard"]["globalHotkeys"]["cmd+shift+l"]')" = '{"send": "ctrl+shift+l"}' ]
  [ "$(m 'sorted(d["keyboard"]["globalHotkeys"])')" = '["cmd+shift+l", "cmd+shift+space"]' ]
}

@test "the menu manifest declares the menu-bar menu, the locked state and ⌘Q" {
  [ "$(m '[i.get("title") for i in d["trayMenu"]]')" = '["Open Quick Access", null, "Lock", "Settings"]' ]
  [ "$(m 'd["trayMenu"][0]')" = '{"popup": true, "send": "ctrl+shift+space", "shortcutLabel": "⇧⌘Space", "title": "Open Quick Access"}' ]
  [ "$(m 'd["trayMenu"][1]')" = '{"separator": true}' ]
  [ "$(m 'd["trayMenu"][2]')" = '{"enabledWhen": "unlocked", "send": "ctrl+shift+l", "shortcutLabel": "⇧⌘L", "title": "Lock"}' ]
  [ "$(m 'd["trayMenu"][3]')" = '{"send": "ctrl+comma", "title": "Settings"}' ]
  [ "$(m 'd["states"]["locked"]["titlePrefix"]')" = '"Lock Screen"' ]
  [ "$(m 'd["commandQClosesWindow"]')" = 'true' ]
}
