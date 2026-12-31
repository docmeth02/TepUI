"""Opens the demo, whose triangle has to show and turn: windows_test.py <TepWinUI.Launcher.exe>.

Reads the screen, as a picture of a WinUI window leaves out what the graphics processor draws."""
import ctypes, os, sys, time
from ctypes import wintypes

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../../Tests/Apps"))
from windows_driver import Driver

user, gdi = ctypes.WinDLL("user32"), ctypes.WinDLL("gdi32")
user.SetProcessDpiAwarenessContext.argtypes = [ctypes.c_void_p]
user.SetProcessDpiAwarenessContext(-4)
user.WindowFromPoint.argtypes, user.WindowFromPoint.restype = [wintypes.POINT], wintypes.HWND
user.GetWindowThreadProcessId.argtypes = [wintypes.HWND, ctypes.POINTER(wintypes.DWORD)]
user.GetDC.restype = wintypes.HDC
gdi.GetPixel.argtypes, gdi.GetPixel.restype = [wintypes.HDC, ctypes.c_int, ctypes.c_int], wintypes.DWORD
gdi.CreateCompatibleDC.argtypes, gdi.CreateCompatibleDC.restype = [wintypes.HDC], wintypes.HDC
gdi.CreateCompatibleBitmap.argtypes, gdi.CreateCompatibleBitmap.restype = [wintypes.HDC, ctypes.c_int, ctypes.c_int], wintypes.HBITMAP
gdi.SelectObject.argtypes = [wintypes.HDC, wintypes.HGDIOBJ]
gdi.DeleteObject.argtypes, gdi.DeleteDC.argtypes = [wintypes.HGDIOBJ], [wintypes.HDC]
gdi.BitBlt.argtypes = [wintypes.HDC] + [ctypes.c_int] * 4 + [wintypes.HDC, ctypes.c_int, ctypes.c_int, wintypes.DWORD]
screen = user.GetDC(None)
SRCCOPY = 0x00CC0020


def window_of(process):
    found = []

    @ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)
    def each(window, _):
        owner = wintypes.DWORD()
        user.GetWindowThreadProcessId(window, ctypes.byref(owner))
        if owner.value == process and user.IsWindowVisible(window):
            found.append(window)
        return True

    user.EnumWindows(each, 0)
    return found[0]


def points(process):
    """The strong colors on a grid over the middle of the window: there only the triangle has any."""
    place = wintypes.RECT()
    user.GetWindowRect(window_of(process), ctypes.byref(place))
    width, height = place.right - place.left, place.bottom - place.top
    left, top, wide, high = place.left + width * 3 // 10, place.top + height // 5, width * 4 // 10, height // 2
    # At once, as reading a point of the screen takes a frame.
    copy, picture = gdi.CreateCompatibleDC(screen), gdi.CreateCompatibleBitmap(screen, wide, high)
    gdi.SelectObject(copy, picture)
    gdi.BitBlt(copy, 0, 0, wide, high, screen, left, top, SRCCOPY)
    colors, covered = {}, 0
    for x in range(0, wide, 12):
        for y in range(0, high, 12):
            owner = wintypes.DWORD()
            user.GetWindowThreadProcessId(user.WindowFromPoint(wintypes.POINT(left + x, top + y)), ctypes.byref(owner))
            color = gdi.GetPixel(copy, x, y)
            rgb = color & 255, color >> 8 & 255, color >> 16 & 255
            covered += owner.value != process
            if owner.value == process and max(rgb) - min(rgb) > 90:
                colors[x, y] = rgb
    gdi.DeleteDC(copy)
    gdi.DeleteObject(picture)
    if covered:
        print(f"note  another window covers {covered} points of the demo")
    return colors


def expect(good, text):
    print("ok   " if good else "FAIL ", text)
    if not good:
        failed.append(text)


def moved(one, other):
    """How many points differ by more than a rounding."""
    return sum(max(abs(a - b) for a, b in zip(one.get(at, (0, 0, 0)), other.get(at, (0, 0, 0)))) > 24 for at in one.keys() | other.keys())


failed = []
app = Driver(sys.argv[1])
try:
    process = app.process.pid
    end = time.time() + 30
    while len(points(process)) < 15 and time.time() < end:
        time.sleep(0.5)
    first = points(process)
    strongest = [max((c[i] - max(c[:i] + c[i + 1:]) for c in first.values()), default=0) for i in range(3)]
    expect(min(strongest) > 60, f"the triangle shows, with a red, a green and a blue corner ({len(first)} points, {strongest})")
    time.sleep(0.4)
    expect(moved(first, points(process)) > 5, "it turns")
    app.tap("Turn")
    time.sleep(1)
    still = points(process)
    time.sleep(0.6)
    expect(len(still) >= 15 and moved(still, points(process)) == 0, f"it stands still when it is paused, and still shows ({len(still)} points)")
    app.ask("close")
    try:
        expect(app.process.wait(20) == 0, f"the app ends well with its window (exit code {app.process.returncode})")
    except Exception:
        expect(False, "the app ends with its window")
finally:
    app.close()
sys.exit(1 if failed else 0)
