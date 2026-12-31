"""Finds and uses things through UI Automation, as Narrator does (windows_driver.ps1). Only a right-click is the mouse's."""
import json, os, subprocess, tempfile, time

CONTROLS = {"Button", "CheckBox", "RadioButton", "Edit", "ComboBox", "Spinner", "MenuItem", "ListItem", "TabItem", "Hyperlink", "Slider", "SplitButton"}


class Driver:
    def __init__(self, program):
        self.program = program
        # Of its own, with its settings and documents.
        home = tempfile.mkdtemp()
        self.environment = dict(os.environ, USERPROFILE=home, LOCALAPPDATA=home + r"\AppData\Local", APPDATA=home + r"\AppData\Roaming")
        for folder in ("Documents", r"AppData\Local", r"AppData\Roaming"):
            os.makedirs(os.path.join(home, folder))
        self.start()

    def start(self):
        self.process = subprocess.Popen([self.program], env=self.environment)
        script = os.path.join(os.path.dirname(os.path.abspath(__file__)), "windows_driver.ps1")
        self.automation = subprocess.Popen(
            ["pwsh", "-NoProfile", "-File", script, "-AppId", str(self.process.pid)],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, encoding="utf-8")
        end = time.time() + 60
        while not self.elements():
            if time.time() > end or self.process.poll() is not None:
                raise RuntimeError(f"the app shows no window (exit code {self.process.poll()})")
            time.sleep(0.3)
        self.ask("front")
        time.sleep(1)

    def ask(self, do, **more):
        self.automation.stdin.write(json.dumps({"do": do, **more}) + "\n")
        self.automation.stdin.flush()
        reply = json.loads(self.automation.stdout.readline())
        if "error" in reply:
            raise RuntimeError(f"{do}: {reply['error']}")
        return reply["answer"]

    def close(self):
        self.automation.stdin.close()
        self.automation.wait(20)
        if self.process.poll() is None:
            self.process.kill()
            self.process.wait(20)

    def restart(self):
        # As by the button of the window: the app saves what it has to.
        self.ask("close")
        try:
            self.process.wait(20)
        except subprocess.TimeoutExpired:
            print("FAIL  the app doesn't end with its window")
        self.close()
        self.start()

    def elements(self):
        """What shows, in the order of the screen, with its place in the list that the script keeps."""
        return [dict(element, at=index) for index, element in enumerate(self.ask("elements") or [])]

    def names(self):
        return [element["name"] for element in self.elements() if element["name"]]

    def find(self, name, acts=False):
        """The last one, which is in front. What acts is a control with that name, or else what holds the text."""
        matches = [element for element in self.elements() if element["name"] == name]
        if acts:
            matches = [match for match in matches if match["role"] in CONTROLS] or matches
            matches = [match for match in matches if match["enabled"]]
        return matches[-1] if matches else None

    def is_on(self, name):
        for element in self.elements():
            if element["name"] == name and element["role"] in CONTROLS:
                return element["on"]

    def do(self, do, element, **more):
        self.ask(do, at=element["at"], **more)
        time.sleep(0.4)

    def tap(self, name):
        self.do("press", self.find(name, acts=True))

    def choose(self, picker, option):
        self.do("expand", self.find(picker, acts=True))
        self.tap(option)

    def hold(self, name):
        self.do("hold", self.find(name))

    def type(self, name, text):
        self.do("write", self.find(name, acts=True), text=text)

    def step(self, name, button):
        elements = self.elements()
        label = max(element["at"] for element in elements if element["name"] == name)
        self.do("press", next(element for element in elements[label:] if element["name"] == button))

    def step_up(self, name): self.step(name, "Increase")

    def step_down(self, name): self.step(name, "Decrease")

    def back(self):
        # Where there is room for two columns there is nothing to go back from.
        if self.find("Back", acts=True):
            self.tap("Back")

    def picture(self, path):
        self.ask("picture", path=os.path.abspath(path))
