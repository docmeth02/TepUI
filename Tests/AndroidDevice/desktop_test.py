#!/usr/bin/env python3
"""Checks the app of build.sh on Android's desktop: windows, a real mouse and a keyboard.

    emulator.sh "system-images;android-37.1;android-desktop;arm64-v8a" python3 desktop_test.py app.apk

Only for an emulator, as its console moves the mouse. device_test.py checks what a phone and a tablet show.
"""
import os
import re
import subprocess
import sys
import time

ADB = [os.path.join(os.environ["ANDROID_HOME"], "platform-tools/adb"), "-s", os.environ["ANDROID_SERIAL"]]
PACKAGE = "com.example.device_test"
failures = []


def adb(*arguments):
    return subprocess.run([*ADB, *map(str, arguments)], capture_output=True, text=True, timeout=60).stdout


def shell(command):
    return adb("shell", command)


def screen():
    """What all windows show, as text."""
    return shell("uiautomator dump --windows /sdcard/tepui.xml >/dev/null; cat /sdcard/tepui.xml")


def place(text, seconds=10):
    """The middle of the first view with this text."""
    end = time.time() + seconds
    while True:
        found = re.search(rf'text="{text}"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]', screen())
        if found:
            left, top, right, bottom = map(int, found.groups())
            return (left + right) // 2, (top + bottom) // 2
        if time.time() > end: return None


def check(what, holds, seen=""):
    print(f"ok    {what}" if holds else f"FAIL  {what}: {seen}", flush=True)
    if not holds: failures.append(what)


def window(text):
    """The bounds of the window that shows this text."""
    for part in screen().split("<window ")[1:]:
        if f'text="{text}"' in part: return tuple(map(int, re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]', part).groups()))


def buttons(mask, x=0, y=0):
    """Moves the mouse by a distance with these buttons down: 1 is the left one, 2 the right one."""
    adb("emu", "event", "mouse", x, y, 0, mask)
    time.sleep(0.05)


def move(to, held=0):
    buttons(held, 1, 1)
    for _ in range(40):  # The system speeds the pointer up, so it is steered.
        at = re.findall(r"source=MOUSE.*?xCursorPosition=([\d.]+), yCursorPosition=([\d.]+)", shell("dumpsys input"))[-1]
        x, y = to[0] - float(at[0]), to[1] - float(at[1])
        if abs(x) < 6 and abs(y) < 6: return
        buttons(held, *(int(max(-150, min(150, d * 0.4))) or (d > 1) - (d < -1) for d in (x, y)))


def click(text, button=1):
    move(place(text))
    buttons(button)
    buttons(0)
    time.sleep(1)


def drag(start, end):
    move(start)
    buttons(1)
    move(end, held=1)
    time.sleep(0.5)
    buttons(0)
    time.sleep(1.5)


def show(name, text):
    for _ in range(3):  # Android can still end an app that starts just after it was installed.
        shell(f"am force-stop {PACKAGE}; am start -W -a android.intent.action.VIEW -d tepuitest://screen/{name}")
        if place(text): return
    raise RuntimeError(f"the screen {name} didn't open")


def pull(window, width):
    """Makes a window this wide by its right edge."""
    left, top, right, bottom = window
    shell(f"input mouse swipe {right + 3} {(top + bottom) // 2} {left + width} {(top + bottom) // 2} 1000")
    time.sleep(1)


def carry(window, to):
    """Moves a window by its title bar."""
    x, y = window[0] + 250, window[1] + 20
    shell(f"input mouse swipe {x} {y} {to[0]} {to[1]} 1000")
    time.sleep(1)


adb("install", "-r", sys.argv[1])
show("menus", "garden")
carry(window("garden"), (320, 90))
pull(window("garden"), 1300)
wide = window("garden")
check("a window is made wider by its edge", abs(wide[2] - wide[0] - 1300) < 20, wide)
check("a wide window has the menu bar and both columns", place("Garden", 1) and place("the second column", 1))
click("Garden")
click("Water")
check("a menu opens and acts", place("garden watered"))
shell("input keycombination CTRL_LEFT W")
check("its shortcut acts", place("garden watered watered"))
for what, shows in ("SidebarCommands hides the sidebar", False), ("and shows it again", True):
    click("View")
    click("Toggle Sidebar")
    time.sleep(1)
    check(what, bool(place("Open almanac", 1)) == shows and place("the second column", 1))
click("Menus")
check("a view can hide the menu bar", place("Garden", 1) is None)
click("Menus")
check("and bring it back", place("Garden"))
pull(wide, 500)
check("a narrow window has no menu bar", place("Garden", 1) is None and place("garden watered watered"), window("garden watered watered"))
pull(window("garden watered watered"), 1000)

show("services", "Explained")
explained = place("Explained")
move(explained)
time.sleep(4)
check("a tooltip stays while the mouse rests", place("what it is for", 1))
move((explained[0] + 250, explained[1]))
time.sleep(1)
check("and goes with it", place("what it is for", 0) is None)

show("lists", "Hold me")
click("Hold me", button=2)
click("Copy it")
check("a right click opens a context menu", place("action copied"))

show("manyRows", "game 0")
left, top, right, bottom = window("game 0")
shell(f"input mouse scroll {(left + right) // 2} {(top + bottom) // 2} --axis VSCROLL,-5")
time.sleep(1)
check("the wheel scrolls", place("game 0", 1) is None and place("game 7"))

show("dragItems", "got nothing")
drag(place("card 1"), place("drop here"))
check("a view is dragged with the mouse", place("got 1 and 3"))

show("severalWindows", "real windows")
pull(window("real windows"), 640)
click("Open plot 1")
plot = "plot {} has 0 seeds, raked 0"
place(plot.format(1))
carry(window(plot.format(1)), (1250, 90))
click("From 1 to 2")
place(plot.format(2))
carry(window(plot.format(2)), (300, 250))
check("a window's own windows open beside it", place(plot.format(1)) and place(plot.format(2)))
drag(place("bulb 2"), place("in 1: nothing"))
check("a view is dragged from one window into another", place("in 1: bulb 2"))

show("menus", "garden")
# As the desktop's own "New Window" does.
shell(f"am start -W -f 0x18000000 -n {PACKAGE}/.MainActivity -a android.intent.action.MAIN -c android.intent.category.LAUNCHER")
time.sleep(4)
windows = re.findall(rf"\* Hist .*{PACKAGE}/\S+", shell("dumpsys activity activities"))
check("the desktop's New Window opens another window of the app", len(set(windows)) == 2, windows)
shell(f"am force-stop {PACKAGE}")
print(f"{len(failures)} failed" if failures else "all passed")
sys.exit(bool(failures))
