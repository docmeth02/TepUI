"""Finds things through AT-SPI, as Orca does, and uses them with xdotool. Needs a display and a session bus."""
import os, re, signal, subprocess, tempfile, time

import gi
gi.require_version("Atspi", "2.0")
from gi.repository import Atspi, GLib

CONTROLS = {"push button", "button", "toggle button", "check box", "switch", "radio button", "entry", "text", "password text", "combo box", "spin button",
            "menu item", "list item", "page tab", "link", "slider", "check menu item", "radio menu item"}


class Driver:
    def __init__(self, program):
        self.program = program
        home = tempfile.mkdtemp()
        self.environment = dict(os.environ, HOME=home, CFFIXED_USER_HOME=home, XDG_DATA_HOME=home + "/data", XDG_STATE_HOME=home + "/state", XDG_CONFIG_HOME=home + "/config")
        self.start()

    def start(self):
        self.process = subprocess.Popen([self.program], env=self.environment, start_new_session=True)

    def close(self):
        if self.process.poll() is None:
            os.killpg(self.process.pid, signal.SIGTERM)
            self.process.wait(20)

    def restart(self):
        # As by the button of the window: the app saves what it has to.
        self.tap("Close")
        try:
            self.process.wait(20)
        except subprocess.TimeoutExpired:
            print("FAIL  the app doesn't end with its window")
            self.close()
        self.start()

    def elements(self):
        """What shows, in the order of the screen: element, role, name."""
        found = []

        def visit(element):
            try:
                if not element.get_state_set().contains(Atspi.StateType.SHOWING):
                    return
                name = element.get_name() or ""
                found.append((element, element.get_role_name(), name))
                for index in range(element.get_child_count()):
                    if (child := element.get_child_at_index(index)) is not None:
                        visit(child)
            except GLib.Error:  # it has just gone
                pass

        desktop = Atspi.get_desktop(0)
        desktop.clear_cache()
        for index in range(desktop.get_child_count()):
            app = desktop.get_child_at_index(index)
            if app is not None and app.get_process_id() == self.process.pid:
                for window in range(app.get_child_count()):
                    if (child := app.get_child_at_index(window)) is not None:
                        visit(child)
        return found

    def names(self):
        return [name for _, _, name in self.elements() if name]

    def find(self, name, acts=False):
        """The last one, which is in front. What acts is a control with that name, or else what holds the text."""
        matches = [(element, role) for element, role, text in self.elements() if text == name]
        if acts:
            matches = [match for match in matches if match[1] in CONTROLS] or matches
            matches = [match for match in matches if match[0].get_state_set().contains(Atspi.StateType.SENSITIVE)]
        return matches[-1][0] if matches else None

    def is_on(self, name):
        for element, role, text in self.elements():
            if text == name and role in CONTROLS:
                states = element.get_state_set()
                return any(states.contains(state) for state in (Atspi.StateType.CHECKED, Atspi.StateType.PRESSED, Atspi.StateType.SELECTED))

    def click(self, element, button=1, x=None):
        place = element.get_extents(Atspi.CoordType.WINDOW)
        subprocess.run(["xdotool", "mousemove", str(place.x + (x or place.width // 2)), str(place.y + place.height // 2), "sleep", "0.1", "click", str(button)], check=True)
        time.sleep(0.4)

    def tap(self, name):
        element = self.find(name, acts=True)
        for index in range(element.get_n_actions()):
            if element.get_action_name(index) in ("click", "toggle"):
                element.do_action(index)
                time.sleep(0.4)
                return
        self.click(element)

    def choose(self, picker, option):
        self.tap(picker)
        # The places of what is in a menu aren't right in GTK 4.14, so with the keyboard.
        options = [text for element, role, text in self.elements() if role == "label" and self.is_option(element)]
        subprocess.run(["xdotool", "key", "Home"] + ["Down"] * options.index(option) + ["Return"], check=True)
        time.sleep(0.4)

    @staticmethod
    def is_option(element):
        while (element := element.get_parent()) is not None:
            if element.get_role_name() == "list box":
                return True
        return False

    def hold(self, name):
        self.click(self.find(name), 3)

    def type(self, name, text):
        self.click(self.find(name, acts=True))
        subprocess.run(["xdotool", "key", "ctrl+a", "sleep", "0.1", "key", "BackSpace"], check=True)
        if text:
            subprocess.run(["xdotool", "type", "--delay", "30", text], check=True)
        time.sleep(0.3)

    def step(self, name, key):
        self.click(self.find(name, acts=True), x=20)  # in its field, before the buttons
        subprocess.run(["xdotool", "sleep", "0.2", "key", key], check=True)
        time.sleep(0.4)

    def step_up(self, name): self.step(name, "Up")

    def step_down(self, name): self.step(name, "Down")

    def open_more(self): self.tap("More")

    def back(self):
        # Where there is room for two columns there is nothing to go back from.
        if self.find("Back", acts=True):
            self.tap("Back")

    def picture(self, path):
        subprocess.run(["scrot", "-o", path])
