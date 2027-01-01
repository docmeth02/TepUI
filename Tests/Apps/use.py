#!/usr/bin/env python3
"""Uses one of the apps here as a person would, with the names that a screen reader gets.

    use.py linux <Fieldbook|Errands|Budget> <its program> [--out DIR]
    use.py android <Fieldbook|Errands|Budget|Letters> <its .apk> [--out DIR]
    use.py windows <Fieldbook|Errands|Budget> <TepUI's launcher, with a tepui-app.json beside it> [--out DIR]

The steps are the same everywhere, but those of Letters are for Android, where a document's commands are in its own bar.
Each platform has a driver, which is a file here with a class Driver.
"""
import argparse, importlib, os, sys, time


class App:
    def __init__(self, driver, out):
        self.driver, self.out, self.failed = driver, out, 0

    def wait(self, what, is_so, seconds=15):
        end = time.time() + seconds
        while not is_so():
            if time.time() > end:
                self.failed += 1
                print(f"FAIL  {what}; on screen: {self.driver.names()}", flush=True)
                self.driver.picture(os.path.join(self.out, f"{self.failed}.png"))
                return False
            time.sleep(0.2)
        print(f"ok    {what}", flush=True)
        return True

    def see(self, *names):
        for name in names:
            self.wait(f"shows {name!r}", lambda: self.driver.find(name))

    def gone(self, name):
        self.wait(f"no longer shows {name!r}", lambda: not self.driver.find(name))

    def is_on(self, name, on=True):
        self.wait(f"{name!r} is {'on' if on else 'off'}", lambda: self.driver.is_on(name) == on)

    def tap(self, name):
        if self.wait(f"has {name!r} to tap", lambda: self.driver.find(name, acts=True)):
            self.driver.tap(name)

    def type(self, field, text, was=None):
        """In place of what is in the field. Android's tool doesn't tell the name of one with text, but finds that."""
        if was and not self.driver.find(field, acts=True):
            field = was
        if self.wait(f"has the field {field!r}", lambda: self.driver.find(field, acts=True)):
            self.driver.type(field, text)

    def choose(self, picker, option):
        """In a picker that opens a menu."""
        if self.wait(f"has {picker!r} to choose in", lambda: self.driver.find(picker, acts=True)):
            self.driver.choose(picker, option)

    def more(self, name):
        """In the menu of a bar, or in the bar itself where there is room."""
        if not self.driver.find(name):
            self.tap("More")
        self.tap(name)

    def menu(self, row, name):
        """In the context menu of a row."""
        if self.wait(f"shows {row!r}", lambda: self.driver.find(row)):
            self.driver.hold(row)
            self.tap(name)

    def back(self):
        self.driver.back()

    def restart(self):
        print("      restart", flush=True)
        self.driver.restart()


def fieldbook(app):
    app.see("Tepui Swift")
    app.back()  # a phone starts with the page of the chosen bird
    app.see("Velvet-browed Brilliant")
    app.tap("Tepui Goldenthroat")
    app.see("Polytmus milleri", "Seen at 7:00")
    app.is_on("On my watchlist", False)
    app.tap("On my watchlist")
    app.is_on("On my watchlist")
    app.tap("Add Sighting")
    app.back()
    app.see("34")  # 33 before
    app.tap("Tepui Spinetail")
    app.see("Cranioleuca demissa")
    app.is_on("On my watchlist", False)
    app.back()
    app.tap("Tepui Goldenthroat")
    app.is_on("On my watchlist")


def errands(app):
    app.see("Errands", "0 of 0 left")
    app.tap("Add Errand")
    app.see("New Errand")
    app.type("Title", "Buy bread")
    app.tap("Urgent")
    app.tap("Save")
    app.gone("New Errand")
    app.see("Buy bread", "Market", "1 of 1 left")
    app.tap("Add Errand")
    app.type("Title", "Return books")
    app.choose("Place", "Library")
    app.tap("Save")
    app.see("Return books", "Library", "2 of 2 left")
    app.tap("Add Errand")
    app.type("Title", "Nothing")
    app.tap("Cancel")
    app.gone("New Errand")
    app.see("2 of 2 left")

    app.tap("Buy bread")
    app.is_on("Urgent")
    app.type("Title", "Buy rolls", was="Buy bread")
    app.tap("Finished")
    app.back()
    app.see("Buy rolls", "1 of 2 left")
    app.gone("Buy bread")

    app.type("Search errands", "book")
    app.gone("Buy rolls")
    app.see("Return books")
    app.type("Search errands", "", was="book")
    app.see("Buy rolls")

    app.more("Hide Finished")
    app.gone("Buy rolls")
    app.restart()
    app.see("Return books", "1 of 2 left")
    app.gone("Buy rolls")
    app.more("Hide Finished")
    app.see("Buy rolls")
    app.more("Clear Finished")
    app.see("Delete all finished errands?")
    app.tap("Delete Them")
    app.gone("Buy rolls")
    app.see("1 of 1 left")
    app.menu("Return books", "Delete Errand")
    app.see("0 of 0 left")


def budget(app):
    app.see("Rent", "€700", "Bread", "€4", "Total €704")
    app.tap("New Expense")
    app.tap("Save")
    app.see("The expense needs a name")
    app.tap("OK")
    app.type("Name", "Train")
    app.tap("Travel")
    app.driver.step_up("Amount: 10")
    app.see("Amount: 15")
    app.tap("Save")
    app.gone("Save")
    app.see("Train", "€15", "Total €719")

    app.tap("Overview")
    app.see("Spent €719 of €1,000", "Travel bar")
    app.tap("Options")
    app.driver.step_down("Limit: 1,000")
    app.see("Limit: 900")
    app.tap("Show dollars")
    app.is_on("Show dollars")
    app.tap("About")
    app.see("Budget keeps what you spend on this device.")
    app.back()
    app.see("Limit: 900")
    app.restart()
    app.tap("Overview")
    app.see("Spent $719 of $900")
    app.tap("Expenses")
    app.tap("Rent")
    app.tap("Delete Expense")
    app.gone("Rent")
    app.see("Total $19")


def letters(app):
    app.see("Untitled")
    app.type("Text", "Dear you")
    app.restart()
    app.see("Dear you", "Untitled")
    app.more("New")
    app.see("Do you want to save the changes to this document?")
    app.tap("Cancel")
    app.see("Dear you")
    app.more("New")
    app.tap("Don't Save")
    app.gone("Dear you")
    app.type("Text", "first")
    app.driver.widen()  # to a screen that has room for several windows
    app.see("first")
    app.more("New")
    app.gone("first")
    app.type("Text", "second letter")
    app.see("2")
    app.back()
    app.see("first")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("platform")
    parser.add_argument("app", choices=["Fieldbook", "Errands", "Budget", "Letters"])
    parser.add_argument("program")
    parser.add_argument("--out", default="app-pictures")
    options = parser.parse_args()
    os.makedirs(options.out, exist_ok=True)
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    app = App(importlib.import_module(options.platform + "_driver").Driver(os.path.abspath(options.program)), options.out)
    try:
        globals()[options.app.lower()](app)
        app.driver.picture(os.path.join(options.out, "end.png"))
    finally:
        app.driver.close()
    print(f"{options.app}: {app.failed} failures")
    sys.exit(1 if app.failed else 0)
